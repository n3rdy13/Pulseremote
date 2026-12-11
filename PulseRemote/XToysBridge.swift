import Foundation
import Security

/// Lets XToys drive the device.
///
/// In XToys you make a custom "webhook toy" and generate its websocket info (an address and a
/// token). This connects to wss://webhook.xtoys.app/<address> and turns each message XToys sends
/// into a broadcast, the same way the Control tab does. Only works while the app is on screen.
final class XToysBridge: NSObject, ObservableObject, URLSessionWebSocketDelegate {
    enum State: Equatable {
        case off, connecting, connected
        case failed(String)
    }

    @Published private(set) var state: State = .off
    @Published private(set) var lastMessage = "—"
    @Published private(set) var lastLevel: Int?
    /// Set when the Stop button turned XToys off, so the screen can say why.
    @Published private(set) var stoppedByButton = false

    @Published var enabled: Bool {
        didSet {
            guard enabled != oldValue else { return }
            UserDefaults.standard.set(enabled, forKey: Keys.enabled)
            if enabled { stoppedByButton = false; retryDelay = 2; connect() } else { disconnect() }
        }
    }
    @Published var address: String {
        didSet { UserDefaults.standard.set(address, forKey: Keys.address) }
    }
    @Published var token: String {
        didSet { Keychain.set(token, for: Keys.token) }
    }
    /// The strongest level XToys can reach (its 100%).
    @Published var maxLevel: Int {
        didSet { UserDefaults.standard.set(maxLevel, forKey: Keys.maxLevel) }
    }

    private enum Keys {
        static let enabled = "xtoysEnabled", address = "xtoysAddress", token = "xtoysToken", maxLevel = "xtoysMaxLevel"
    }

    /// No message from XToys for this long stops the device (same rule as the chat app).
    static let idleStopSeconds: TimeInterval = 30 * 60
    /// Changes closer together than this are merged, so a moving slider doesn't flood the air.
    static let minGap: TimeInterval = 0.3

    private weak var broadcaster: Broadcaster?
    private weak var player: PatternPlayer?
    private lazy var session = URLSession(configuration: .default, delegate: self, delegateQueue: .main)
    private var task: URLSessionWebSocketTask?
    /// Bumped for every new socket, so late callbacks from an old one are ignored.
    private var generation = 0
    private var retryDelay: TimeInterval = 2
    private var retryWork: DispatchWorkItem?
    private var pingTimer: Timer?
    private var holdTimer: Timer?
    private var idleTimer: Timer?
    private var lastSendAt = Date.distantPast
    private var pendingLevel: Int?
    private var pendingWork: DispatchWorkItem?

    override init() {
        let d = UserDefaults.standard
        enabled = d.bool(forKey: Keys.enabled)
        address = d.string(forKey: Keys.address) ?? ""
        token = Keychain.get(Keys.token) ?? ""
        let saved = d.integer(forKey: Keys.maxLevel)
        maxLevel = (1...DeviceProtocol.confirmedMax).contains(saved) ? saved : DeviceProtocol.confirmedMax
        super.init()
    }

    func attach(broadcaster: Broadcaster, player: PatternPlayer) {
        self.broadcaster = broadcaster
        self.player = player
        if enabled { connect() }
    }

    /// The address as typed: a bare webhook ID, or a full wss:// address.
    var url: URL? {
        var s = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if s.hasPrefix("https://") { s = "wss://" + s.dropFirst("https://".count) }
        if !s.contains("://") {
            if s.lowercased().hasPrefix("webhook.xtoys.app/") { s = "wss://" + s }
            else { s = "wss://webhook.xtoys.app/" + s }
        }
        return URL(string: s)
    }

    // MARK: - Connecting

    func connect() {
        guard enabled else { return }
        closeSocket()
        guard let url else {
            state = .failed("Paste the address from your XToys webhook toy first.")
            return
        }
        generation += 1
        let gen = generation
        state = .connecting
        var request = URLRequest(url: url)
        let t = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { request.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization") }
        let task = session.webSocketTask(with: request)
        self.task = task
        task.resume()
        receive(gen)
        pingTimer = Timer.scheduledTimer(withTimeInterval: 25, repeats: true) { [weak self] _ in
            self?.task?.sendPing { error in
                guard let error else { return }
                DispatchQueue.main.async { self?.socketFailed(gen, error.localizedDescription) }
            }
        }
    }

    func disconnect() {
        closeSocket()
        stopDevice()
        state = .off
    }

    /// The app is leaving the screen: drop the connection but stay switched on.
    func suspend() {
        closeSocket()
        stopDevice()
        if enabled { state = .connecting }
    }

    /// The app is back on screen.
    func resume() {
        if enabled { retryDelay = 2; connect() }
    }

    /// The red Stop button wins over XToys: switch it off until turned on again.
    func stopButtonPressed() {
        guard enabled else { return }
        enabled = false
        stoppedByButton = true
    }

    private func closeSocket() {
        generation += 1
        retryWork?.cancel(); retryWork = nil
        pingTimer?.invalidate(); pingTimer = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
    }

    private func receive(_ gen: Int) {
        task?.receive { [weak self] result in
            DispatchQueue.main.async {
                guard let self, gen == self.generation else { return }
                switch result {
                case .success(.string(let text)):
                    self.handle(text)
                    self.receive(gen)
                case .success(.data(let data)):
                    self.handle(String(decoding: data, as: UTF8.self))
                    self.receive(gen)
                case .success:
                    self.receive(gen)
                case .failure(let error):
                    self.socketFailed(gen, error.localizedDescription)
                }
            }
        }
    }

    private func socketFailed(_ gen: Int, _ reason: String) {
        guard gen == generation else { return }
        closeSocket()
        stopDevice()
        guard enabled else { state = .off; return }
        let hint = reason.lowercased().contains("bad response") || reason.contains("401") || reason.contains("403")
            ? " Check the address and token." : ""
        state = .failed(reason + hint)
        let work = DispatchWorkItem { [weak self] in self?.connect() }
        retryWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + retryDelay, execute: work)
        retryDelay = min(retryDelay * 2, 60)
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        guard webSocketTask === task else { return }
        state = .connected
        retryDelay = 2
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask,
                    didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        guard webSocketTask === task else { return }
        socketFailed(generation, "XToys closed the connection (\(closeCode.rawValue)).")
    }

    // MARK: - Commands

    private func handle(_ text: String) {
        let shown = text.count > 140 ? String(text.prefix(140)) + "…" : text
        guard let command = XToysMessage.parse(text) else {
            lastMessage = shown + "  (not understood)"
            return
        }
        lastMessage = shown
        resetIdleTimer()
        holdTimer?.invalidate(); holdTimer = nil
        let level = XToysMessage.level(forPercent: command.percent, maxLevel: maxLevel)
        set(level)
        if let seconds = command.seconds, level > 0 {
            holdTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
                self?.set(0)
            }
        }
    }

    /// Sends a level, merging changes that come faster than `minGap`.
    private func set(_ level: Int) {
        pendingWork?.cancel(); pendingWork = nil
        let wait = Self.minGap - Date().timeIntervalSince(lastSendAt)
        if wait > 0 && level != 0 {
            pendingLevel = level
            let work = DispatchWorkItem { [weak self] in
                guard let self, let l = self.pendingLevel else { return }
                self.pendingLevel = nil
                self.send(l)
            }
            pendingWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
        } else {
            pendingLevel = nil
            send(level)  // Stop always goes out right away.
        }
    }

    private func send(_ level: Int) {
        guard let broadcaster else { return }
        lastLevel = level
        // Skip repeats, unless something else (Control tab, a pattern) changed the device since.
        guard broadcaster.lastFrequency != level else { return }
        player?.stop(sendStop: false)
        broadcaster.send(frequency: level, label: level == 0 ? "XToys · Stop" : "XToys · F\(level)")
        lastSendAt = Date()
    }

    private func stopDevice() {
        pendingWork?.cancel(); pendingWork = nil; pendingLevel = nil
        holdTimer?.invalidate(); holdTimer = nil
        idleTimer?.invalidate(); idleTimer = nil
        if let l = lastLevel, l > 0, broadcaster?.lastFrequency == l {
            broadcaster?.send(frequency: 0, label: "XToys · Stop")
        }
        lastLevel = nil
    }

    private func resetIdleTimer() {
        idleTimer?.invalidate()
        idleTimer = Timer.scheduledTimer(withTimeInterval: Self.idleStopSeconds, repeats: false) { [weak self] _ in
            self?.holdTimer?.invalidate()
            self?.set(0)
        }
    }
}

/// The XToys token is kept in the Keychain rather than plain settings.
enum Keychain {
    private static let service = "com.n3rdy13.pulseremote"

    static func get(_ key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
            kSecAttrAccount as String: key, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func set(_ value: String, for key: String) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key,
        ]
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
}
