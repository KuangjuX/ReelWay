import Foundation
import Network

struct NearbyState: Encodable {
    struct Device: Encodable {
        let id: String
        let name: String
    }

    #if os(macOS)
    let canHost = true
    #else
    let canHost = false
    #endif
    var phase = "idle"
    var message = ""
    var name = ""
    var code = ""
    var count = 0
    var devices: [Device] = []
    var movies: [SharedMovie] = []
}

// Discovery is opt-in. Endpoint handles and the receiver's key never leave native code.
@MainActor
final class HomeLibrary {
    // Some Playground hosts may omit additional Info.plist keys. Keep the offline UI usable there.
    static var available: Bool {
        let types = Bundle.main.object(forInfoDictionaryKey: "NSBonjourServices") as? [String]
        return types?.contains(LocalTransfer.service) == true &&
            Bundle.main.object(forInfoDictionaryKey: "NSLocalNetworkUsageDescription") != nil
    }

    private let update: (NearbyState) -> Void
    private(set) var state = NearbyState()
    private var browser: NWBrowser?
    private var endpoints: [String: NWEndpoint] = [:]
    private var paired: (endpoint: NWEndpoint, code: String)?
    private var pairing: Task<Void, Never>?
    private var listener: NWListener?
    private var connections: [ObjectIdentifier: NWConnection] = [:]

    init(update: @escaping (NearbyState) -> Void) { self.update = update }

    func stop(message: String = "") {
        listener?.cancel()
        listener = nil
        for connection in connections.values { connection.cancel() }
        connections.removeAll()
        pairing?.cancel()
        pairing = nil
        paired = nil
        stopBrowsing()
        state = NearbyState()
        state.message = message
        update(state)
    }

    #if os(macOS)
    func share(_ films: [Film]) throws {
        guard state.phase == "idle" else { return }
        // A fixed allowlist prevents new imports from silently joining an existing share.
        var files: [String: (SharedMovie, URL)] = [:]
        for film in films where film.ext != "hls" && film.issue.isEmpty && Disk.size(film.url) == film.bytes {
            let movie = SharedMovie(film)
            if movie.valid { files[movie.id] = (movie, film.url) }
        }
        guard !files.isEmpty else { throw Problem("请先将可播放的影片加入本机片库。") }
        let code = LocalTransfer.newCode()
        let parameters = try LocalTransfer.parameters(code: code)
        parameters.acceptLocalOnly = true
        #if REELWAY_CHECKS
        parameters.requiredInterfaceType = .loopback
        #endif
        let host = try NWListener(using: parameters)
        let name = "映途 Mac · " + String(Int.random(in: 1000...9999))
        host.service = NWListener.Service(name: name, type: LocalTransfer.service, domain: "local.")
        host.stateUpdateHandler = { [weak self, weak host] value in
            Task { @MainActor in
                guard let self, let host, self.listener === host else { return }
                switch value {
                case .ready:
                    self.state.phase = "sharing"
                    self.state.code = code
                    self.update(self.state)
                case .failed, .waiting:
                    self.stop(message: "共享未能启动，请检查网络和系统设置中的本地网络权限。")
                default: break
                }
            }
        }
        host.newConnectionHandler = { [weak self, weak host, files] connection in
            Task { @MainActor in
                guard let self, let host, self.listener === host, self.connections.count < 4 else {
                    connection.cancel()
                    return
                }
                let key = ObjectIdentifier(connection)
                self.connections[key] = connection
                defer { self.connections[key] = nil }
                try? await LocalTransfer.serve(connection, library: files)
            }
        }
        listener = host
        state.phase = "starting"
        state.name = name
        state.count = files.count
        state.message = ""
        update(state)
        host.start(queue: .main)
    }
    #endif

    private func stopBrowsing() {
        browser?.cancel()
        browser = nil
        endpoints.removeAll()
        state.devices.removeAll()
    }

    func browse() {
        guard state.phase == "idle" else { return }
        let parameters = NWParameters.tcp
        #if REELWAY_CHECKS
        parameters.requiredInterfaceType = .loopback
        #endif
        let search = NWBrowser(for: .bonjour(type: LocalTransfer.service, domain: "local."), using: parameters)
        search.stateUpdateHandler = { [weak self, weak search] value in
            Task { @MainActor in
                guard let self, let search, self.browser === search else { return }
                switch value {
                case .failed, .waiting:
                    self.stop(message: "无法查找 Mac。请连接同一 Wi-Fi，并在系统设置中允许映途访问本地网络。")
                default: break
                }
            }
        }
        search.browseResultsChangedHandler = { [weak self, weak search] results, _ in
            Task { @MainActor in
                guard let self, let search, self.browser === search else { return }
                var found: [String: NWEndpoint] = [:]
                var devices: [NearbyState.Device] = []
                for result in results {
                    guard case .service(let name, _, _, _) = result.endpoint else { continue }
                    let id = self.endpoints.first(where: { $0.value == result.endpoint })?.key ?? UUID().uuidString
                    found[id] = result.endpoint
                    devices.append(.init(id: id, name: name))
                }
                self.endpoints = found
                self.state.devices = devices.sorted { $0.name < $1.name }
                self.update(self.state)
            }
        }
        browser = search
        state.phase = "searching"
        state.message = ""
        update(state)
        search.start(queue: .main)
    }

    func pair(id: String, input: String) throws {
        guard state.phase == "searching", let endpoint = endpoints[id],
              let device = state.devices.first(where: { $0.id == id }) else {
            throw Problem("找不到这台 Mac，请重新查找。")
        }
        paired = (endpoint, try LocalTransfer.normalize(input))
        state.name = device.name
        state.phase = "pairing"
        state.message = ""
        update(state)
        pairing = Task {
            do {
                let movies = try await LocalTransfer.catalog(connection())
                try Task.checkCancellation()
                stopBrowsing()
                state.phase = "connected"
                state.movies = movies
            } catch {
                guard !Task.isCancelled else { return }
                paired = nil
                state.phase = "searching"
                state.message = "连接失败，请核对配对码并确认 Mac 仍在共享。"
            }
            update(state)
        }
    }

    func connection() throws -> NWConnection {
        guard let paired else { throw Problem("请先连接家庭片库。") }
        return NWConnection(to: paired.endpoint, using: try LocalTransfer.parameters(code: paired.code))
    }
}
