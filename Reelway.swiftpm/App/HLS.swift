import AVFoundation
import Foundation

// Check the master and all advertised renditions before allowing AVFoundation
// to choose a quality. No key fetches, cookies or browser credentials.
enum HLSPlaylist {
    static func allowed(_ url: URL) -> Bool {
        #if REELWAY_CHECKS
        if url.scheme == "http" && url.host == "127.0.0.1" { return true }
        #endif
        return secureURL(url.absoluteString) != nil
    }

    static func children(_ body: String, base: URL) throws -> [URL] {
        let lines = body.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        guard lines.first == "#EXTM3U" else { throw Problem("返回的不是 HLS 播放列表。") }
        let master = lines.contains { $0.hasPrefix("#EXT-X-STREAM-INF:") }
        var children: [URL] = []
        var segments = 0
        func resolve(_ value: String) throws -> URL {
            guard let url = URL(string: value, relativeTo: base)?.absoluteURL, allowed(url) else {
                throw Problem("播放列表包含不支持的地址，请使用 HTTPS 片源。")
            }
            return url
        }
        for line in lines {
            if line.hasPrefix("#EXT-X-SESSION-KEY:") ||
                (line.hasPrefix("#EXT-X-KEY:") && line != "#EXT-X-KEY:METHOD=NONE") {
                throw Problem("此片源有加密或内容保护，请使用原平台的离线功能。")
            }
            if line.hasPrefix("#EXT-X-CONTENT-STEERING:") || line.hasPrefix("#EXT-X-DEFINE:") {
                throw Problem("暂不支持需要动态选择地址的播放列表。")
            }
            if line.hasPrefix("#") {
                if line.hasPrefix("#EXT-X-"), let start = line.range(of: "URI=\"")?.upperBound,
                   let end = line[start...].firstIndex(of: "\"") {
                    let url = try resolve(String(line[start..<end]))
                    if line.hasPrefix("#EXT-X-MEDIA:") || line.hasPrefix("#EXT-X-I-FRAME-STREAM-INF:") {
                        children.append(url)
                    }
                }
            } else if !line.isEmpty {
                let url = try resolve(line)
                if master { children.append(url) } else { segments += 1 }
            }
        }
        if master {
            guard !children.isEmpty, children.count <= 48 else { throw Problem("HLS 清晰度列表无效或过大。") }
        } else {
            guard lines.contains("#EXT-X-ENDLIST"), segments > 0, lines.contains(where: { $0.hasPrefix("#EXTINF:") }) else {
                throw Problem("仅支持已结束的 HLS 点播影片，直播和不完整的列表无法保存。")
            }
        }
        return children
    }

    static func validate(_ url: URL) async throws {
        let config = URLSessionConfiguration.ephemeral
        config.allowsCellularAccess = false
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 18
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        var pending = [url]
        var visited = Set<URL>()
        var foundMedia = false
        while let next = pending.popLast() {
            try Task.checkCancellation()
            guard visited.insert(next).inserted else { continue }
            guard visited.count <= 49, allowed(next) else { throw Problem("无效或过于复杂的 HLS 地址。") }
            let (stream, response) = try await session.bytes(from: next)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, let base = http.url, allowed(base) else {
                throw Problem("无法读取 HLS 地址，请确认链接有效且无需登录。")
            }
            var data = Data()
            for try await byte in stream {
                guard data.count < 2 * 1024 * 1024 else { throw Problem("HLS 播放列表超过 2 MiB。") }
                data.append(byte)
            }
            let links = try children(String(decoding: data, as: UTF8.self), base: base)
            if links.isEmpty { foundMedia = true }
            pending.append(contentsOf: links)
        }
        guard foundMedia else { throw Problem("未找到可下载的 HLS 点播内容。") }
    }
}

@MainActor
final class HLSDownloads: NSObject, @preconcurrency AVAssetDownloadDelegate {
    static let shared = HLSDownloads()
    static let name = (Bundle.main.bundleIdentifier ?? "app.reelway") + ".hls.v1"
    var finishedEvents: (() -> Void)?
    private var preparing: [String: Task<Void, Never>] = [:]
    private var transfers: [String: AVAssetDownloadTask] = [:]
    private var observations: [String: NSKeyValueObservation] = [:]
    private var locationErrors: [String: String] = [:]
    private lazy var session: AVAssetDownloadURLSession = {
        let config = URLSessionConfiguration.background(withIdentifier: Self.name)
        config.isDiscretionary = false
        config.allowsCellularAccess = false
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        return AVAssetDownloadURLSession(configuration: config, assetDownloadDelegate: self, delegateQueue: .main)
    }()

    func begin(_ url: URL, title: String) {
        let ticket = Ticket(id: UUID().uuidString, title: title, ext: "hls")
        Shelf.shared.connect(ticket, existing: false)
        Shelf.shared.progress(ticket, "检查 HLS 点播列表", -1)
        preparing[ticket.id] = Task {
            defer { preparing[ticket.id] = nil }
            do {
                try Disk.checkSpace(bytes: 1)
                try await HLSPlaylist.validate(url)
                try Task.checkCancellation()
                let asset = AVURLAsset(url: url, options: [AVURLAssetAllowsCellularAccessKey: false])
                let config = AVAssetDownloadConfiguration(asset: asset, title: title)
                let task = session.makeAssetDownloadTask(downloadConfiguration: config)
                task.taskDescription = try JSONEncoder().encode(ticket).base64EncodedString()
                track(task, ticket)
                task.resume()
            } catch {
                Shelf.shared.fail(ticket, Task.isCancelled ? "下载已取消。" : error.localizedDescription)
            }
        }
    }

    func cancel(_ id: String) -> Bool {
        if let operation = preparing[id] { operation.cancel(); return true }
        guard let download = transfers[id] else { return false }
        download.cancel()
        return true
    }

    private func ticket(_ task: URLSessionTask) -> Ticket? {
        guard let text = task.taskDescription, let data = Data(base64Encoded: text),
              let ticket = try? JSONDecoder().decode(Ticket.self, from: data),
              UUID(uuidString: ticket.id) != nil, ticket.ext == "hls" else { return nil }
        return ticket
    }

    func reconnect() {
        Task {
            for case let task as AVAssetDownloadTask in await session.allTasks {
                guard let t = ticket(task), task.state != .completed, transfers[t.id] == nil else { continue }
                Shelf.shared.connect(t, existing: true)
                track(task, t)
            }
        }
    }

    private func track(_ task: AVAssetDownloadTask, _ t: Ticket) {
        transfers[t.id] = task
        Shelf.shared.progress(t, "正在保存 HLS 离线包", -1)
        observations[t.id] = task.progress.observe(\.fractionCompleted, options: [.new]) { progress, _ in
            let fraction = progress.fractionCompleted
            DispatchQueue.main.async { [weak self] in
                guard self?.transfers[t.id] != nil, fraction.isFinite, fraction > 0 else { return }
                Shelf.shared.progress(t, "正在保存 HLS 离线包", min(fraction, 1))
            }
        }
    }

    // The system owns the .movpkg directory. Persist the reference across background launches.
    private func record(_ task: AVAssetDownloadTask, _ location: URL) {
        guard let t = ticket(task), locationErrors[t.id] == nil else { return }
        do {
            let ref = try StreamReference(location: location, source: task.urlAsset.url)
            try Disk.write(ref, to: referenceURL(t))
        } catch {
            locationErrors[t.id] = error.localizedDescription
            task.cancel()
        }
    }

    private func referenceURL(_ t: Ticket) -> URL { Disk.root.appendingPathComponent(t.id + ".stream.json") }

    @available(iOS 18, *)
    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, willDownloadTo location: URL) {
        record(assetDownloadTask, location)
    }

    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didFinishDownloadingTo location: URL) {
        record(assetDownloadTask, location)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let t = ticket(task) else { return }
        transfers[t.id] = nil
        observations[t.id] = nil
        let file = referenceURL(t)
        defer { try? Disk.fm.removeItem(at: file) }
        do {
            if let message = locationErrors.removeValue(forKey: t.id) { throw Problem(message) }
            if let error {
                throw Problem((error as? URLError)?.code == .cancelled ? "下载已取消。" : error.localizedDescription)
            }
            let ref = try Disk.read(StreamReference.self, at: file)
            try Disk.fm.createDirectory(at: t.dir, withIntermediateDirectories: true)
            try Disk.write(ref, to: t.dir.appendingPathComponent("stream.json"))
            try Disk.write(t, to: t.receipt)
            Shelf.shared.enqueue(t)
        } catch {
            if let ref = try? Disk.read(StreamReference.self, at: file), let package = ref.url {
                try? Disk.fm.removeItem(at: package)
            }
            Shelf.shared.fail(t, error.localizedDescription)
        }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        let done = finishedEvents
        finishedEvents = nil
        done?()
    }
}
