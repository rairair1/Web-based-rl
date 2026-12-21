import UIKit
import WebKit

/// Shows one RuneLite Web server full screen.
///
/// The web page does all the touch handling, exactly as in Safari. This
/// controller only gives it what a browser can't: no system edge gestures or
/// home indicator in the way, the Taptic Engine, the Keychain for the Jagex
/// session, a screen that stays awake, and native dialogs and downloads.
final class GameViewController: UIViewController {
    private let server: Server
    private let onClose: () -> Void
    private var webView: WKWebView!
    private var storage: [String: String]
    private var downloads: [ObjectIdentifier: URL] = [:]
    private let impact = UIImpactFeedbackGenerator(style: .medium)

    init(server: Server, onClose: @escaping () -> Void) {
        self.server = server
        self.onClose = onClose
        self.storage = KeychainStore.all(origin: server.origin)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // Swipes from the screen edges go to the game first; iOS needs a second swipe.
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var prefersStatusBarHidden: Bool { true }

    override func loadView() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()  // keeps the server's login cookie
        config.allowsInlineMediaPlayback = true
        config.dataDetectorTypes = []
        config.userContentController.add(WeakMessageHandler(self), name: NativeBridge.handlerName)

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsLinkPreview = false
        webView.allowsBackForwardNavigationGestures = false
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        // The page lays itself out around the notch with env(safe-area-inset-*).
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        #if DEBUG
        if #available(iOS 16.4, *) { webView.isInspectable = true }  // Safari → Develop menu
        #endif
        self.webView = webView
        view = webView
        refreshBootstrapScript()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        webView.load(URLRequest(url: server.url))
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        UIApplication.shared.isIdleTimerDisabled = true
        impact.prepare()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func close() {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: NativeBridge.handlerName)
        webView.stopLoading()
        onClose()
    }

    /// Re-injects the Keychain snapshot so the next page load sees current values.
    private func refreshBootstrapScript() {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        controller.addUserScript(NativeBridge.bootstrapScript(origin: server.origin, storage: storage))
    }

    private func isServerURL(_ url: URL) -> Bool {
        Server.origin(of: url) == server.origin
    }

    // MARK: Presenting

    private var topController: UIViewController {
        var top: UIViewController = self
        while let presented = top.presentedViewController { top = presented }
        return top
    }

    private func present(alert: UIAlertController) {
        alert.popoverPresentationController?.sourceView = view
        alert.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        topController.present(alert, animated: true)
    }

    private func showLoadError(_ message: String) {
        let alert = UIAlertController(title: "Can't reach \(server.name)", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Servers", style: .cancel) { [weak self] _ in self?.close() })
        alert.addAction(UIAlertAction(title: "Retry", style: .default) { [weak self] _ in
            guard let self else { return }
            self.webView.load(URLRequest(url: self.server.url))
        })
        present(alert: alert)
    }

    private func share(_ fileURL: URL) {
        let sheet = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        topController.present(sheet, animated: true)
    }
}

// MARK: - Messages from the page (web/js/native.js)

extension GameViewController: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        // Only this server's own page may talk to the app.
        guard message.frameInfo.isMainFrame,
              Server.origin(of: message.frameInfo.securityOrigin) == server.origin,
              let body = message.body as? [String: Any],
              let type = body["type"] as? String
        else { return }

        switch type {
        case "haptic":
            switch body["style"] as? String {
            case "light": UIImpactFeedbackGenerator(style: .light).impactOccurred()
            case "heavy": UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            case "selection": UISelectionFeedbackGenerator().selectionChanged()
            default: impact.impactOccurred()
            }
            impact.prepare()
        case "storage.set":
            guard let key = body["key"] as? String, let value = body["value"] as? String,
                  NativeBridge.isAllowed(key: key, value: value)
            else { return }
            KeychainStore.set(value, key: key, origin: server.origin)
            storage[key] = value
            refreshBootstrapScript()
        case "storage.remove":
            guard let key = body["key"] as? String, NativeBridge.isAllowed(key: key, value: "") else { return }
            KeychainStore.remove(key: key, origin: server.origin)
            storage[key] = nil
            refreshBootstrapScript()
        case "close":
            close()
        default:
            break
        }
    }
}

// MARK: - Navigation

extension GameViewController: WKNavigationDelegate {
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        if navigationAction.shouldPerformDownload {
            decisionHandler(.download)
            return
        }
        guard let url = navigationAction.request.url, let scheme = url.scheme?.lowercased() else {
            decisionHandler(.cancel)
            return
        }
        if ["about", "blob", "data"].contains(scheme) || isServerURL(url) {
            decisionHandler(.allow)
            return
        }
        // Anything off the server (help links and so on) opens in Safari.
        decisionHandler(.cancel)
        if scheme == "http" || scheme == "https" {
            if navigationAction.navigationType == .linkActivated {
                UIApplication.shared.open(url)
            } else if navigationAction.targetFrame?.isMainFrame == true {
                showLoadError(
                    "The server sent the app to \(Server.origin(of: url)). If that is the right address, "
                        + "edit this server and use it instead."
                )
            }
        }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        decisionHandler(navigationResponse.canShowMIMEType ? .allow : .download)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let error = error as NSError
        // Cancelled loads and loads turned into downloads aren't failures.
        if error.domain == NSURLErrorDomain, error.code == NSURLErrorCancelled { return }
        if error.domain == "WebKitErrorDomain", error.code == 102 { return }
        showLoadError(error.localizedDescription)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // iOS reclaimed the page's memory in the background. RuneLite itself
        // kept running on the server, so just load the page again.
        webView.reload()
    }
}

// MARK: - Downloads ("Export profiles")

extension GameViewController: WKDownloadDelegate {
    func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String,
        completionHandler: @escaping (URL?) -> Void
    ) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            completionHandler(nil)
            return
        }
        let name = (suggestedFilename as NSString).lastPathComponent
        let destination = folder.appendingPathComponent(name.isEmpty ? "download" : name)
        downloads[ObjectIdentifier(download)] = destination
        completionHandler(destination)
    }

    func downloadDidFinish(_ download: WKDownload) {
        if let file = downloads.removeValue(forKey: ObjectIdentifier(download)) { share(file) }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        downloads.removeValue(forKey: ObjectIdentifier(download))
        let alert = UIAlertController(title: "Download failed", message: error.localizedDescription, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert: alert)
    }
}

// MARK: - alert(), confirm(), prompt() and new windows

extension GameViewController: WKUIDelegate {
    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        present(alert: alert)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (Bool) -> Void
    ) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        present(alert: alert)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (String?) -> Void
    ) {
        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addTextField { $0.text = defaultText }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak alert] _ in
            completionHandler(alert?.textFields?.first?.text ?? "")
        })
        present(alert: alert)
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        // target="_blank" links: open in Safari rather than a second web view.
        if let url = navigationAction.request.url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
            UIApplication.shared.open(url)
        }
        return nil
    }
}
