import Foundation
import AVFoundation
import CryptoKit
import ImageIO
import CoreImage
import UniformTypeIdentifiers

struct Problem: LocalizedError {
    let message: String
    init(_ s: String) { message = s }
    var errorDescription: String? { message }
}

struct Film: Codable, Identifiable {
    let id: String
    var title: String
    let ext: String
    let bytes: Int64
    let digest: String
    let duration: Double
    let audio: Bool
    var added = Date().timeIntervalSince1970
    var last: Double = 0
    var position: Double = 0
    var trip = false
    var checked = Date().timeIntervalSince1970
    var issue = ""

    var dir: URL { Disk.library.appendingPathComponent(id, isDirectory: true) }
    var url: URL { Disk.mediaURL(in: dir, ext: ext) }
    var available: Bool { ext == "hls" ? Disk.offline(url) : Disk.size(url) == bytes }
    var image: URL { dir.appendingPathComponent("still.jpg") }

    func save(in directory: URL? = nil) throws {
        try Disk.write(self, to: (directory ?? dir).appendingPathComponent("info.json"))
    }
}

struct Reminder: Codable {
    let id: String
    let title: String
    let platform: String
    let expiry: String
    let link: String
}

struct Ticket: Codable {
    let id: String
    let title: String
    let ext: String
    var expectedDigest: String? = nil
    var dir: URL { Disk.pending.appendingPathComponent(id, isDirectory: true) }
    var url: URL { Disk.mediaURL(in: dir, ext: ext) }
    var receipt: URL { dir.appendingPathComponent("ready.json") }

    func verify(_ digest: String) throws {
        if let expectedDigest, expectedDigest != digest {
            throw Problem("文件与 Mac 原件的内容摘要不一致，请检查原件后重新下载。")
        }
    }
}

struct Transfer: Codable {
    let id: String
    let title: String
    var detail: String
    var progress: Double = -1
    var state = "busy"
    var cancel = false
    var remoteID: String? = nil
}

enum Disk {
    static let fm = FileManager.default
    #if REELWAY_CHECKS
    static let root = fm.temporaryDirectory.appendingPathComponent("Reelway-test-" + UUID().uuidString)
    #else
    static let root = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Reelway-v1", isDirectory: true)
    #endif
    static let library = root.appendingPathComponent("Library", isDirectory: true)
    static let pending = root.appendingPathComponent("Pending", isDirectory: true)
    static let notes = root.appendingPathComponent("Reminders.json")
    static let formats: Set<String> = ["mov", "mp4", "m4v"]

    // AVFoundation owns the package location. Only the relative reference travels
    // with the entry when Pending/<id> is promoted to Library/<id>.
    static func mediaURL(in dir: URL, ext: String) -> URL {
        if ext == "hls", let ref = try? read(StreamReference.self, at: dir.appendingPathComponent("stream.json")),
           let url = ref.url { return url }
        return dir.appendingPathComponent("film." + ext)
    }

    static func offline(_ url: URL) -> Bool {
        url.pathExtension == "movpkg" && fm.fileExists(atPath: url.path) &&
            asset(url).assetCache?.isPlayableOffline == true
    }

    static func removePackage(in dir: URL) throws {
        let url = mediaURL(in: dir, ext: "hls")
        if url.pathExtension == "movpkg" && fm.fileExists(atPath: url.path) { try fm.removeItem(at: url) }
    }

    static func packageBytes(_ url: URL) throws -> Int64 {
        guard let files = fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else {
            throw Problem("无法读取 HLS 离线包。")
        }
        var bytes: Int64 = 0
        for case let file as URL in files { bytes += max(0, size(file)) }
        guard bytes > 0 else { throw Problem("HLS 离线包为空。") }
        return bytes
    }

    static func prepare() throws {
        for var directory in [library, pending] {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            var properties = URLResourceValues()
            properties.isExcludedFromBackup = true
            try directory.setResourceValues(properties)
        }
    }
    static func directories(_ directory: URL) throws -> [URL] {
        try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil,
                                   options: [.skipsHiddenFiles]).filter { UUID(uuidString: $0.lastPathComponent) != nil }
    }
    static func write<T: Encodable>(_ value: T, to url: URL) throws {
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }
    static func read<T: Decodable>(_ type: T.Type, at url: URL) throws -> T {
        try JSONDecoder().decode(type, from: Data(contentsOf: url))
    }
    static func size(_ url: URL) -> Int64 {
        guard let value = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
              value.isRegularFile == true, let size = value.fileSize else { return -1 }
        return Int64(size)
    }
    static var free: Int64 {
        (try? root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage) ?? -1
    }
    static func checkSpace(bytes: Int64) throws {
        let capacity = free
        if capacity >= 0 && bytes > max(0, capacity - 64 * 1024 * 1024) {
            throw Problem("空间不足。请为影片和至少 64 MB 的工作空间腾出位置。")
        }
    }
    static func asset(_ url: URL) -> AVURLAsset {
        if url.pathExtension == "movpkg" {
            return AVURLAsset(url: url, options: [AVURLAssetAllowsCellularAccessKey: false])
        }
        return AVURLAsset(url: url, options: [
            AVURLAssetReferenceRestrictionsKey: NSNumber(value: AVAssetReferenceRestrictions.forbidAll.rawValue)
        ])
    }

    // Foundation may keep autoreleased read buffers until the task yields. Drain each
    // read separately so a multi-GB movie never accumulates in the worker's pool.
    static func readChunk(from input: FileHandle, limit: Int) throws -> Data? {
        try autoreleasepool { try input.read(upToCount: limit) }
    }

    // Hash the same bytes we copy.
    static func digest(_ url: URL, copyTo target: URL? = nil, progress: (Double) -> Void) throws -> String {
        let expected = size(url)
        guard expected > 0 else { throw Problem("无法读取文件或文件为空。请先在「文件」中下载原件。") }
        let source = try FileHandle(forReadingFrom: url)
        defer { try? source.close() }
        var output: FileHandle?
        if let target {
            try checkSpace(bytes: expected)
            guard fm.createFile(atPath: target.path, contents: nil) else { throw Problem("无法创建本机副本。") }
            output = try FileHandle(forWritingTo: target)
        }
        defer { try? output?.close() }
        var hash = SHA256(), n: Int64 = 0, tick: Double = -1
        while let block = try readChunk(from: source, limit: 2 * 1024 * 1024), !block.isEmpty {
            try Task.checkCancellation()
            if n == 0 {
                guard block.count >= 8, let atom = String(data: block.subdata(in: 4..<8), encoding: .ascii),
                      ["ftyp", "moov", "mdat", "wide", "free", "skip", "pnot", "uuid"].contains(atom)
                else { throw Problem("文件头不符合 MP4 / MOV。请确认下载的是视频文件，非网页或播放列表。") }
            }
            hash.update(data: block)
            try output?.write(contentsOf: block)
            n += Int64(block.count)
            let ratio = Double(n) / Double(expected)
            if ratio - tick >= 0.02 { progress(min(1, ratio)); tick = ratio }
        }
        try output?.synchronize()
        guard n == expected, target.map({ size($0) == n }) ?? true else {
            throw Problem("复制未完成，请检查剩余空间和源文件。")
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func importFile(_ source: URL, ticket: Ticket, progress: @escaping (Double) -> Void) throws -> String {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        try fm.createDirectory(at: ticket.dir, withIntermediateDirectories: true)
        var failure: NSError?
        var result: Result<String, Error>?
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: source, options: [], error: &failure) { actual in
            result = Result { try digest(actual, copyTo: ticket.url, progress: progress) }
        }
        if let failure { throw failure }
        guard let result else { throw Problem("文件提供方未返回原件。请先在「文件」中完成下载。") }
        let hash = try result.get()
        try write(ticket, to: ticket.receipt)
        return hash
    }

    // Reject external references, protected media and invalid streams, and request an actual decoded frame.
    static func inspect(_ url: URL, poster: URL? = nil) async throws -> (duration: Double, audio: Bool) {
        let movie = asset(url)
        let (playable, protected, time) = try await movie.load(.isPlayable, .hasProtectedContent, .duration)
        guard playable, !protected, time.seconds.isFinite, time.seconds > 0 else {
            throw Problem("系统无法离线播放此文件，请检查编码或内容保护。")
        }
        if url.pathExtension == "movpkg" {
            guard movie.assetCache?.isPlayableOffline == true else { throw Problem("HLS 未完整保存，请重新下载。") }
            let audio = try await inspectStream(movie, poster: poster)
            return (time.seconds, audio)
        }
        guard let track = try await movie.loadTracks(withMediaType: .video).first,
              try await track.load(.isDecodable) else { throw Problem("没有可解码的视频轨道。") }
        let tracks = try await movie.loadTracks(withMediaType: .audio)
        var audio = false
        for track in tracks {
            if (try? await track.load(.isDecodable)) == true { audio = true; break }
        }
        if !tracks.isEmpty && !audio { throw Problem("设备无法解码音轨，建议使用 AAC 音频。") }
        let generator = AVAssetImageGenerator(asset: movie)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 880, height: 540)
        let frame = try await generator.image(at: CMTime(seconds: min(time.seconds * 0.17, 147), preferredTimescale: 600))
        writePoster(frame.image, to: poster)
        return (time.seconds, audio)
    }

    // Offline HLS often has no AVAsset tracks or I-frame playlist. Check a
    // rendered frame and the actual selection instead of relying on track metadata.
    @MainActor
    private static func inspectStream(_ movie: AVURLAsset, poster: URL?) async throws -> Bool {
        let item = AVPlayerItem(asset: movie)
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: nil)
        item.add(output)
        let player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.play()
        defer { player.pause(); player.replaceCurrentItem(with: nil) }
        let deadline = ContinuousClock.now + .seconds(12)
        while ContinuousClock.now < deadline {
            try Task.checkCancellation()
            if item.status == .failed { throw item.error ?? Problem("无法播放 HLS 离线包。") }
            if item.status == .readyToPlay,
               let buffer = output.copyPixelBuffer(forItemTime: item.currentTime(), itemTimeForDisplay: nil) {
                if let poster {
                    let frame = CIImage(cvPixelBuffer: buffer)
                    let scale = min(1, 880 / frame.extent.width, 540 / frame.extent.height)
                    let small = frame.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                    if let image = CIContext().createCGImage(small, from: small.extent) {
                        writePoster(image, to: poster)
                    }
                }
                return item.tracks.contains { $0.isEnabled && $0.assetTrack?.mediaType == .audio }
            }
            try await Task.sleep(for: .milliseconds(60))
        }
        throw Problem("HLS 离线包未能解码出视频画面。")
    }

    private static func writePoster(_ image: CGImage, to poster: URL?) {
        if let poster, let encoder = CGImageDestinationCreateWithURL(poster as CFURL, UTType.jpeg.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(encoder, image, [kCGImageDestinationLossyCompressionQuality: 0.77] as CFDictionary)
            _ = CGImageDestinationFinalize(encoder)
        }
    }
}

// Keep paths out of library snapshots, and tolerate a changed iOS container UUID.
struct StreamReference: Codable {
    let relativePath: String
    let digest: String

    init(location: URL, source: URL) throws {
        let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path + "/"
        let raw = location.path
        let clean = raw.hasPrefix("/.nofollow/") ? String(raw.dropFirst("/.nofollow".count)) : raw
        let path = URL(fileURLWithPath: clean).resolvingSymlinksInPath().path
        guard location.isFileURL, path.hasPrefix(home) else { throw Problem("系统返回了无法访问的离线包路径。") }
        relativePath = String(path.dropFirst(home.count))
        digest = SHA256.hash(data: Data(source.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
        guard url != nil else { throw Problem("系统返回了无效的离线包。") }
    }

    var url: URL? {
        let parts = relativePath.components(separatedBy: "/")
        guard parts.first == "Library", parts.count >= 3, relativePath.hasSuffix(".movpkg"),
              !parts.contains(where: { ["", ".", ".."].contains($0) }) else { return nil }
        let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath()
        let result = home.appendingPathComponent(relativePath, isDirectory: true)
        guard result.resolvingSymlinksInPath().path == result.path else { return nil }
        return result
    }
}

enum Resources {
    static func file(_ name: String, _ ext: String) -> URL? {
        if let main = Bundle.main.url(forResource: name, withExtension: ext) { return main }
        #if SWIFT_PACKAGE
        return Bundle.module.url(forResource: name, withExtension: ext)
        #else
        return nil
        #endif
    }
}
