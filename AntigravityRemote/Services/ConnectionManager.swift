import Foundation
import Network

final class ConnectionManager: ObservableObject {

    // MARK: - 发布状态

    @Published private(set) var profiles: [ServerProfile] = []
    @Published var mode: ConnectionMode = .auto {
        didSet {
            guard isLoaded else { return }
            saveSettings()
            reevaluate(reason: "mode-change")
        }
    }
    @Published var probeInterval: TimeInterval = 15 {
        didSet {
            guard isLoaded else { return }
            saveSettings()
            scheduleTimer()
        }
    }
    @Published private(set) var activeProfileID: UUID?
    @Published private(set) var channel: Channel = .offline
    @Published private(set) var latencyMs: Int?
    @Published private(set) var isProbing: Bool = false
    @Published private(set) var networkText: String = "检测中"
    @Published private(set) var statusDetail: String = "尚未探测"
    @Published private(set) var lastProbeDate: Date?
    @Published private(set) var lastErrorMessage: String?

    static let intervalOptions: [TimeInterval] = [10, 15, 30, 60]

    // MARK: - 内部

    private enum Keys {
        static let profiles = "ar.native.profiles.v1"
        static let activeID = "ar.native.activeProfileID.v1"
        static let mode = "ar.native.mode.v1"
        static let interval = "ar.native.probeInterval.v1"
    }

    private let defaults = UserDefaults.standard
    private let pathMonitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "com.yg.antigravitynative.pathmonitor")
    private var timer: Timer?
    private var currentPath: NWPath?
    private var isLoaded = false

    var activeProfile: ServerProfile? {
        if let id = activeProfileID, let match = profiles.first(where: { $0.id == id }) {
            return match
        }
        return profiles.first
    }

    var isOnCellular: Bool {
        return currentPath?.usesInterfaceType(.cellular) ?? false
    }

    var restBaseDisplay: String {
        guard let profile = activeProfile else { return "未配置" }
        return profile.restBaseString(for: channel)
    }

    var intervalLabel: String {
        return String(Int(probeInterval)) + " 秒"
    }

    // MARK: - 生命周期

    init() {
        loadSettings()
        isLoaded = true
        startPathMonitor()
        scheduleTimer()
        reevaluate(reason: "launch")
    }

    deinit {
        timer?.invalidate()
        timer = nil
        pathMonitor.cancel()
    }

    // MARK: - 网络监听

    private func startPathMonitor() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            guard let self = self else { return }
            let description = ConnectionManager.describe(path: path)
            let satisfied = path.status == .satisfied
            DispatchQueue.main.async {
                self.currentPath = path
                self.networkText = description
                if !satisfied {
                    self.channel = .offline
                    self.latencyMs = nil
                    self.statusDetail = "无网络连接"
                } else {
                    self.reevaluate(reason: "path-change")
                }
            }
        }
        pathMonitor.start(queue: monitorQueue)
    }

    private static func describe(path: NWPath) -> String {
        if path.status != .satisfied { return "无网络" }
        var parts: [String] = []
        if path.usesInterfaceType(.wifi) { parts.append("Wi-Fi") }
        if path.usesInterfaceType(.cellular) { parts.append("蜂窝") }
        if path.usesInterfaceType(.wiredEthernet) { parts.append("有线") }
        if path.usesInterfaceType(.loopback) { parts.append("本地") }
        if parts.isEmpty { parts.append("未知网络") }
        return parts.joined(separator: " + ")
    }

    // MARK: - 定时探测

    private func scheduleTimer() {
        timer?.invalidate()
        timer = nil
        let interval = max(5.0, probeInterval)
        let newTimer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if self.mode == .relayOnly { return }
            self.reevaluate(reason: "timer")
        }
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    // MARK: - 通道决策

    func reevaluate(reason: String) {
        guard let profile = activeProfile else {
            channel = .offline
            latencyMs = nil
            statusDetail = "未配置节点"
            return
        }

        if mode == .relayOnly {
            channel = .relay
            latencyMs = nil
            statusDetail = "仅中转模式"
            return
        }

        if mode == .auto && isOnCellular {
            channel = .relay
            latencyMs = nil
            statusDetail = "蜂窝网络，直连中转"
            return
        }

        guard let probeURL = profile.probeURL() else {
            latencyMs = nil
            if mode == .lanOnly {
                channel = .offline
                statusDetail = "局域网地址无效"
            } else {
                channel = .relay
                statusDetail = "局域网地址无效，已切中转"
            }
            return
        }

        isProbing = true
        ProbeService.shared.probe(url: probeURL,
                                  allowSelfSigned: profile.trustSelfSigned,
                                  timeout: 2.0) { [weak self] result in
            guard let self = self else { return }
            self.isProbing = false
            self.lastProbeDate = Date()

            if result.reachable {
                self.channel = .lan
                self.latencyMs = result.rttMs
                self.lastErrorMessage = nil
                self.statusDetail = "局域网可达 · " + result.message
            } else {
                self.latencyMs = nil
                self.lastErrorMessage = result.message
                if self.mode == .lanOnly {
                    self.channel = .offline
                    self.statusDetail = "局域网不可达（仅局域网模式）"
                } else {
                    self.channel = .relay
                    self.statusDetail = "局域网不可达，已切中转"
                }
            }
        }
    }

    func probeNow() {
        reevaluate(reason: "manual")
    }

    func handleRequestFailure() {
        lastErrorMessage = "请求失败，正在重新选择通道"
        if mode == .relayOnly {
            channel = .offline
            statusDetail = "中转不可达"
            return
        }
        reevaluate(reason: "request-failure")
    }

    func handleStreamDisconnect() {
        lastErrorMessage = "实时流已断开，正在重新选择通道"
        if mode == .relayOnly { return }
        reevaluate(reason: "stream-disconnected")
    }

    // MARK: - 客户端构造

    func makeClient() -> AntigravityAPIClient? {
        guard let profile = activeProfile else { return nil }
        let base = profile.baseURLString(for: channel)
        guard let url = URL(string: base) else { return nil }
        return try? AntigravityAPIClient(baseURL: url,
                                        apiPrefix: profile.apiPrefix,
                                        token: token(for: profile),
                                        allowSelfSigned: profile.trustSelfSigned)
    }

    func webSocketURL(sessionId: String) -> URL? {
        guard let profile = activeProfile else { return nil }
        return profile.webSocketURL(sessionId: sessionId, channel: channel)
    }

    // MARK: - 凭据

    func token(for profile: ServerProfile) -> String? {
        return KeychainStore.read(account: KeychainStore.tokenAccount(for: profile.id))
    }

    func saveToken(_ value: String, for profile: ServerProfile) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            KeychainStore.delete(account: KeychainStore.tokenAccount(for: profile.id))
        } else {
            KeychainStore.save(trimmed, for: KeychainStore.tokenAccount(for: profile.id))
        }
    }

    // MARK: - 节点 CRUD

    func upsert(_ profile: ServerProfile) {
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }
        if activeProfileID == nil {
            activeProfileID = profile.id
        }
        saveSettings()
        if activeProfileID == profile.id {
            reevaluate(reason: "profile-updated")
        }
    }

    func delete(_ profile: ServerProfile) {
        KeychainStore.delete(account: KeychainStore.tokenAccount(for: profile.id))
        profiles.removeAll { $0.id == profile.id }
        if activeProfileID == profile.id {
            activeProfileID = profiles.first?.id
        }
        if profiles.isEmpty {
            profiles = [ServerProfile.makeDefault()]
            activeProfileID = profiles.first?.id
        }
        saveSettings()
        reevaluate(reason: "profile-deleted")
    }

    func activate(_ id: UUID) {
        activeProfileID = id
        saveSettings()
        reevaluate(reason: "profile-activated")
    }

    func updateActiveLAN(url: String) {
        guard let id = activeProfileID ?? profiles.first?.id,
              let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[index].lanURL = url
        saveSettings()
        reevaluate(reason: "lan-updated")
    }

    func setTrustSelfSigned(_ enabled: Bool) {
        guard let index = activeIndex() else { return }
        profiles[index].trustSelfSigned = enabled
        saveSettings()
    }

    private func activeIndex() -> Int? {
        guard let id = activeProfileID ?? profiles.first?.id else { return nil }
        return profiles.firstIndex(where: { $0.id == id })
    }

    // MARK: - 持久化

    private func loadSettings() {
        let decoder = JSONDecoder()
        if let data = defaults.data(forKey: Keys.profiles),
           let decoded = try? decoder.decode([ServerProfile].self, from: data),
           !decoded.isEmpty {
            profiles = decoded
        } else {
            profiles = [ServerProfile.makeDefault()]
        }

        if let raw = defaults.string(forKey: Keys.activeID), let uuid = UUID(uuidString: raw) {
            activeProfileID = uuid
        }
        if activeProfileID == nil {
            activeProfileID = profiles.first?.id
        }

        if let rawMode = defaults.string(forKey: Keys.mode),
           let decodedMode = ConnectionMode(rawValue: rawMode) {
            mode = decodedMode
        }

        let storedInterval = defaults.double(forKey: Keys.interval)
        if storedInterval > 0 {
            probeInterval = storedInterval
        }
    }

    private func saveSettings() {
        let encoder = JSONEncoder()
        if let data = try? encoder.encode(profiles) {
            defaults.set(data, forKey: Keys.profiles)
        }
        defaults.set(activeProfileID?.uuidString, forKey: Keys.activeID)
        defaults.set(mode.rawValue, forKey: Keys.mode)
        defaults.set(probeInterval, forKey: Keys.interval)
    }
}
