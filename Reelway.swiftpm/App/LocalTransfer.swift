import Foundation
import Network
import Security

// Only this metadata crosses the network. Never send paths, playback history or platform notes.
struct SharedMovie: Codable, Equatable {
    let id: String
    let title: String
    let ext: String
    let bytes: Int64
    let digest: String
    let duration: Double
    let audio: Bool

    init(_ film: Film) {
        id = film.id
        title = film.title
        ext = film.ext
        bytes = film.bytes
        digest = film.digest
        duration = film.duration
        audio = film.audio
    }

    var valid: Bool {
        UUID(uuidString: id) != nil && Disk.formats.contains(ext) &&
        bytes > 0 && bytes <= 9_007_199_254_740_991 && duration.isFinite && duration > 0 &&
        !title.isEmpty && title.count <= 128 && title.utf8.count <= 2048 &&
        digest.utf8.count == 64 && digest.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}

enum LocalTransfer {
    static let service = "_reelway._tcp"
    private static let alphabet = Array("23456789ABCDEFGHJKLMNPQRSTUVWXYZ")
    static func newCode() -> String {
        String((0..<16).map { _ in alphabet.randomElement()! })
    }

    static func normalize(_ input: String) throws -> String {
        let code = input.uppercased().filter { !$0.isWhitespace && $0 != "-" }
        guard code.count == 16, code.allSatisfy(alphabet.contains) else {
            throw Problem("请输入 Mac 上显示的 16 位配对码。")
        }
        return code
    }

    // A new random key for each sharing session. Only the public protocol name is used as identity.
    static func parameters(code: String) throws -> NWParameters {
        let key = try normalize(code)
        let tls = NWProtocolTLS.Options()
        let options = tls.securityProtocolOptions
        sec_protocol_options_set_min_tls_protocol_version(options, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(options, .TLSv12)
        sec_protocol_options_append_tls_ciphersuite(options, tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))!)
        func dispatchData(_ string: String) -> __DispatchData {
            Data(string.utf8).withUnsafeBytes { DispatchData(bytes: $0) as __DispatchData }
        }
        sec_protocol_options_add_pre_shared_key(options, dispatchData(key), dispatchData("Reelway-v1"))
        let parameters = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        parameters.prohibitedInterfaceTypes = [.cellular]
        return parameters
    }

    // One request per TLS connection. JSON headers use a 4-byte big-endian length.
    // A file response is followed by exactly the advertised number of raw bytes.
    private struct Request: Codable { let movie: String? }
    private enum Reply: Codable {
        case library([SharedMovie])
        case file(SharedMovie)
        case unavailable
    }

    static func serve(_ connection: NWConnection, library: [String: (SharedMovie, URL)]) async throws {
        let link = Link(connection)
        defer { link.close() }
        let request = try await link.read(Request.self, limit: 512)
        guard let id = request.movie else {
            let items = library.values.map(\.0).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            try await link.write(Reply.library(items))
            return
        }
        guard let (movie, url) = library[id], Disk.size(url) == movie.bytes,
              let input = try? FileHandle(forReadingFrom: url) else {
            try await link.write(Reply.unavailable)
            return
        }
        defer { try? input.close() }
        try await link.write(Reply.file(movie))
        var remaining = movie.bytes
        while remaining > 0 {
            try Task.checkCancellation()
            guard let data = try Disk.readChunk(from: input, limit: min(Int(remaining), Link.chunk)), !data.isEmpty else {
                throw Problem("读取影片中断。")
            }
            try await link.send(data)
            remaining -= Int64(data.count)
        }
    }

    static func catalog(_ connection: NWConnection) async throws -> [SharedMovie] {
        let link = Link(connection)
        defer { link.close() }
        return try await withTaskCancellationHandler {
            try await link.write(Request(movie: nil))
            guard case .library(let items) = try await link.read(Reply.self),
                  items.allSatisfy(\.valid), Set(items.map(\.id)).count == items.count else {
                throw Problem("Mac 返回的片库信息无效，请重新开启共享。")
            }
            return items
        } onCancel: { connection.cancel() }
    }

    static func download(_ movie: SharedMovie, via connection: NWConnection, to url: URL,
                         progress: @Sendable (Double) -> Void) async throws {
        let link = Link(connection)
        defer { link.close() }
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try Disk.checkSpace(bytes: movie.bytes)
            try await link.write(Request(movie: movie.id))
            guard case .file(let item) = try await link.read(Reply.self), item == movie, item.valid else {
                throw Problem("Mac 上的影片已变化，请刷新家庭片库。")
            }
            guard Disk.fm.createFile(atPath: url.path, contents: nil) else { throw Problem("无法创建本机副本。") }
            let output = try FileHandle(forWritingTo: url)
            defer { try? output.close() }
            var count: Int64 = 0
            var tick = -1.0
            while count < movie.bytes {
                try Task.checkCancellation()
                let data = try await link.receive(max: min(Link.chunk, Int(movie.bytes - count)))
                try output.write(contentsOf: data)
                count += Int64(data.count)
                let ratio = Double(count) / Double(movie.bytes)
                if ratio - tick >= 0.01 || count == movie.bytes {
                    progress(ratio)
                    tick = ratio
                }
            }
            try output.synchronize()
            guard Disk.size(url) == movie.bytes else { throw Problem("接收的文件不完整。") }
        } onCancel: { connection.cancel() }
    }

    private final class Link {
        static let chunk = 512 * 1024
        static let headerLimit = 4 * 1024 * 1024
        let connection: NWConnection
        private let timeout = DispatchSource.makeTimerSource(queue: .global(qos: .utility))

        init(_ connection: NWConnection) {
            self.connection = connection
            timeout.setEventHandler { connection.cancel() }
            timeout.schedule(deadline: .now() + 15)
            timeout.resume()
            connection.stateUpdateHandler = { [weak connection] state in
                if case .waiting = state { connection?.cancel() }
            }
            connection.start(queue: .global(qos: .utility))
        }

        func close() {
            timeout.cancel()
            connection.cancel()
        }

        func send(_ data: Data) async throws {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                connection.send(content: data, completion: .contentProcessed { error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume() }
                })
            }
            timeout.schedule(deadline: .now() + 30)
        }

        func receive(max: Int) async throws -> Data {
            let data: Data = try await withCheckedThrowingContinuation { continuation in
                connection.receive(minimumIncompleteLength: min(max, 64 * 1024), maximumLength: max) { data, _, _, error in
                    if let data, !data.isEmpty { continuation.resume(returning: data) }
                    else if let error { continuation.resume(throwing: error) }
                    else { continuation.resume(throwing: Problem("连接已断开，请检查 Mac 共享状态。")) }
                }
            }
            timeout.schedule(deadline: .now() + 30)
            return data
        }

        func write<T: Encodable>(_ object: T) async throws {
            let data = try JSONEncoder().encode(object)
            guard data.count <= Self.headerLimit else { throw Problem("片库信息过大。") }
            var length = UInt32(data.count).bigEndian
            try await send(withUnsafeBytes(of: &length) { Data($0) } + data)
        }

        private func exact(_ length: Int) async throws -> Data {
            var data = Data()
            while data.count < length { data.append(try await receive(max: length - data.count)) }
            return data
        }

        func read<T: Decodable>(_ type: T.Type, limit: Int = Link.headerLimit) async throws -> T {
            let length = try await exact(4).reduce(0) { $0 * 256 + Int($1) }
            guard length > 0, length <= limit,
                  let tls = connection.metadata(definition: NWProtocolTLS.definition) as? NWProtocolTLS.Metadata,
                  sec_protocol_metadata_get_negotiated_tls_ciphersuite(tls.securityProtocolMetadata).rawValue == TLS_PSK_WITH_AES_128_GCM_SHA256
            else { throw Problem("家庭片库连接无效。") }
            return try JSONDecoder().decode(type, from: await exact(length))
        }
    }
}
