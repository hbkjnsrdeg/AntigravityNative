import Foundation

final class SessionStreamClient: NSObject {
    private var task: URLSessionWebSocketTask?
    private var session: URLSession?
    private var trustDelegate: TLSTrustDelegate?
    private var onEvent: ((StreamEvent) -> Void)?
    private var onClosed: ((String?) -> Void)?
    private var isManualClose = false

    var isConnected: Bool {
        return task != nil && !isManualClose
    }

    func connect(url: URL,
                 token: String?,
                 allowSelfSigned: Bool,
                 onEvent: @escaping (StreamEvent) -> Void,
                 onClosed: @escaping (String?) -> Void) {
        disconnect()
        isManualClose = false
        self.onEvent = onEvent
        self.onClosed = onClosed

        let delegate = TLSTrustDelegate()
        delegate.update(allowSelfSigned: allowSelfSigned)
        trustDelegate = delegate

        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 30
        let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        self.session = session

        var request = URLRequest(url: url)
        if let token = token, !token.isEmpty {
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }

        let task = session.webSocketTask(with: request)
        self.task = task
        task.resume()
        listen()
    }

    func disconnect() {
        isManualClose = true
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        session?.invalidateAndCancel()
        session = nil
        trustDelegate = nil
    }

    private func listen() {
        guard let task = task else { return }
        task.receive { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success(let message):
                switch message {
                case .string(let text):
                    if let data = text.data(using: .utf8), let event = StreamEvent.decode(from: data) {
                        self.onEvent?(event)
                    }
                case .data(let data):
                    if let event = StreamEvent.decode(from: data) {
                        self.onEvent?(event)
                    }
                @unknown default:
                    break
                }
                self.listen()
            case .failure(let error):
                if self.isManualClose { return }
                self.onClosed?(error.localizedDescription)
            }
        }
    }
}
