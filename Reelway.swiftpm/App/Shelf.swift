import SwiftUI
import WebKit
#if os(iOS)
import UIKit
#else
import AppKit
#endif
import UniformTypeIdentifiers

struct Playback: Identifiable {
    let id: String
    let title: String
    let url: URL
    let start: Double
}
private struct Snapshot: Encodable {
    let items: [Film]
    let notes: [Reminder]
    let jobs: [Transfer]
    let free: Int64
    let checking: Bool
    let warning: String
}
private struct Poster: Encodable { let id: String; let jpeg: String }
private enum Source {
    case staged
    case file(URL)
    case nearby(SharedMovie)
}

@MainActor
final class Shelf: ObservableObject {
    static let shared = Shelf()
    @Published var browsing: BrowserRequest?
    @Published var importing = false
    @Published var playing: Playback?
    @Published var exporting = false
    @Published var export: Film?
    weak var page: WKWebView?

    private var films: [Film] = []
    private var notes: [Reminder] = []
    private var jobs: [Transfer] = []
    private var queue: [(Ticket, Source)] = []
    private lazy var home = HomeLibrary { [weak self] state in self?.send("nearby", state) }
    private var active: Task<Void, Never>?
    private var busy: String?
    private var checking = false
    private var started = false
    private var canWriteNotes = true
    private var warning = ""
    private var running = Set<String>()

    func start() {
        guard !started else { return }
        started = true
        do {
            try Disk.prepare()
            for dir in try Disk.directories(Disk.library) {
                guard var f = try? Disk.read(Film.self, at: dir.appendingPathComponent("info.json")),
                      dir.lastPathComponent == f.id, (Disk.formats.contains(f.ext) || f.ext == "hls") else {
                    warning = "有影片的目录信息损坏，已保留其文件。"
                    continue
                }
                if !f.available { f.issue = "文件缺失或大小变化，请重新导入。" }
                films.append(f)
            }
            films.sort { $0.added > $1.added }
            if Disk.fm.fileExists(atPath: Disk.notes.path) {
                do { notes = try Disk.read([Reminder].self, at: Disk.notes) }
                catch { canWriteNotes = false; warning = "平台记录无法读取，已保护旧文件。" }
            }
            for dir in try Disk.directories(Disk.pending) {
                guard let t = try? Disk.read(Ticket.self, at: dir.appendingPathComponent("ready.json")),
                      dir.lastPathComponent == t.id, (Disk.formats.contains(t.ext) || t.ext == "hls") else {
                    try? Disk.removePackage(in: dir)
                    try? Disk.fm.removeItem(at: dir)
                    continue
                }
                enqueue(t)
            }
        } catch { warning = "本机存储暂时不可用，" + error.localizedDescription }
        Downloads.shared.reconnect()
        HLSDownloads.shared.reconnect()
        publish()
    }

    private func send<T: Encodable>(_ event: String, _ object: T) {
        guard let page, let data = try? JSONEncoder().encode(object),
              let body = String(data: data, encoding: .utf8) else { return }
        page.callAsyncJavaScript("window.receive(kind, JSON.parse(body))",
            arguments: ["kind": event, "body": body], in: nil, in: .page, completionHandler: nil)
    }
    func toast(_ text: String) { send("toast", text) }
    func publish() {
        send("state", Snapshot(items: films, notes: notes, jobs: jobs, free: Disk.free,
                               checking: checking, warning: warning))
    }
    private func poster(_ film: Film) {
        if let data = try? Data(contentsOf: film.image), data.count < 1_000_000 {
            send("poster", Poster(id: film.id, jpeg: data.base64EncodedString()))
        }
    }
    private func setJob(_ job: Transfer) {
        if let i = jobs.firstIndex(where: { $0.id == job.id }) { jobs[i] = job }
        else { jobs.insert(job, at: 0) }
        send("jobs", jobs)
    }
    func connect(_ t: Ticket, existing: Bool) {
        guard !running.contains(t.id), !films.contains(where: { $0.id == t.id }),
              !jobs.contains(where: { $0.id == t.id }) else { return }
        setJob(Transfer(id: t.id, title: t.title, detail: existing ? "已恢复下载任务" : "正在连接 · 等待 Wi-Fi", cancel: true))
    }
    func progress(_ t: Ticket, _ detail: String, _ value: Double) {
        guard var job = jobs.first(where: { $0.id == t.id }), job.state == "busy" else { return }
        job.progress = value
        job.detail = detail
        setJob(job)
    }
    func fail(_ t: Ticket, _ message: String) {
        if t.ext == "hls" { try? Disk.removePackage(in: t.dir) }
        try? Disk.fm.removeItem(at: t.dir)
        setJob(Transfer(id: t.id, title: t.title, detail: message, state: "failed"))
        toast(message)
        publish()
    }
    func importFiles(_ urls: [URL]) {
        for url in urls {
            let ext = url.pathExtension.lowercased()
            let t = Ticket(id: UUID().uuidString, title: String(url.deletingPathExtension().lastPathComponent.prefix(128)), ext: ext)
            guard Disk.formats.contains(ext) else { fail(t, "请选择 MP4、MOV 或 M4V 文件。"); continue }
            enqueue(t, source: .file(url))
        }
        send("tab", "jobs")
    }
    func enqueue(_ ticket: Ticket) {
        enqueue(ticket, source: .staged)
    }
    private func enqueue(_ ticket: Ticket, source: Source) {
        guard running.insert(ticket.id).inserted else { return }
        var job = Transfer(id: ticket.id, title: ticket.title, detail: "等待入库")
        if case .nearby(let movie) = source {
            job.remoteID = movie.id
            job.cancel = true
            job.detail = "等待从 Mac 下载"
        }
        setJob(job)
        queue.append((ticket, source))
        next()
    }

    private func pull(_ ids: [String]) throws {
        guard home.state.phase == "connected" else { throw Problem("请先连接家庭片库。") }
        let requested = Set(ids)
        let pending = Set(jobs.filter { $0.state == "busy" }.compactMap(\.remoteID))
        var known = Set(films.filter { $0.issue.isEmpty }.map(\.digest))
        var bytes: Int64 = 0
        var movies: [SharedMovie] = []
        for movie in home.state.movies where requested.contains(movie.id) && !pending.contains(movie.id) {
            guard known.insert(movie.digest).inserted else { continue }
            guard movie.bytes <= Int64.max - bytes else { throw Problem("影片总大小超出限制。") }
            bytes += movie.bytes
            movies.append(movie)
        }
        guard !movies.isEmpty else { throw Problem("影片已在本机或任务列表中。") }
        try Disk.checkSpace(bytes: bytes)
        for movie in movies {
            let ticket = Ticket(id: UUID().uuidString, title: movie.title, ext: movie.ext,
                                expectedDigest: movie.digest)
            enqueue(ticket, source: .nearby(movie))
        }
        send("tab", "jobs")
    }

    private func cancel(_ id: String) {
        guard let job = jobs.first(where: { $0.id == id && $0.cancel }) else { return }
        guard job.remoteID != nil else {
            if !HLSDownloads.shared.cancel(id) { Downloads.shared.cancel(id) }
            return
        }
        if let index = queue.firstIndex(where: { $0.0.id == id }) {
            let (ticket, _) = queue.remove(at: index)
            running.remove(id)
            fail(ticket, "已取消从 Mac 下载。")
        } else if busy == id {
            active?.cancel()
        }
    }

    func stopSharing() {
        for job in jobs where job.cancel && job.remoteID != nil { cancel(job.id) }
        home.stop()
    }

    private func receive(_ movie: SharedMovie, ticket: Ticket) async throws {
        try Disk.fm.createDirectory(at: ticket.dir, withIntermediateDirectories: true)
        progress(ticket, "正在连接 Mac", -1)
        do {
            try Task.checkCancellation()
            let connection = try home.connection()
            try await LocalTransfer.download(movie, via: connection, to: ticket.url) { value in
                DispatchQueue.main.async { Shelf.shared.progress(ticket, "正在从 Mac 下载", value) }
            }
            try Task.checkCancellation()
        } catch {
            if Task.isCancelled { throw Problem("已取消从 Mac 下载。") }
            if error is Problem { throw error }
            throw Problem("从 Mac 下载中断，请确认两台设备仍在同一网络后重试。")
        }
        guard var job = jobs.first(where: { $0.id == ticket.id }) else { throw Problem("任务不存在。") }
        job.cancel = false
        setJob(job)
        try Disk.write(ticket, to: ticket.receipt)
    }

    private func next() {
        guard busy == nil, !queue.isEmpty else { return }
        let (t, source) = queue.removeFirst()
        busy = t.id
        active = Task {
            defer {
                running.remove(t.id)
                active = nil
                busy = nil
                next()
            }
            do {
                let message: String
                switch source {
                case .nearby(let movie):
                    try await receive(movie, ticket: t)
                    message = "核对 Mac 原件"
                case .file: message = "正在复制到本机"
                case .staged: message = "校验下载文件"
                }
                progress(t, message, 0)
                let hash = try await Task.detached(priority: .utility) { () throws -> String in
                    let update: @Sendable (Double) -> Void = { v in
                        DispatchQueue.main.async { Shelf.shared.progress(t, message, v) }
                    }
                    if case .file(let url) = source { return try Disk.importFile(url, ticket: t, progress: update) }
                    if t.ext == "hls" {
                        return try Disk.read(StreamReference.self, at: t.dir.appendingPathComponent("stream.json")).digest
                    }
                    return try Disk.digest(t.url, progress: update)
                }.value
                try t.verify(hash)
                if let old = films.first(where: { $0.digest == hash && $0.issue.isEmpty && $0.available }) {
                    if t.ext == "hls" && t.url != old.url { try? Disk.removePackage(in: t.dir) }
                    try? Disk.fm.removeItem(at: t.dir)
                    let reason = t.ext == "hls" ? "此链接已保存为「" + old.title + "」" : "已跳过，与「" + old.title + "」完全相同"
                    setJob(Transfer(id: t.id, title: t.title, detail: reason, progress: 1, state: "done"))
                    publish()
                    return
                }
                progress(t, "检查音视频轨道和画面", -1)
                let report = try await Disk.inspect(t.url, poster: t.dir.appendingPathComponent("still.jpg"))
                let bytes = try await Task.detached(priority: .utility) {
                    t.ext == "hls" ? try Disk.packageBytes(t.url) : Disk.size(t.url)
                }.value
                guard bytes > 0 else { throw Problem("影片文件不可用。") }
                let f = Film(id: t.id, title: t.title, ext: t.ext, bytes: bytes,
                             digest: hash, duration: report.duration, audio: report.audio)
                try f.save(in: t.dir)
                try Disk.fm.moveItem(at: t.dir, to: f.dir)
                try? Disk.fm.removeItem(at: f.dir.appendingPathComponent("ready.json"))
                films.insert(f, at: 0)
                setJob(Transfer(id: t.id, title: f.title, detail: report.audio ? "已存本机" : "已存本机 · 无音轨",
                                progress: 1, state: "done"))
                publish()
                poster(f)
                toast("已添加「" + f.title + "」")
            } catch { fail(t, error.localizedDescription) }
        }
    }

    private func check(tripOnly: Bool) {
        let selected = films.filter { !tripOnly || $0.trip }
        guard !checking, !selected.isEmpty else { return }
        checking = true
        publish()
        Task {
            var failed = 0
            for candidate in selected {
                var reason = ""
                do {
                    guard candidate.available else { throw Problem("文件不完整") }
                    _ = try await Disk.inspect(candidate.url)
                } catch { reason = error.localizedDescription; failed += 1 }
                guard let i = films.firstIndex(where: { $0.id == candidate.id }) else { continue }
                films[i].checked = Date().timeIntervalSince1970
                films[i].issue = reason
                do { try films[i].save() } catch { toast(error.localizedDescription) }
            }
            checking = false
            publish()
            toast("已检查 \(selected.count) 部，\(failed) 部异常。建议再用飞行模式试播。")
        }
    }
    func remember(_ id: String, position: Double, done: Bool = false) {
        guard let i = films.firstIndex(where: { $0.id == id }), position.isFinite else { return }
        films[i].position = done ? films[i].duration : max(0, min(position, films[i].duration))
        films[i].last = Date().timeIntervalSince1970
        do { try films[i].save() } catch { toast("保存进度失败，" + error.localizedDescription) }
    }
    func saveFromWeb(_ link: MediaLink, title: String) throws {
        try Downloads.shared.begin(link.url, title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                                   hls: link.format == "HLS")
        send("tab", "jobs")
    }

    func handle(_ payload: [String: Any]) {
        func text(_ key: String) -> String { (payload[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        let action = text("action"), id = text("id")
        do {
            switch action {
            case "ready":
                start()
                publish()
                if HomeLibrary.available { send("nearby", home.state) }
                for f in films { poster(f) }
            #if os(macOS)
            case "share" where HomeLibrary.available: try home.share(films)
            #endif
            case "browse" where HomeLibrary.available: home.browse()
            case "pair": try home.pair(id: id, input: text("code"))
            case "pull": try pull(payload["ids"] as? [String] ?? [])
            case "disconnect" where HomeLibrary.available: stopSharing()
            case "import": importing = true
            case "web":
                guard let link = secureURL(text("url")) else { throw Problem("请使用有效的 HTTPS 网页地址。") }
                browsing = BrowserRequest(url: link)
            case "download":
                guard let link = secureURL(text("url")) else { throw Problem("请输入有效的 HTTPS 直链。") }
                try Downloads.shared.begin(link, title: text("title"), hls: text("format") == "hls")
                send("tab", "jobs")
            case "cancel": cancel(id)
            case "clear": jobs.removeAll { $0.state != "busy" }; publish()
            case "open":
                guard let link = secureURL(text("url")) else { throw Problem("只允许打开 HTTPS 地址。") }
                #if os(iOS)
                UIApplication.shared.open(link)
                #else
                NSWorkspace.shared.open(link)
                #endif
            case "keepSample":
                guard let url = Resources.file("Crossing", "mp4") else { throw Problem("找不到短片资源。") }
                enqueue(Ticket(id: UUID().uuidString, title: "暮色列车", ext: "mp4"), source: .file(url))
                send("tab", "jobs")
            case "sample":
                guard let url = Resources.file("Crossing", "mp4") else { throw Problem("找不到短片资源。") }
                playing = Playback(id: "sample", title: "暮色列车 · 无声样片", url: url, start: 0)
            case "note", "forget":
                guard canWriteNotes else { throw Problem("平台记录只读。") }
                var list = notes
                if action == "note" {
                    guard !text("title").isEmpty, !text("platform").isEmpty, text("link").isEmpty || secureURL(text("link")) != nil
                    else { throw Problem("请检查片名、平台和 HTTPS 地址。") }
                    let record = Reminder(id: UUID().uuidString, title: String(text("title").prefix(128)),
                                          platform: String(text("platform").prefix(48)), expiry: String(text("expiry").prefix(10)), link: text("link"))
                    list.insert(record, at: 0)
                } else { list.removeAll { $0.id == id } }
                try Disk.write(list, to: Disk.notes)
                notes = list
                publish()
                if action == "note" { send("tab", "notes") }
            case "check": check(tripOnly: payload["trip"] as? Bool == true)
            default:
                guard let i = films.firstIndex(where: { $0.id == id }) else { return }
                var f = films[i]
                switch action {
                case "play", "export":
                    guard f.available else {
                        films[i].issue = "文件缺失或大小异常"
                        publish()
                        throw Problem("请重新导入完整的影片。")
                    }
                    if action == "export" {
                        guard f.ext != "hls" else { throw Problem("HLS 离线包仅可在本机播放。") }
                        export = f; exporting = true; return
                    }
                    let time = f.position >= f.duration - 0.5 ? 0 : f.position
                    playing = Playback(id: f.id, title: f.title, url: f.url, start: time)
                case "trip":
                    f.trip.toggle()
                    try f.save()
                    films[i] = f
                    publish()
                case "remove":
                    guard !checking, playing?.id != id, !exporting else { throw Problem("操作进行中，稍后再试。") }
                    if f.ext == "hls" { try Disk.removePackage(in: f.dir) }
                    if Disk.fm.fileExists(atPath: f.dir.path) { try Disk.fm.removeItem(at: f.dir) }
                    films.remove(at: i)
                    publish()
                case "rename":
                    guard !text("title").isEmpty else { return }
                    f.title = String(text("title").prefix(128))
                    try f.save()
                    films[i] = f
                    publish()
                case "reset": remember(id, position: 0); publish()
                default: break
                }
            }
        } catch { toast(error.localizedDescription) }
    }
}
