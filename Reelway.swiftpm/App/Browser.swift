import SwiftUI
import WebKit

struct BrowserRequest: Identifiable {
    let id = UUID()
    let url: URL
}

struct MediaLink: Identifiable, Equatable {
    let url: URL
    let format: String
    var id: URL { url }

    init?(_ text: String, type: String = "", video: Bool = false) {
        guard let url = secureURL(text) else { return nil }
        let ext = url.pathExtension.lowercased()
        let mime = type.lowercased().split(separator: ";").first.map(String.init) ?? ""
        if ext == "m3u8" || mime.contains("mpegurl") { format = "HLS" }
        else if Disk.formats.contains(ext) { format = ext.uppercased() }
        else if ["video/mp4", "video/quicktime", "video/x-m4v"].contains(mime) {
            format = mime == "video/quicktime" ? "MOV" : "MP4"
        } else if video && mime.isEmpty && ext.isEmpty {
            format = "视频"
        } else { return nil }
        self.url = url
    }
}

// Web content has neither the library's message handler nor its data store.
// Inspect only explicit DOM links and media elements, in an isolated JS world.
@MainActor
final class MovieBrowser: NSObject, ObservableObject, WKNavigationDelegate {
    let page: WKWebView
    @Published var address = ""
    @Published var progress = 0.0
    @Published var message = ""
    @Published var links: [MediaLink] = []
    @Published var canBack = false
    @Published var canForward = false
    @Published var showLinks = false
    @Published var title = ""
    private var observations: [NSKeyValueObservation] = []
    private var generation = 0
    private var scanTask: Task<Void, Never>?

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        #if os(iOS)
        config.allowsInlineMediaPlayback = true
        #endif
        page = WKWebView(frame: .zero, configuration: config)
        super.init()
        page.navigationDelegate = self
        page.allowsBackForwardNavigationGestures = true
        observations = [
            page.observe(\.estimatedProgress) { [weak self] page, _ in
                Task { @MainActor in self?.progress = page.estimatedProgress }
            },
            page.observe(\.url) { [weak self] _, _ in
                Task { @MainActor in self?.locationChanged() }
            },
            page.observe(\.canGoBack) { [weak self] page, _ in
                Task { @MainActor in self?.canBack = page.canGoBack }
            },
            page.observe(\.canGoForward) { [weak self] page, _ in
                Task { @MainActor in self?.canForward = page.canGoForward }
            }
        ]
    }

    // pushState/replaceState can switch films without starting a WKNavigation.
    private func locationChanged() {
        guard let url = page.url else { return }
        address = url.absoluteString
        if !page.isLoading && !showLinks {
            resetResults()
            scheduleScan()
        }
    }

    func visit(_ url: URL) {
        guard secureURL(url.absoluteString) != nil else { message = "只支持 HTTPS 网页。"; return }
        address = url.absoluteString
        message = ""
        if let link = MediaLink(address) {
            present(link)
            return
        }
        page.load(URLRequest(url: url))
    }

    func go() {
        let input = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return }
        if let url = secureURL(input) { visit(url); return }
        guard !input.contains("://"), !input.lowercased().hasPrefix("javascript:") else {
            message = "请输入不含账号密码的 HTTPS 网址。"
            return
        }
        if !input.contains(" "), input.contains("."), let url = secureURL("https://" + input) {
            visit(url)
        } else {
            var components = URLComponents(string: "https://www.bing.com/search")
            components?.queryItems = [URLQueryItem(name: "q", value: input)]
            if let url = components?.url { visit(url) }
        }
    }

    private func present(_ link: MediaLink) {
        scanTask?.cancel()
        generation += 1
        links = [link]
        title = String(link.url.deletingPathExtension().lastPathComponent.prefix(128))
        showLinks = true
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url, secureURL(url.absoluteString) != nil else {
            decisionHandler(.cancel)
            return
        }
        if action.targetFrame == nil {
            decisionHandler(.cancel)
            if action.navigationType == .linkActivated { visit(url) }
        } else if action.targetFrame?.isMainFrame == true, action.navigationType == .linkActivated,
                  let link = MediaLink(url.absoluteString) {
            decisionHandler(.cancel)
            present(link)
        } else { decisionHandler(.allow) }
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if response.isForMainFrame, let url = response.response.url,
           let link = MediaLink(url.absoluteString, type: response.response.mimeType ?? "") {
            decisionHandler(.cancel)
            present(link)
            return
        }
        decisionHandler(response.canShowMIMEType ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        resetResults()
    }

    private func resetResults() {
        generation += 1
        scanTask?.cancel()
        message = ""
        links.removeAll()
        showLinks = false
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        scheduleScan()
    }

    private func scheduleScan() {
        scanTask?.cancel()
        scanTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            await self?.scan()
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled, self?.showLinks == false { await self?.scan() }
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        report(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        report(error)
    }

    private func report(_ error: Error) {
        let e = error as NSError
        if e.code == NSURLErrorCancelled || (e.domain == WKError.errorDomain && e.code == 102) { return }
        message = "网页加载失败，请检查网址和网络。"
        progress = 0
    }

    static let scanScript = """
    (() => {
      const found = [], seen = new Set(), blocked = new Set();
      function add(url, type, video) {
        if (!url || url === document.URL || seen.has(url) || found.length >= 80 || url.length > 8192) return;
        if (!/^https:/i.test(url) || blocked.has(url)) return;
        seen.add(url);
        found.push({url, type: (type || '').slice(0,100), video});
      }
      for (const v of document.querySelectorAll('video')) {
        const sources = [v, ...v.querySelectorAll('source')];
        if (v.mediaKeys || /(?:^|\\s)nodownload(?:\\s|$)/i.test(v.getAttribute('controlslist') || '')) {
          for (const s of sources) blocked.add(s.src);
          blocked.add(v.currentSrc);
        }
      }
      for (const v of document.querySelectorAll('video')) {
        for (const s of v.querySelectorAll('source[src]')) {
          if (s.getAttribute('src').trim()) add(s.src, s.type, true);
        }
        if (v.currentSrc) add(v.currentSrc, v.type, true);
        else if (v.getAttribute('src')?.trim()) add(v.src, v.type, true);
      }
      for (const a of document.querySelectorAll('a[href]')) {
        if (!a.getAttribute('href').trim()) continue;
        if (a.hasAttribute('download') || /\\.(?:mp4|m4v|mov|m3u8)$/i.test(a.pathname) || /video|mpegurl/i.test(a.type))
          add(a.href, a.type, a.hasAttribute('download'));
      }
      return found;
    })()
    """

    func scan() async {
        let token = generation
        do {
            let value: Any = try await withCheckedThrowingContinuation { continuation in
                page.evaluateJavaScript(Self.scanScript, in: nil, in: .defaultClient) { result in
                    continuation.resume(with: result)
                }
            }
            guard token == generation, !Task.isCancelled, !showLinks else { return }
            title = String((page.title ?? "").prefix(128))
            links = (value as? [[String: Any]] ?? []).compactMap { row in
                MediaLink(row["url"] as? String ?? "", type: row["type"] as? String ?? "",
                          video: row["video"] as? Bool == true)
            }
        } catch {
            if token == generation { message = "此页面暂时无法识别，请在网页加载完成后重试。" }
        }
    }

    func inspect() async {
        if page.url != nil { await scan() }
        if links.isEmpty {
            message = "未发现视频直链。可先在网页上播放，再点识别。平台专用播放器可能无法保存。"
        } else {
            message = ""
            showLinks = true
        }
    }
}

#if os(iOS)
private struct RemotePage: UIViewRepresentable {
    let page: WKWebView
    func makeUIView(context: Context) -> WKWebView { page }
    func updateUIView(_ view: WKWebView, context: Context) {}
}
#else
private struct RemotePage: NSViewRepresentable {
    let page: WKWebView
    func makeNSView(context: Context) -> WKWebView { page }
    func updateNSView(_ view: WKWebView, context: Context) {}
}
#endif

@MainActor
struct BrowserSheet: View {
    let request: BrowserRequest
    @StateObject private var browser = MovieBrowser()
    @Environment(\.dismiss) private var dismiss
    @State private var started = false
    @State private var saved = false
    private let accent = Color(red: 1, green: 0.74, blue: 0.46)

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button("完成") { dismiss() }.frame(minHeight: 44)
                HStack {
                    Image(systemName: "globe").foregroundStyle(.secondary)
                    TextField("搜索片名或输入 HTTPS 网址", text: $browser.address)
                        .textFieldStyle(.plain)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .keyboardType(.webSearch)
                        .textInputAutocapitalization(.never)
                        .submitLabel(.go)
                        #endif
                        .onSubmit { browser.go() }
                    Button { browser.go() } label: { Image(systemName: "arrow.right.circle.fill") }
                        .accessibilityLabel("前往")
                }
                .padding(10).background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
            }.padding(.horizontal).padding(.vertical, 6)
            ProgressView(value: browser.progress).opacity(browser.progress > 0 && browser.progress < 1 ? 1 : 0)
            RemotePage(page: browser.page)
            if !browser.message.isEmpty {
                Text(browser.message).font(.callout).foregroundStyle(accent).padding(10)
            }
            HStack(spacing: 4) {
                Button { browser.page.goBack() } label: { Image(systemName: "chevron.backward").frame(width: 42,height: 44) }
                    .disabled(!browser.canBack).accessibilityLabel("后退")
                Button { browser.page.goForward() } label: { Image(systemName: "chevron.forward").frame(width: 42,height: 44) }
                    .disabled(!browser.canForward).accessibilityLabel("前进")
                Button { browser.page.reload() } label: { Image(systemName: "arrow.clockwise").frame(width: 42,height: 44) }
                    .accessibilityLabel("刷新")
                Spacer()
                Button { Task { await browser.inspect() } } label: {
                    Label(browser.links.isEmpty ? "识别视频" : "视频 · \(browser.links.count)", systemImage: "arrow.down.circle.fill")
                        .font(.headline).padding(.horizontal, 15).frame(minHeight: 42)
                        .background(accent, in: Capsule()).foregroundStyle(.black)
                }
            }.padding(.horizontal,12).padding(.vertical,8)
        }
        .buttonStyle(.plain).tint(accent)
        .preferredColorScheme(.dark)
        .background(Color(red: 0.05, green: 0.065, blue: 0.09))
        #if os(macOS)
        .frame(minWidth: 620, idealWidth: 930, minHeight: 430, idealHeight: 690)
        #endif
        .onAppear {
            guard !started else { return }
            started = true
            browser.visit(request.url)
        }
        .onDisappear { browser.page.stopLoading() }
        .sheet(isPresented: $browser.showLinks, onDismiss: {
            if saved { dismiss() }
        }) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("保存到本机").font(.title2.bold())
                    Spacer()
                    Button("返回网页") { browser.showLinks = false }
                }
                TextField("片名（选填）", text: $browser.title).textFieldStyle(.roundedBorder)
                Text("请仅保存允许下载的影片。HLS 支持未加密点播，离线包仅在本机播放。")
                    .font(.callout).foregroundStyle(.secondary)
                ScrollView {
                    ForEach(browser.links) { link in
                        Button {
                            do {
                                try Shelf.shared.saveFromWeb(link, title: browser.title)
                                saved = true
                                browser.showLinks = false
                            } catch { browser.message = error.localizedDescription; browser.showLinks = false }
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(link.url.host ?? "").font(.headline).lineLimit(1)
                                    Text(link.format + " · " + link.url.lastPathComponent)
                                        .font(.caption).lineLimit(2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Label("保存", systemImage: "arrow.down.circle").foregroundStyle(accent)
                            }.padding(14).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                        }.buttonStyle(.plain)
                    }
                }
            }.padding(20).preferredColorScheme(.dark)
            #if os(macOS)
            .frame(width: 460, height: 360)
            #else
            .presentationDetents([.medium, .large])
            #endif
        }
    }
}
