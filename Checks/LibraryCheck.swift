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
        guard try Disk.directories(Disk.pending).isEmpty else { throw Problem("传输后存在暂存文件。") }
    }
}
#endif
