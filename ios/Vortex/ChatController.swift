import UIKit
import WebKit

/// What the page reports about its bottom menu.
struct TabState {
    var tab: String
    var count: Int
    var shown: Bool
    var dark: Bool
}

final class ChatController: UIViewController, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    private let home = URL(string: "https://95.170.96.49/")!
    /// On iOS 26 the system tab bar replaces the page's own menu and the page runs edge to edge under it.
    let nativeTabs: Bool
    var onTabs: ((TabState) -> Void)?
    private var glass: AnyObject?

    init(nativeTabs: Bool = false) {
        self.nativeTabs = nativeTabs
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Not used") }

    /// Opens a tab of the page, as if its own menu was tapped.
    func choose(_ tab: String) {
        guard ["contacts", "profile", "chats", "settings", "search"].contains(tab) else { return }
        web.evaluateJavaScript("window.vortexTab && window.vortexTab('\(tab)')", completionHandler: nil)
    }

    private lazy var web: WKWebView = {
        let config = WKWebViewConfiguration()
        if nativeTabs {
            config.userContentController.addUserScript(WKUserScript(
                source: "window.vortexNativeTabs = true", injectionTime: .atDocumentStart, forMainFrameOnly: true))
            config.userContentController.add(TabRelay(owner: self), contentWorld: .page, name: "vortexTabs")
        }
        if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
            config.applicationNameForUserAgent = "VortexIOS/" + version
        }
        config.userContentController.addScriptMessageHandler(IconPicker(), contentWorld: .page, name: "vortexIcons")
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        return WKWebView(frame: .zero, configuration: config)
    }()
    private let progress = UIActivityIndicatorView(style: .large)
    private let offline = UIStackView()
    private var files = [ObjectIdentifier: URL]()

    private func trusted(_ url: URL?) -> Bool {
        guard let url else { return false }
        return url.scheme == "https" && url.host == home.host && url.user == nil &&
            url.password == nil && (url.port ?? 443) == 443
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.backgroundColor = .black
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.navigationDelegate = self
        web.uiDelegate = self
        progress.color = .white
        progress.hidesWhenStopped = true

        let title = UILabel()
        title.text = "Vortex\nНе удалось подключиться"
        title.numberOfLines = 0
        title.textAlignment = .center
        title.font = .preferredFont(forTextStyle: .headline)
        title.textColor = .white
        var style = UIButton.Configuration.filled()
        style.title = "Повторить"
        style.baseBackgroundColor = .white
        style.baseForegroundColor = .black
        style.cornerStyle = .capsule
        let retry = UIButton(configuration: style)
        retry.addTarget(self, action: #selector(loadChat), for: .touchUpInside)
        offline.axis = .vertical
        offline.spacing = 20
        offline.addArrangedSubview(title)
        offline.addArrangedSubview(retry)
        for item: UIView in [web, progress, offline] {
            item.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(item)
        }
        let area = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            // With the system menu the page fills the whole screen and keeps clear of the notch
            // and the home bar itself (env(safe-area-inset-*)), as Telegram does.
            web.topAnchor.constraint(equalTo: nativeTabs ? view.topAnchor : area.topAnchor),
            web.bottomAnchor.constraint(equalTo: nativeTabs ? view.bottomAnchor : area.bottomAnchor),
            web.leadingAnchor.constraint(equalTo: area.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: area.trailingAnchor),
            progress.centerXAnchor.constraint(equalTo: area.centerXAnchor),
            progress.centerYAnchor.constraint(equalTo: area.centerYAnchor),
            offline.centerXAnchor.constraint(equalTo: area.centerXAnchor),
            offline.centerYAnchor.constraint(equalTo: area.centerYAnchor)
        ])
        if nativeTabs, #available(iOS 26.0, *) {
            let tabs = GlassTabs(in: self)
            glass = tabs
            onTabs = { tabs.apply($0) }
        }
        loadChat()
    }

    @objc private func loadChat() {
        onTabs?(TabState(tab: "chats", count: 0, shown: false, dark: true))
        offline.isHidden = true
        web.isHidden = false
        progress.startAnimating()
        web.load(URLRequest(url: home))
    }

    private func failed(_ error: Error? = nil) {
        if let error, (error as NSError).code == NSURLErrorCancelled { return }
        progress.stopAnimating()
        onTabs?(TabState(tab: "chats", count: 0, shown: false, dark: true))
        web.isHidden = true
        offline.isHidden = false
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        progress.stopAnimating()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        failed(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        failed(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { failed() }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url, action.targetFrame?.isMainFrame != false else {
            decisionHandler(.cancel)
            return
        }
        if url.absoluteString.hasPrefix("blob:" + home.absoluteString),
           trusted(webView.url), action.shouldPerformDownload {
            decisionHandler(.download)
        } else if trusted(url) {
            if action.targetFrame == nil {
                decisionHandler(.cancel)
                webView.load(action.request)
            } else {
                decisionHandler(.allow)
            }
        } else {
            decisionHandler(.cancel)
            if action.navigationType == .linkActivated && url.scheme == "https" {
                UIApplication.shared.open(url)
            }
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        guard let http = response.response as? HTTPURLResponse,
              trusted(http.url), http.statusCode < 400 else {
            decisionHandler(.cancel)
            if response.isForMainFrame { failed() }
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        let local = frame.isMainFrame && trusted(webView.url) && origin.protocol == "https"
            && origin.host == home.host && (origin.port == 0 || origin.port == 443)
        decisionHandler(local ? .prompt : .deny)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction,
                 didBecome download: WKDownload) {
        download.delegate = self
    }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let name = (suggestedFilename as NSString).lastPathComponent
        guard trusted(web.url), !["", "/", ".", ".."].contains(name) else {
            completionHandler(nil)
            return
        }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
            let file = dir.appendingPathComponent(name)
            files[ObjectIdentifier(download)] = file
            completionHandler(file)
        } catch { completionHandler(nil) }
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let file = files.removeValue(forKey: ObjectIdentifier(download)) else { return }
        let share = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        share.popoverPresentationController?.sourceView = view
        share.completionWithItemsHandler = { _, _, _, _ in
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        }
        present(share, animated: true)
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        if let file = files.removeValue(forKey: ObjectIdentifier(download)) {
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        }
    }
}

// Only a top-level page on the configured Vortex server may pick a bundled icon.
private final class IconPicker: NSObject, WKScriptMessageHandlerWithReply {
    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        let origin = message.frameInfo.securityOrigin
        guard message.frameInfo.isMainFrame, origin.protocol == "https",
              origin.host == "95.170.96.49", origin.port == 0 || origin.port == 443,
              let name = message.body as? String,
              ["classic","night","lake","mint","aurora","gold","prism"].contains(name),
              UIApplication.shared.supportsAlternateIcons else {
            replyHandler(nil, "Icon unavailable")
            return
        }
        let target: String? = name == "classic" ? nil : "VX" + name
        if UIApplication.shared.alternateIconName == target {
            replyHandler(name, nil)
            return
        }
        UIApplication.shared.setAlternateIconName(target) { error in
            DispatchQueue.main.async {
                if error != nil { replyHandler(nil, "Icon unavailable") }
                else { replyHandler(name, nil) }
            }
        }
    }
}

// Only the top-level Vortex page may move the system tab bar.
private final class TabRelay: NSObject, WKScriptMessageHandler {
    weak var owner: ChatController?
    init(owner: ChatController) { self.owner = owner }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        let origin = message.frameInfo.securityOrigin
        guard message.frameInfo.isMainFrame, origin.protocol == "https",
              origin.host == "95.170.96.49", origin.port == 0 || origin.port == 443,
              let body = message.body as? [String: Any],
              let tab = body["tab"] as? String else { return }
        let state = TabState(tab: tab, count: (body["count"] as? NSNumber)?.intValue ?? 0,
                             shown: body["shown"] as? Bool ?? true, dark: body["dark"] as? Bool ?? true)
        owner?.onTabs?(state)
    }
}
