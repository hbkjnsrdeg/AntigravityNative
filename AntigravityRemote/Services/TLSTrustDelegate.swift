import Foundation

final class TLSTrustDelegate: NSObject, URLSessionDelegate {
    private let lock = NSLock()
    private var allowSelfSigned = false

    func update(allowSelfSigned value: Bool) {
        lock.lock()
        allowSelfSigned = value
        lock.unlock()
    }

    private var isAllowed: Bool {
        lock.lock()
        defer { lock.unlock() }
        return allowSelfSigned
    }

    func urlSession(_ session: URLSession,
                    didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           isAllowed,
           let trust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
            return
        }
        completionHandler(.performDefaultHandling, nil)
    }
}
