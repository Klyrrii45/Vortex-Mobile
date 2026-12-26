import UIKit
import WebKit

final class WebScreen: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    static let home = URL(string: "https://vortexchat.95-170-96-49.sslip.io/")!
    let view: WKWebView
    var onState: ((PageState) -> Void)?
    weak var presenter: UIViewController?

    override init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        if let file = Bundle.main.url(forResource:"Controls",withExtension:"js"),
           let code = try? String(contentsOf:file,encoding:.utf8) {
            let flag: String
            if #available(iOS 26.0, *) { flag = "true" } else { flag = "false" }
            config.userContentController.addUserScript(WKUserScript(source:"window.orbitGlass=" + flag + ";\n" + code, injectionTime:.atDocumentEnd, forMainFrameOnly:true))
        }
        config.mediaTypesRequiringUserActionForPlayback = []
        view = WKWebView(frame: .zero, configuration: config)
        super.init()
        config.userContentController.add(WeakHandler(self), name: "vortex")
        view.navigationDelegate = self
        view.uiDelegate = self
        view.isOpaque = false
        view.backgroundColor = .black
        view.scrollView.backgroundColor = .black
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.scrollView.bounces = false
        view.allowsLinkPreview = false
        load()
    }

    func load() {
        view.load(URLRequest(url: Self.home))
    }

    /// Команда странице. Значения передаются аргументами, а не вставляются в текст кода.
    func send(_ action: String, _ value: String = "") {
        view.callAsyncJavaScript("window.vcNative?.(action, value)",
                                 arguments: ["action": action, "value": value],
                                 in: nil, in: .page, completionHandler: nil)
    }

    private func isHome(_ origin: WKSecurityOrigin) -> Bool {
        origin.protocol == "https" && origin.host == Self.home.host
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, isHome(message.frameInfo.securityOrigin),
              let text = message.body as? String, let data = text.data(using: .utf8),
              let state = try? JSONDecoder().decode(PageState.self, from: data) else { return }
        onState?(state)
    }

    // MARK: Переходы

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { return decisionHandler(.cancel) }
        if action.targetFrame?.isMainFrame == false || ["about", "blob", "data"].contains(url.scheme ?? "") {
            return decisionHandler(.allow)
        }
        if url.scheme == "https", url.host == Self.home.host, action.targetFrame != nil { return decisionHandler(.allow) }
        openOutside(url)
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url { openOutside(url) }
        return nil
    }

    private func openOutside(_ url: URL) {
        guard ["https", "http", "mailto", "tel"].contains(url.scheme ?? "") else { return }
        UIApplication.shared.open(url)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code == NSURLErrorCancelled { return }
        let alert = UIAlertController(title: "Нет связи", message: "Не удалось открыть Orbit. Проверьте интернет.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Повторить", style: .default) { [weak self] _ in self?.load() })
        present(alert) {}
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { load() }

    // MARK: Окна и разрешения

    private func present(_ alert: UIAlertController, orElse fallback: () -> Void) {
        guard let presenter, presenter.presentedViewController == nil, presenter.view.window != nil else { return fallback() }
        presenter.present(alert, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        present(alert) { completionHandler() }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "Да", style: .default) { _ in completionHandler(true) })
        present(alert) { completionHandler(false) }
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addTextField { $0.text = defaultText }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak alert] _ in completionHandler(alert?.textFields?.first?.text) })
        present(alert) { completionHandler(nil) }
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        // Системный запрос iOS на микрофон и камеру всё равно появится
        decisionHandler(isHome(origin) && frame.isMainFrame ? .grant : .deny)
    }
}

/// Не даёт WebKit удерживать экран в памяти.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}

