import WebKit

/// The contract with web/js/native.js.
enum NativeBridge {
    static let handlerName = "rlweb"

    /// Defines `window.rlwebNative` before the page's own scripts run, but
    /// only on the server's origin, so no other site sees the saved values.
    static func bootstrapScript(origin: String, storage: [String: String]) -> WKUserScript {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let payload: [String: Any] = ["platform": "ios", "appVersion": version, "storage": storage]
        let json = (try? JSONSerialization.data(withJSONObject: payload)).flatMap { String(data: $0, encoding: .utf8) }
        let originJSON = (try? JSONSerialization.data(withJSONObject: origin, options: .fragmentsAllowed))
            .flatMap { String(data: $0, encoding: .utf8) }
        let source = """
            if (location.origin === \(originJSON ?? "null")) {
              Object.defineProperty(window, 'rlwebNative', { value: Object.freeze(\(json ?? "{}")) });
            }
            """
        return WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true)
    }

    /// The page may only keep its own small `rlweb.*` values in the Keychain.
    static func isAllowed(key: String, value: String) -> Bool {
        key.hasPrefix("rlweb.") && key.utf8.count <= 256 && value.utf8.count <= 64 * 1024
    }
}

/// WKUserContentController keeps its handlers alive; this breaks the cycle.
@MainActor
final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    private weak var target: WKScriptMessageHandler?

    init(_ target: WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}
