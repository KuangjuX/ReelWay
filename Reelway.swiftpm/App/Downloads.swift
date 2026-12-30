import Foundation

func secureURL(_ raw: String) -> URL? {
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard text.count <= 8192, let url = URL(string: text),
          url.scheme?.lowercased() == "https", let host = url.host, !host.isEmpty,
          url.user == nil, url.password == nil else { return nil }
    return url
}

// Delegate callbacks are serialized. Move the system's temporary file before returning,
// then let the library process a durable receipt even after a background launch.
final class Downloads: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    static let shared = Downloads()
    static let name = (Bundle.main.bundleIdentifier ?? "app.reelway") + ".movies.v1"
    @MainActor var finishedEvents: (() -> Void)?
    private var failed: Set<Int> = []
    private var lastUpdate: [Int: Date] = [:]
    private let callbacks: OperationQueue = {
        let q = OperationQueue()
        q.maxConcurrentOperationCount = 1
        return q
    }()
    private lazy var session: URLSession = {
        #if os(iOS) && !SWIFT_PACKAGE
        let config = URLSessionConfiguration.background(withIdentifier: Self.name)
        config.sessionSendsLaunchEvents = true
        config.isDiscretionary = false
        #else
        let config = URLSessionConfiguration.default
        #endif
        config.allowsCellularAccess = false
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 24 * 60 * 60
        return URLSession(configuration: config, delegate: self, delegateQueue: callbacks)
    }()

    @MainActor func reconnect() {
        session.getAllTasks { tasks in
            for task in tasks {
                guard let t = Self.ticket(task) else { continue }
                DispatchQueue.main.async {
                    Shelf.shared.connect(t, existing: true)
                }
            }
        }
    }
    @MainActor func begin(_ url: URL, title: String, hls: Bool = false) throws {
        let ext = url.pathExtension.lowercased()
        if hls || ext == "m3u8" {
            let fallback = url.deletingPathExtension().lastPathComponent
            let name = title.isEmpty ? (fallback.isEmpty ? "HLS 影片" : fallback) : title
            HLSDownloads.shared.begin(url, title: String(name.prefix(128)))
            return
        }
        guard !["html","htm","mpd","mkv","avi","webm","ts","m4a","zip","torrent"].contains(ext)
        else { throw Problem("请提供视频直链或 M3U8 点播地址。网页请用「浏览器搜片」打开。") }
        let fallback = Disk.formats.contains(ext) ? (url.deletingPathExtension().lastPathComponent.removingPercentEncoding ?? "") : ""
        let name = title.isEmpty ? (fallback.isEmpty ? "网络影片" : fallback) : title
        let ticket = Ticket(id: UUID().uuidString, title: String(name.prefix(128)),
                            ext: Disk.formats.contains(ext) ? ext : "mp4")
        let label = try JSONEncoder().encode(ticket).base64EncodedString()
        let task = session.downloadTask(with: url)
        task.taskDescription = label
        Shelf.shared.connect(ticket, existing: false)
        task.resume()
    }
    @MainActor func cancel(_ id: String) {
        session.getAllTasks { tasks in
            for task in tasks where Self.ticket(task)?.id == id { task.cancel() }
        }
    }
    private static func ticket(_ task: URLSessionTask) -> Ticket? {
        guard let s = task.taskDescription, let bytes = Data(base64Encoded: s),
              let t = try? JSONDecoder().decode(Ticket.self, from: bytes),
              UUID(uuidString: t.id) != nil, Disk.formats.contains(t.ext) else { return nil }
        return t
    }
    private func validate(_ task: URLSessionTask) throws {
        guard let response = task.response as? HTTPURLResponse,
              response.url?.scheme?.lowercased() == "https", response.statusCode == 200 else {
            throw Problem("服务器未返回完整的 HTTPS 文件。链接可能已失效或需要登录。")
        }
        let mime = response.mimeType?.lowercased() ?? ""
        if mime.hasPrefix("text/") || mime.contains("html") || mime.contains("json") || mime.contains("mpegurl") {
            throw Problem("链接指向网页或播放列表。请用「浏览器搜片」打开网页，或指定 HLS 下载。")
        }
    }
    func urlSession(_ session: URLSession, downloadTask task: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten count: Int64,
                    totalBytesExpectedToWrite expected: Int64) {
        let key = task.taskIdentifier
        guard !failed.contains(key), let t = Self.ticket(task) else { return }
        let now = Date()
        if let last = lastUpdate[key], now.timeIntervalSince(last) < 0.4 { return }
        lastUpdate[key] = now
        do {
            try validate(task)
            try Disk.checkSpace(bytes: max(0, expected - count))
            let ratio = expected > 0 ? min(Double(count) / Double(expected), 1) : -1
            let size = ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
            DispatchQueue.main.async { Shelf.shared.progress(t, "已下载 " + size, ratio) }
        } catch {
            failed.insert(key)
            task.cancel()
            let message = error.localizedDescription
            DispatchQueue.main.async { Shelf.shared.fail(t, message) }
        }
    }
    func urlSession(_ session: URLSession, downloadTask task: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        guard let original = Self.ticket(task), !failed.contains(task.taskIdentifier) else { return }
        let suggested = ((task.response?.suggestedFilename ?? "") as NSString).pathExtension.lowercased()
        let ext = task.response?.mimeType == "video/quicktime" ? "mov" :
            (Disk.formats.contains(suggested) ? suggested : original.ext)
        let t = Ticket(id: original.id, title: original.title, ext: ext)
        do {
            try validate(task)
            let expected = task.countOfBytesExpectedToReceive
            let actual = Disk.size(location)
            guard actual > 0, expected <= 0 || expected == actual else { throw Problem("下载不完整，请重新获取。") }
            try Disk.prepare()
            try Disk.fm.createDirectory(at: t.dir, withIntermediateDirectories: true)
            try Disk.fm.moveItem(at: location, to: t.url)
            try Disk.write(t, to: t.receipt)
            DispatchQueue.main.async { Shelf.shared.enqueue(t) }
        } catch {
            failed.insert(task.taskIdentifier)
            let message = error.localizedDescription
            DispatchQueue.main.async { Shelf.shared.fail(t, message) }
        }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lastUpdate.removeValue(forKey: task.taskIdentifier)
        guard failed.remove(task.taskIdentifier) == nil, let error, let t = Self.ticket(task) else { return }
        let message = (error as? URLError)?.code == .cancelled ? "下载已取消。" : error.localizedDescription
        DispatchQueue.main.async { Shelf.shared.fail(t, message) }
    }
    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        DispatchQueue.main.async {
            let done = self.finishedEvents
            self.finishedEvents = nil
            done?()
        }
    }
}
