import Foundation

struct ProbeResult {
    var reachable: Bool
    var statusCode: Int?
    var rttMs: Int?
    var message: String
}

final class ProbeService {
    static let shared = ProbeService()

    private let session: URLSession
    private let trustDelegate: TLSTrustDelegate

    private init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 2.0
        configuration.timeoutIntervalForResource = 3.0
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.urlCache = nil

        let delegate = TLSTrustDelegate()
        self.trustDelegate = delegate
        self.session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
    }

    func probe(url: URL,
               allowSelfSigned: Bool,
               timeout: TimeInterval = 2.0,
               completion: @escaping (ProbeResult) -> Void) {
        trustDelegate.update(allowSelfSigned: allowSelfSigned)

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = timeout
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.setValue("AntigravityRemote/2.0 (iOS)", forHTTPHeaderField: "User-Agent")

        let started = CFAbsoluteTimeGetCurrent()

        let task = session.dataTask(with: request) { _, response, error in
            let elapsed = CFAbsoluteTimeGetCurrent() - started
            let rtt = Int((elapsed * 1000.0).rounded())

            if let http = response as? HTTPURLResponse {
                let code = http.statusCode
                let ok = code >= 100 && code < 500
                DispatchQueue.main.async {
                    completion(ProbeResult(reachable: ok,
                                           statusCode: code,
                                           rttMs: rtt,
                                           message: "HTTP " + String(code)))
                }
                return
            }

            if let error = error as NSError? {
                DispatchQueue.main.async {
                    completion(ProbeResult(reachable: false,
                                           statusCode: nil,
                                           rttMs: nil,
                                           message: error.localizedDescription))
                }
                return
            }

            DispatchQueue.main.async {
                completion(ProbeResult(reachable: false, statusCode: nil, rttMs: nil, message: "无响应"))
            }
        }
        task.resume()
    }
}
