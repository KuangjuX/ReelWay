import Foundation
import Network

// Exercise the production protocol over a real TLS connection, without advertising a library.
@main
struct TransferCheck {
    static func main() async throws {
        let source = URL(fileURLWithPath: CommandLine.arguments[1])
        let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        defer { try? FileManager.default.removeItem(at: target) }
        let hash = try Disk.digest(source) { _ in }
        let film = Film(id: UUID().uuidString, title: "暮色列车", ext: "mp4", bytes: Disk.size(source),
                        digest: hash, duration: 24, audio: false)
        let movie = SharedMovie(film)
        let code = LocalTransfer.newCode()
        let parameters = try LocalTransfer.parameters(code: code)
        parameters.acceptLocalOnly = true
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: parameters)
        defer { listener.cancel() }
        listener.newConnectionHandler = { connection in
            Task {
                try? await LocalTransfer.serve(connection, library: [movie.id: (movie, source)])
            }
        }
        listener.start(queue: .global())
        for _ in 0..<100 where (listener.port?.rawValue ?? 0) == 0 { try await Task.sleep(nanoseconds: 50_000_000) }
        guard let port = listener.port, port.rawValue != 0 else { throw Problem("无法监听本地端口。") }
        func connect(_ passcode: String) throws -> NWConnection {
            NWConnection(host: "127.0.0.1", port: port, using: try LocalTransfer.parameters(code: passcode))
        }
        let catalog = try await LocalTransfer.catalog(connect(code.lowercased()))
        guard catalog == [movie] else { throw Problem("片库内容不符。") }
        try await LocalTransfer.download(movie, via: connect(code), to: target) { _ in }
        let result = try Disk.digest(target) { _ in }
        guard result == hash else { throw Problem("传输文件不一致。") }
        let ticket = Ticket(id: UUID().uuidString, title: movie.title, ext: movie.ext, expectedDigest: movie.digest)
        try ticket.verify(result)
        guard (try? ticket.verify("mismatch")) == nil else { throw Problem("摘要不一致的文件未被拒绝。") }
        let oldTicket = Data(#"{"id":"a","title":"原有任务","ext":"mp4"}"#.utf8)
        let recovered = try JSONDecoder().decode(Ticket.self, from: oldTicket)
        try recovered.verify(result)
        try FileManager.default.removeItem(at: target)
        let missing = SharedMovie(Film(id: UUID().uuidString, title: "已移除", ext: "mov",
                                       bytes: 123, digest: hash, duration: 12, audio: true))
        do {
            try await LocalTransfer.download(missing, via: connect(code), to: target) { _ in }
            throw Problem("允许访问共享范围外的影片。")
        } catch let error as Problem where error.message.contains("已变化") {}
        guard !FileManager.default.fileExists(atPath: target.path) else { throw Problem("无效请求写入文件。") }
        let wrong = try connect(LocalTransfer.newCode())
        let unauthorized = try? await LocalTransfer.catalog(wrong)
        guard unauthorized == nil else { throw Problem("错误配对码获取了片库。") }
        print("通过：局域网 TLS 回环、片库读取、文件分块传输与校验、已移除影片和错误配对码拒绝。")
    }
}
