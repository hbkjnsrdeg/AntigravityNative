import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case http(Int, String)
    case decoding(String)
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "接口地址无效"
        case .http(let code, let body):
            let suffix = body.isEmpty ? "" : " · " + body
            return "HTTP " + String(code) + suffix
        case .decoding(let message):
            return "解析失败：" + message
        case .transport(let message):
            return "网络错误：" + message
        }
    }
}

struct SessionListEnvelope: Decodable {
    var sessions: [SessionSummary]

    private enum Keys: String, CodingKey {
        case sessions
        case data
        case items
    }

    init(from decoder: Decoder) throws {
        if let container = try? decoder.container(keyedBy: Keys.self) {
            if let list = try? container.decode([SessionSummary].self, forKey: .sessions) {
                sessions = list
                return
            }
            if let list = try? container.decode([SessionSummary].self, forKey: .data) {
                sessions = list
                return
            }
            if let list = try? container.decode([SessionSummary].self, forKey: .items) {
                sessions = list
                return
            }
        }
        if let list = try? decoder.singleValueContainer().decode([SessionSummary].self) {
            sessions = list
            return
        }
        sessions = []
    }
}

struct MessageListEnvelope: Decodable {
    var messages: [ChatMessage]

    private enum Keys: String, CodingKey {
        case messages
        case data
        case items
    }

    init(from decoder: Decoder) throws {
        if let container = try? decoder.container(keyedBy: Keys.self) {
            if let list = try? container.decode([ChatMessage].self, forKey: .messages) {
                messages = list
                return
            }
            if let list = try? container.decode([ChatMessage].self, forKey: .data) {
                messages = list
                return
            }
            if let list = try? container.decode([ChatMessage].self, forKey: .items) {
                messages = list
                return
            }
        }
        if let list = try? decoder.singleValueContainer().decode([ChatMessage].self) {
            messages = list
            return
        }
        messages = []
    }
}

final class AntigravityAPIClient {
    let restBase: URL
    private let token: String?
    private let session: URLSession
    private let trustDelegate: TLSTrustDelegate

    init(baseURL: URL, apiPrefix: String, token: String?, allowSelfSigned: Bool) throws {
        var prefix = apiPrefix.trimmingCharacters(in: .whitespacesAndNewlines)
        if prefix.isEmpty { prefix = "/api" }
        if !prefix.hasPrefix("/") { prefix = "/" + prefix }
        while prefix.count > 1 && prefix.hasSuffix("/") { prefix.removeLast() }

        var base = baseURL.absoluteString
        while base.hasSuffix("/") { base.removeLast() }

        guard let composed = URL(string: base + prefix) else { throw APIError.invalidURL }
        self.restBase = composed
        self.token = token

        let delegate = TLSTrustDelegate()
        delegate.update(allowSelfSigned: allowSelfSigned)
        self.trustDelegate = delegate

        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 40
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
    }

    // MARK: - 请求构造

    private func makeURL(_ path: String, query: [URLQueryItem]) throws -> URL {
        var trimmed = path
        if trimmed.hasPrefix("/") { trimmed.removeFirst() }
        var components = URLComponents(url: restBase, resolvingAgainstBaseURL: false)
        var fullPath = restBase.path
        if !fullPath.hasSuffix("/") { fullPath += "/" }
        fullPath += trimmed
        components?.path = fullPath
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw APIError.invalidURL }
        return url
    }

    private func makeRequest(_ method: String,
                             path: String,
                             body: Data? = nil,
                             query: [URLQueryItem] = []) throws -> URLRequest {
        var request = URLRequest(url: try makeURL(path, query: query))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token = token, !token.isEmpty {
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        if let body = body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private func validate(response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw APIError.transport("无 HTTP 响应")
        }
        guard (200..<300).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw APIError.http(http.statusCode, String(body.prefix(400)))
        }
    }

    private func send<T: Decodable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        do {
            let (data, response) = try await session.data(for: request)
            try validate(response: response, data: data)
            do {
                return try JSONCoding.makeDecoder().decode(T.self, from: data)
            } catch {
                throw APIError.decoding(String(describing: error))
            }
        } catch let error as APIError {
            throw error
        } catch {
            throw APIError.transport(error.localizedDescription)
        }
    }

    private func sendVoid(_ request: URLRequest) async throws {
        do {
            let (data, response) = try await session.data(for: request)
            try validate(response: response, data: data)
        } catch let error as APIError {
            throw error
        } catch {
            throw APIError.transport(error.localizedDescription)
        }
    }

    // MARK: - 接口

    func listSessions() async throws -> [SessionSummary] {
        let request = try makeRequest("GET", path: "sessions")
        let envelope = try await send(request, as: SessionListEnvelope.self)
        return envelope.sessions
    }

    func createSession(title: String, workspace: String) async throws -> SessionSummary {
        var payload: [String: Any] = ["title": title]
        if !workspace.isEmpty { payload["workspace"] = workspace }
        let body = try JSONSerialization.data(withJSONObject: payload, options: [])
        let request = try makeRequest("POST", path: "sessions", body: body)
        return try await send(request, as: SessionSummary.self)
    }

    func messages(sessionId: String) async throws -> [ChatMessage] {
        let request = try makeRequest("GET", path: "sessions/" + sessionId + "/messages")
        let envelope = try await send(request, as: MessageListEnvelope.self)
        return envelope.messages
    }

    func sendMessage(sessionId: String, text: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["text": text], options: [])
        let request = try makeRequest("POST", path: "sessions/" + sessionId + "/messages", body: body)
        try await sendVoid(request)
    }

    func cancel(sessionId: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: [String: Any](), options: [])
        let request = try makeRequest("POST", path: "sessions/" + sessionId + "/cancel", body: body)
        try await sendVoid(request)
    }

    func submitApproval(sessionId: String, approvalId: String, approved: Bool, comment: String?) async throws {
        var payload: [String: Any] = ["approved": approved]
        if let comment = comment, !comment.isEmpty { payload["comment"] = comment }
        let body = try JSONSerialization.data(withJSONObject: payload, options: [])
        let request = try makeRequest("POST",
                                      path: "sessions/" + sessionId + "/approvals/" + approvalId,
                                      body: body)
        try await sendVoid(request)
    }

    func diff(sessionId: String) async throws -> [DiffFile] {
        let request = try makeRequest("GET", path: "sessions/" + sessionId + "/diff")
        let response = try await send(request, as: DiffResponse.self)
        return response.files
    }
}
