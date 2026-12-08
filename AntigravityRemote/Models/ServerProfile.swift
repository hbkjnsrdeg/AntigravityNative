import Foundation

struct ServerProfile: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var lanURL: String
    var relayURL: String
    var apiPrefix: String
    var wsPath: String
    var healthPath: String
    var trustSelfSigned: Bool

    init(id: UUID = UUID(),
         name: String,
         lanURL: String,
         relayURL: String = "https://antigravity.google",
         apiPrefix: String = "/api",
         wsPath: String = "/ws",
         healthPath: String = "/api/health",
         trustSelfSigned: Bool = true) {
        self.id = id
        self.name = name
        self.lanURL = lanURL
        self.relayURL = relayURL
        self.apiPrefix = apiPrefix
        self.wsPath = wsPath
        self.healthPath = healthPath
        self.trustSelfSigned = trustSelfSigned
    }

    static func makeDefault() -> ServerProfile {
        ServerProfile(name: "本机 Agent",
                      lanURL: "http://192.168.1.100:8787",
                      relayURL: "https://antigravity.google",
                      apiPrefix: "/api",
                      wsPath: "/ws",
                      healthPath: "/api/health",
                      trustSelfSigned: true)
    }

    static func sanitizeBase(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return "" }
        let lower = value.lowercased()
        if !lower.hasPrefix("http://") && !lower.hasPrefix("https://") {
            value = "http://" + value
        }
        while value.hasSuffix("/") {
            value.removeLast()
        }
        return value
    }

    static func normalizePath(_ raw: String, fallback: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { value = fallback }
        if !value.hasPrefix("/") { value = "/" + value }
        while value.count > 1 && value.hasSuffix("/") {
            value.removeLast()
        }
        return value
    }

    func baseURLString(for channel: Channel) -> String {
        switch channel {
        case .lan: return ServerProfile.sanitizeBase(lanURL)
        case .relay: return ServerProfile.sanitizeBase(relayURL)
        case .offline: return ServerProfile.sanitizeBase(relayURL)
        }
    }

    func restBaseString(for channel: Channel) -> String {
        let base = baseURLString(for: channel)
        guard !base.isEmpty else { return "" }
        let prefix = ServerProfile.normalizePath(apiPrefix, fallback: "/api")
        return base + prefix
    }

    func restURL(path: String, channel: Channel) -> URL? {
        let base = restBaseString(for: channel)
        guard !base.isEmpty else { return nil }
        var trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("/") { trimmed.removeFirst() }
        return URL(string: base + "/" + trimmed)
    }

    func probeURL() -> URL? {
        let base = ServerProfile.sanitizeBase(lanURL)
        guard !base.isEmpty else { return nil }
        let path = ServerProfile.normalizePath(healthPath, fallback: "/api/health")
        return URL(string: base + path)
    }

    func webSocketURL(sessionId: String, channel: Channel) -> URL? {
        let base = baseURLString(for: channel)
        guard !base.isEmpty, var components = URLComponents(string: base) else { return nil }
        components.scheme = (components.scheme == "https") ? "wss" : "ws"
        let wsBase = ServerProfile.normalizePath(wsPath, fallback: "/ws")
        components.path = wsBase + "/sessions/" + sessionId
        components.query = nil
        components.fragment = nil
        return components.url
    }

    var summary: String {
        let lan = ServerProfile.sanitizeBase(lanURL)
        let relay = ServerProfile.sanitizeBase(relayURL)
        return "LAN " + lan + "  |  RELAY " + relay
    }

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && !ServerProfile.sanitizeBase(lanURL).isEmpty
    }
}
