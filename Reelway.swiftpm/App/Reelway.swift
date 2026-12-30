import SwiftUI
import WebKit
import AVKit
import Combine
import UniformTypeIdentifiers
import CoreTransferable
#if os(iOS)
import UIKit
#else
import AppKit
#endif

#if os(iOS)
@MainActor
final class Lifecycle: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        switch identifier {
        case Downloads.name: Downloads.shared.finishedEvents = completionHandler
        case HLSDownloads.name: HLSDownloads.shared.finishedEvents = completionHandler
        default: completionHandler(); return
        }
        Shelf.shared.start()
    }
}
#endif

#if !REELWAY_CHECKS
@main
#endif
@MainActor
struct ReelwayApp: App {
    #if os(iOS)
    @UIApplicationDelegateAdaptor(Lifecycle.self) private var lifecycle
    #endif
    var body: some Scene {
        #if os(macOS)
        Window("映途", id: "cinema") {
            Home().frame(minWidth: 640, minHeight: 460)
                .onDisappear { Shelf.shared.stopSharing() }
        }
        .defaultSize(width: 1180, height: 810)
        #else
        WindowGroup { Home() }
        #endif
    }
}

extension Film: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .mpeg4Movie) { (film: Film) in
            SentTransferredFile(film.url)
        }
            .exportingCondition { $0.ext == "mp4" || $0.ext == "m4v" }
        FileRepresentation(exportedContentType: .quickTimeMovie) { (film: Film) in
            SentTransferredFile(film.url)
        }
            .exportingCondition { $0.ext == "mov" }
    }
    var exportTitle: String {
        let base = title.components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "-")
        return String(base.prefix(70)) + "." + (ext == "mov" ? "mov" : "mp4")
    }
}

@MainActor
struct Home: View {
    @ObservedObject private var shelf = Shelf.shared
    @Environment(\.scenePhase) private var phase
    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.065, blue: 0.09).ignoresSafeArea()
            LibraryPage()
            #if os(macOS)
            if let item = shelf.playing { Screening(item: item).id(item.id) }
            #endif
        }
        .preferredColorScheme(.dark)
        .task { shelf.start() }
        .onChange(of: phase) { _, p in if p == .active { shelf.publish() } }
        .sheet(item: $shelf.browsing) { request in BrowserSheet(request: request) }
        .fileImporter(isPresented: $shelf.importing,
                      allowedContentTypes: [.mpeg4Movie, .quickTimeMovie, UTType(filenameExtension: "m4v") ?? .movie],
                      allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): shelf.importFiles(urls)
            case .failure(let error): shelf.toast(error.localizedDescription)
            }
        }
        .fileExporter(isPresented: $shelf.exporting, item: shelf.export,
                      contentTypes: [shelf.export?.ext == "mov" ? .quickTimeMovie : .mpeg4Movie],
                      defaultFilename: shelf.export?.exportTitle, onCompletion: { result in
            switch result {
            case .success: shelf.toast("已导出，可在另一台设备上从「文件」导入。")
            case .failure(let error): shelf.toast(error.localizedDescription)
            }
            shelf.export = nil
        }, onCancellation: { shelf.export = nil })
        #if os(iOS)
        .fullScreenCover(item: $shelf.playing) { item in
            Screening(item: item).interactiveDismissDisabled()
        }
        #endif
    }
}

// Only a single bundled document may use the bridge. No remote pages, file picker paths
// or arbitrary JavaScript are accepted from a download or an external site.
@MainActor
final class Bridge: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    private let entry = Resources.file("Reelway", "html")
    func makePage() -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(self, name: "reelway")
        let page = WKWebView(frame: .zero, configuration: config)
        page.navigationDelegate = self
        #if os(iOS)
        page.isOpaque = false
        page.backgroundColor = .clear
        page.scrollView.contentInsetAdjustmentBehavior = .never
        #endif
        Shelf.shared.page = page
        if let entry {
            page.loadFileURL(entry, allowingReadAccessTo: entry.deletingLastPathComponent())
        } else {
            page.loadHTMLString("<body style='color:white;background:#10151c'>缺少 Reelway.html 资源，请检查工程配置。</body>", baseURL: nil)
        }
        return page
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let local = action.request.url?.standardizedFileURL == entry?.standardizedFileURL
        decisionHandler((entry != nil && local && action.targetFrame?.isMainFrame == true) ||
                        (entry == nil && action.request.url?.absoluteString == "about:blank") ? .allow : .cancel)
    }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "reelway", message.frameInfo.isMainFrame, let entry,
              message.webView?.url?.standardizedFileURL == entry.standardizedFileURL,
              let body = message.body as? [String: Any] else { return }
        Shelf.shared.handle(body)
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }
}

#if os(iOS)
@MainActor
struct LibraryPage: UIViewRepresentable {
    func makeCoordinator() -> Bridge { Bridge() }
    func makeUIView(context: Context) -> WKWebView { context.coordinator.makePage() }
    func updateUIView(_ view: WKWebView, context: Context) {}
}
#else
@MainActor
struct LibraryPage: NSViewRepresentable {
    func makeCoordinator() -> Bridge { Bridge() }
    func makeNSView(context: Context) -> WKWebView { context.coordinator.makePage() }
    func updateNSView(_ view: WKWebView, context: Context) {}
}
#endif

@MainActor
struct Screening: View {
    let item: Playback
    @State private var player = AVPlayer()
    @State private var observer: Any?
    @State private var error: String?
    @State private var ready = false
    @Environment(\.scenePhase) private var phase
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { close() } label: {
                    Label("返回", systemImage: "chevron.backward").frame(minHeight: 44)
                }.buttonStyle(.plain)
                Spacer()
                Text(item.title).font(.headline).lineLimit(1)
                Spacer()
                Button("从头播") {
                    player.seek(to: .zero)
                    player.play()
                }.buttonStyle(.plain).frame(minHeight: 44)
            }.padding(.horizontal, 20)
            if let error {
                Spacer()
                Text(error).multilineTextAlignment(.center).padding()
                Spacer()
            } else {
                VideoPlayer(player: player).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.white)
        .background(Color.black.ignoresSafeArea())
        .task {
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try? AVAudioSession.sharedInstance().setActive(true)
            #endif
            let media = AVPlayerItem(asset: Disk.asset(item.url))
            player.replaceCurrentItem(with: media)
            if item.start > 0 {
                let point = CMTime(seconds: item.start, preferredTimescale: 600)
                _ = await player.seek(to: point, toleranceBefore: .zero, toleranceAfter: .zero)
            }
            guard !Task.isCancelled else { return }
            ready = true
            let id = item.id
            observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 5, preferredTimescale: 600),
                                                       queue: .main) { time in
                let seconds = time.seconds
                DispatchQueue.main.async {
                    if Shelf.shared.playing?.id == id { Shelf.shared.remember(id, position: seconds) }
                }
            }
            player.play()
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { note in
            if let media = note.object as? AVPlayerItem, media === player.currentItem {
                Shelf.shared.remember(item.id, position: player.currentTime().seconds, done: true)
            }
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            if let media = player.currentItem, media.status == .failed || player.status == .failed {
                error = media.error?.localizedDescription ?? "无法播放这部影片。请检查文件是否完整。"
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime)) { note in
            if let media = note.object as? AVPlayerItem, media === player.currentItem {
                error = "播放中断，影片文件可能损坏。请检查原件后重新导入。"
            }
        }
        .onChange(of: phase) { _, p in if p != .active { save() } }
        .onDisappear {
            if let observer { player.removeTimeObserver(observer); self.observer = nil }
            player.pause()
            save()
            player.replaceCurrentItem(with: nil)
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            #endif
            Shelf.shared.publish()
        }
    }
    private func save() {
        guard ready, error == nil else { return }
        Shelf.shared.remember(item.id, position: player.currentTime().seconds)
    }
    private func close() {
        player.pause()
        save()
        Shelf.shared.playing = nil
    }
}
