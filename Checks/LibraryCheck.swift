#if REELWAY_CHECKS
import AppKit
import WebKit

// A real WKWebView, native bridge and isolated library. Bonjour is restricted to loopback.
@main @MainActor
struct LibraryCheck {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        Task {
            do {
                try await run()
                print("通过：WebKit 握手、样片入库、去重、进度恢复、Bonjour 配对与下载入库。")
                exit(0)
            } catch {
                print("片库检查失败：", error)
                exit(1)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { exit(2) }
        app.run()
    }

    static func run() async throws {
        defer { try? Disk.fm.removeItem(at: Disk.root) }
        guard HomeLibrary.available else { throw Problem("缺少本地网络声明。") }
        let bridge = Bridge()
        let page = bridge.makePage()
        page.setFrameSize(NSSize(width: 820, height: 950))
        func waitFor(_ expression: String) async throws {
            for _ in 0..<120 {
                if (try? await page.evaluateJavaScript(expression) as? Bool) == true { return }
                try await Task.sleep(nanoseconds: 100_000_000)
            }
            throw Problem("等待页面状态超时 " + expression)
        }
        try await waitFor("!!document.querySelector('[data-id=nearby]')")
        try await page.evaluateJavaScript("document.querySelector('[data-act=keepSample]').click()")
        try await waitFor("state.items.length === 1 && state.jobs[0]?.state === 'done'")
        try await waitFor("posts.has(state.items[0].id)")
        try await page.evaluateJavaScript("window.webkit.messageHandlers.reelway.postMessage({action:'keepSample'});void 0")
        try await waitFor("state.jobs.length === 2 && state.jobs[0].detail.includes('已跳过')")
        let entries = try Disk.directories(Disk.library)
        guard entries.count == 1, let id = entries.first?.lastPathComponent else {
            throw Problem("样片未去重。")
        }
        try await page.evaluateJavaScript("document.querySelector('[data-id=library]').click()")
        try await page.evaluateJavaScript("document.querySelector('.card [data-act=trip]').click()")
        try await waitFor("state.items[0].trip")
        Shelf.shared.remember(id, position: 8.5)
        let reopened = Shelf()
        reopened.start()
        reopened.handle(["action": "play", "id": id])
        guard let playing = reopened.playing, playing.start == 8.5, Disk.size(playing.url) > 0 else {
            throw Problem("重新读取片库后无法续播。")
        }
        let saved = try Disk.read(Film.self, at: playing.url.deletingLastPathComponent().appendingPathComponent("info.json"))
        guard saved.trip, saved.position == 8.5 else { throw Problem("片单或进度未保存。") }

        // Use a second, temporary copy as the host's film. Only the host knows its path.
        let remote = Film(id: UUID().uuidString, title: "从 Mac 接收", ext: saved.ext, bytes: saved.bytes,
                          digest: saved.digest, duration: saved.duration, audio: saved.audio)
        try Disk.fm.createDirectory(at: remote.dir, withIntermediateDirectories: true)
        try Disk.fm.copyItem(at: saved.url, to: remote.url)
        Shelf.shared.handle(["action": "remove", "id": id])
        try await waitFor("state.items.length === 0")
        let host = HomeLibrary { _ in }
        defer { host.stop() }
        try host.share([remote])
        try await page.evaluateJavaScript("document.querySelector('[data-id=nearby]').click()")
        try await page.evaluateJavaScript("document.querySelector('[data-act=browse]').click()")
        try await waitFor("!!document.querySelector('[data-act=pair]')")
        try await page.evaluateJavaScript("document.querySelector('[data-act=pair]').click()")
        page.callAsyncJavaScript("""
            document.querySelector('#f_code').value = code
            document.querySelector('#modal form').requestSubmit()
            """, arguments: ["code": host.state.code], in: nil, in: .page, completionHandler: nil)
        try await waitFor("!!document.querySelector('[data-act=pick]')")
        try await page.evaluateJavaScript("document.querySelector('[data-act=pick]').click()")
        try await page.evaluateJavaScript("document.querySelector('[data-act=pull]').click()")
        try await waitFor("state.items.length === 1 && state.jobs[0].state === 'done'")
        try await waitFor("state.items[0].title === '从 Mac 接收' && !state.items[0].trip && !state.items[0].position")
        Shelf.shared.stopSharing()
        try await waitFor("nearby.phase === 'idle' && nearby.movies.length === 0")
        let browser = MovieBrowser()
        browser.page.setFrameSize(NSSize(width: 820, height: 940))
        browser.page.loadHTMLString("""
        <title>本地浏览器样例</title>
        <video preload="none" src=""><source src=""></video>
        <a href="" download>空地址</a>
        <video preload="none"><source src="/one.mp4" type="video/mp4"></video>
        <a href="/one.mp4">重复链接</a>
        <a href="https://cdn.example.org/v/master.m3u8?test=1">点播</a>
        <video controlslist="nodownload" preload="none" src="/hidden.mp4"></video>
        <a href="/hidden.mp4">不允许下载</a>
        <a href="http://example.org/m.mov">非 HTTPS</a>
        <a href="javascript:alert(1)">非影片</a>
        """, baseURL: URL(string: "https://example.org/library/"))
        for _ in 0..<60 where browser.links.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        guard browser.links.map(\.format) == ["MP4", "HLS"],
              browser.links.first?.url.absoluteString == "https://example.org/one.mp4",
              (try await browser.page.evaluateJavaScript("!!window.webkit?.messageHandlers?.reelway") as? Bool) == false
        else { throw Problem("浏览器媒体识别或消息隔离失败。") }
        try await browser.page.evaluateJavaScript("document.body.insertAdjacentHTML('beforeend','<a href=/extra.mov>更多</a>')")
        await browser.scan()
        guard browser.links.last?.format == "MOV" else { throw Problem("动态更新后未识别 MOV。") }
        browser.message = "上一页"
        try await browser.page.evaluateJavaScript("""
            history.pushState(null, '', '/play/2');
            document.title = '第二部';
            document.body.innerHTML = '<a href="/two.m4v">保存</a>';
            """)
        for _ in 0..<60 {
            if browser.links.first?.format == "M4V" { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        guard browser.address == "https://example.org/play/2", browser.message.isEmpty,
              browser.title == "第二部", browser.links.map(\.format) == ["M4V"] else {
            throw Problem("站内切换影片后没有正确更新地址或识别结果。")
        }
        let base = URL(string: "https://example.org/hls/master.m3u8")!
        let variants = try HLSPlaylist.children("#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=500000\nlow.m3u8", base: base)
        guard variants.map(\.absoluteString) == ["https://example.org/hls/low.m3u8"] else {
            throw Problem("清晰度列表解析失败。")
        }
        for invalid in ["<html>login</html>", "#EXTM3U\n#EXTINF:2,\na.ts",
                        "#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI=\"secret\"\n#EXTINF:2,\na.ts\n#EXT-X-ENDLIST",
                        "#EXTM3U\n#EXTINF:2,\nfile:///a.ts\n#EXT-X-ENDLIST"] {
            guard (try? HLSPlaylist.children(invalid, base: base)) == nil else { throw Problem("错误接受了无效 HLS。") }
        }
        print("通过：独立网页、动态视频、去重、下载限制、HLS 点播与加密内容拒绝。")
        if let arg = ProcessInfo.processInfo.environment["REELWAY_TEST_PLAYLIST"], let url = URL(string: arg),
           url.host == "127.0.0.1" {
            try Downloads.shared.begin(url, title: "HLS 样片")
            try await waitFor("state.jobs[0].title === 'HLS 样片' && state.jobs[0].state !== 'busy'")
            let detail = try await page.evaluateJavaScript("state.jobs[0].detail")
            try await waitFor("state.items.some(f=>f.ext==='hls') || state.jobs[0].state==='failed'")
            let downloaded = try Disk.directories(Disk.library).compactMap {
                try? Disk.read(Film.self, at: $0.appendingPathComponent("info.json"))
            }.first { $0.ext == "hls" }
            guard let downloaded else { throw Problem("HLS 入库失败 " + String(describing: detail)) }
            let package = downloaded.url
            defer { if package.pathExtension == "movpkg" { try? Disk.fm.removeItem(at: package) } }
            guard downloaded.available, downloaded.bytes > 0, abs(downloaded.duration - 24) < 1,
                  downloaded.audio, Disk.size(downloaded.image) > 0 else { throw Problem("离线包或音视频检查失败。") }
            let switchOff = url.deletingLastPathComponent().appendingPathComponent("offline")
            let (_, response) = try await URLSession.shared.data(from: switchOff)
            guard (response as? HTTPURLResponse)?.statusCode == 204 else { throw Problem("关闭样片服务器失败。") }
            let report = try await Disk.inspect(package)
            guard report.audio && abs(report.duration - 24) < 1 else { throw Problem("断网复检失败。") }
            Shelf.shared.remember(downloaded.id, position: 4.5)
            let again = Shelf()
            again.start()
            again.handle(["action":"play", "id":downloaded.id])
            guard again.playing?.url == package, again.playing?.start == 4.5 else {
                throw Problem("HLS 重开后未恢复。")
            }
            Shelf.shared.handle(["action":"remove", "id":downloaded.id])
            guard !Disk.fm.fileExists(atPath: package.path) else { throw Problem("HLS 删除后仍占用空间。") }
            print("通过：HLS 下载、离线包校验、封面、音轨、重新打开与删除。")
        }
        guard try Disk.directories(Disk.pending).isEmpty else { throw Problem("传输后存在暂存文件。") }
    }
}
#endif
