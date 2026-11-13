//
//  AuthenticatedBrowserViewController.swift
//  MyEZ
//
//  Created by Javier Gomez on 3/4/26.
//

import UIKit
import WebKit

final class AuthenticatedBrowserViewController: UIViewController, WKUIDelegate {

    private(set) var webView: WKWebView!

    private let progressView = UIProgressView(progressViewStyle: .default)
    private var estimatedProgressObserver: NSKeyValueObservation?

    /// Fires whenever the web view's history changes, so a toolbar can dim buttons that would
    /// do nothing. Called on the main queue with the current state.
    var onNavigationStateChange: ((_ canGoBack: Bool, _ canGoForward: Bool) -> Void)?
    private var canGoBackObserver: NSKeyValueObservation?
    private var canGoForwardObserver: NSKeyValueObservation?

    private var startURL: URL?
    private var pageTitleText: String?
    private var earlyJS: String?
    private var customCSS: String?
    private var customJS: String?
    private var postLoadJS: String?
    private var showNavButtons: Bool = true
    var blockCheckoutNavigation: Bool = false

    /// Height of app chrome drawn *over* the bottom of the web view — the custom tab bar. The
    /// web view fills the whole screen edge to edge, so without this the last chunk of every
    /// page sits under the bar and cannot be scrolled into view. Stays 0 when the browser is
    /// presented as a sheet with nothing on top of it.
    var bottomChromeHeight: CGFloat = 0 {
        didSet { viewIfLoaded?.setNeedsLayout() }
    }

    /// Height of app chrome drawn over the *top* of the web view, below the status bar — the
    /// browser's own back-button strip. Same reasoning as `bottomChromeHeight`.
    var topChromeHeight: CGFloat = 0 {
        didSet { viewIfLoaded?.setNeedsLayout() }
    }

    func configure(
        url: URL?,
        title: String? = nil,
        earlyJS: String? = nil,
        customCSS: String? = nil,
        customJS: String? = nil,
        postLoadJS: String? = nil,
        showNavButtons: Bool = true,
        blockCheckoutNavigation: Bool = false
    ) {
        startURL = url
        pageTitleText = title
        self.earlyJS = earlyJS
        self.customCSS = customCSS
        self.customJS = customJS
        self.postLoadJS = postLoadJS
        self.showNavButtons = showNavButtons
        self.blockCheckoutNavigation = blockCheckoutNavigation
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        navigationController?.navigationBar.tintColor = .black

        if let pageTitleText {
            title = pageTitleText
        }

        if showNavButtons {
            loadCustomBars()
        }

        loadWeb()
    }

    func navigate(to url: URL) {
        webView?.load(URLRequest(url: url))
    }

    deinit {
        estimatedProgressObserver?.invalidate()
    }

    // MARK: - Web setup
    private func loadWeb() {
        let webConfiguration = WKWebViewConfiguration()

        // Runs before any page scripts — used to intercept/block widget injection
        if let earlyJS {
            let userScript = WKUserScript(source: earlyJS, injectionTime: .atDocumentStart, forMainFrameOnly: false)
            webConfiguration.userContentController.addUserScript(userScript)
        }

        if let customCSS {
            let cleanCSS = customCSS.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "'", with: "\\'")
            let jsString = "var style = document.createElement('style'); style.innerHTML = '\(cleanCSS)'; document.head.appendChild(style);"
            let userScript = WKUserScript(source: jsString, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
            webConfiguration.userContentController.addUserScript(userScript)
        }

        if let customJS {
            let userScript = WKUserScript(source: customJS, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
            webConfiguration.userContentController.addUserScript(userScript)
        }

        webView = WKWebView(frame: .zero, configuration: webConfiguration)
        webView.uiDelegate = self
        webView.navigationDelegate = self

        view = webView

        // The insets below are applied by hand in viewDidLayoutSubviews; letting UIKit also
        // adjust them would double up at the top.
        webView.scrollView.contentInsetAdjustmentBehavior = .never

        observeNavigationState()

        setupProgressView()
        setupEstimatedProgressObserver()

        if let url = startURL {
            webView.load(URLRequest(url: url))
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        applyContentInsets()
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        applyContentInsets()
    }

    /// Reserves the status bar / Dynamic Island at the top and the tab bar at the bottom, so the
    /// page can always be scrolled clear of both.
    ///
    /// The insets are read from the *window*, not from `view`: this view ignores the safe area so
    /// it can draw edge to edge, which leaves its own `safeAreaInsets` at zero.
    private func applyContentInsets() {
        guard let webView else { return }
        let safe = view.window?.safeAreaInsets ?? view.safeAreaInsets
        let insets = UIEdgeInsets(top: safe.top + topChromeHeight,
                                  left: 0,
                                  bottom: bottomChromeHeight + safe.bottom,
                                  right: 0)
        guard webView.scrollView.contentInset != insets else { return }
        webView.scrollView.contentInset = insets
        webView.scrollView.verticalScrollIndicatorInsets = insets
    }

    private func loadCustomBars() {
        let config = UIImage.SymbolConfiguration(scale: .large)

        let backImage = UIImage(systemName: "arrowshape.left.circle", withConfiguration: config)?.withRenderingMode(.alwaysOriginal)
        let refreshImage = UIImage(systemName: "arrow.clockwise.circle", withConfiguration: config)?.withRenderingMode(.alwaysOriginal)

        let leftButton = UIBarButtonItem(
            image: backImage,
            style: .plain,
            target: self,
            action: #selector(self.goBackward)
        )

        let rightButton = UIBarButtonItem(
            image: refreshImage,
            style: .plain,
            target: self,
            action: #selector(self.refreshBrowser)
        )

        navigationItem.leftBarButtonItem = leftButton
        navigationItem.rightBarButtonItem = rightButton
    }

    @objc private func goBackward() {
        if webView.canGoBack { webView.goBack() }
    }

    @objc private func refreshBrowser() {
        webView.reload()
    }

    private func observeNavigationState() {
        let report: (WKWebView, Any) -> Void = { [weak self] webView, _ in
            self?.onNavigationStateChange?(webView.canGoBack, webView.canGoForward)
        }
        canGoBackObserver = webView.observe(\.canGoBack, options: [.initial, .new]) { report($0, $1) }
        canGoForwardObserver = webView.observe(\.canGoForward, options: [.initial, .new]) { report($0, $1) }
    }

    func goBack() {
        if webView.canGoBack { webView.goBack() }
    }

    func goForward() {
        if webView.canGoForward { webView.goForward() }
    }

    func refresh() {
        webView.reload()
    }

    private func setupProgressView() {
        guard let navigationBar = navigationController?.navigationBar else { return }

        progressView.transform = progressView.transform.scaledBy(x: 1, y: 5)
        progressView.translatesAutoresizingMaskIntoConstraints = false
        navigationBar.addSubview(progressView)

        progressView.isHidden = true

        NSLayoutConstraint.activate([
            progressView.leadingAnchor.constraint(equalTo: navigationBar.leadingAnchor),
            progressView.trailingAnchor.constraint(equalTo: navigationBar.trailingAnchor),
            progressView.bottomAnchor.constraint(equalTo: navigationBar.bottomAnchor),
            progressView.heightAnchor.constraint(equalToConstant: 2.0)
        ])
    }

    private func setupEstimatedProgressObserver() {
        estimatedProgressObserver = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] webView, _ in
            self?.progressView.progress = Float(webView.estimatedProgress)
        }
    }
}

// MARK: - WKNavigationDelegate
extension AuthenticatedBrowserViewController: WKNavigationDelegate {

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if blockCheckoutNavigation,
           let url = action.request.url,
           url.absoluteString.contains("/checkout") {
            decisionHandler(.cancel)
            webView.evaluateJavaScript("window.myezShowModal && window.myezShowModal();", completionHandler: nil)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation _: WKNavigation!) {
        UIView.transition(with: progressView, duration: 0.33, options: [.transitionCrossDissolve], animations: {
            self.progressView.isHidden = false
        }, completion: nil)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        UIView.transition(with: progressView, duration: 0.33, options: [.transitionCrossDissolve], animations: {
            self.progressView.isHidden = true
        }, completion: nil)

        if let postLoadJS {
            webView.evaluateJavaScript(postLoadJS, completionHandler: nil)
        }
    }
}
