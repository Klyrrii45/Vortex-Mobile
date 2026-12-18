import UIKit
import WebKit

final class ChatController: UIViewController, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    private let home = URL(string: "https://95.170.96.49/")!
    private let web: WKWebView = {
        let config = WKWebViewConfiguration()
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
            web.topAnchor.constraint(equalTo: area.topAnchor),
            web.bottomAnchor.constraint(equalTo: area.bottomAnchor),
            web.leadingAnchor.constraint(equalTo: area.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: area.trailingAnchor),
            progress.centerXAnchor.constraint(equalTo: area.centerXAnchor),
            progress.centerYAnchor.constraint(equalTo: area.centerYAnchor),
            offline.centerXAnchor.constraint(equalTo: area.centerXAnchor),
            offline.centerYAnchor.constraint(equalTo: area.centerYAnchor)
        ])
        loadChat()
    }

    @objc private func loadChat() {
        offline.isHidden = true
        web.isHidden = false
        progress.startAnimating()
        web.load(URLRequest(url: home))
    }

    private func failed(_ error: Error? = nil) {
        if let error, (error as NSError).code == NSURLErrorCancelled { return }
        progress.stopAnimating()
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
