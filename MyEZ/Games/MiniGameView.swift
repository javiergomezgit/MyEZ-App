import SwiftUI
import WebKit

// Full-screen host for the HTML game (minigame.html, bundled with the app).
// Opened from the floating game button on the Deals page; presented with
// .fullScreenCover so it covers the custom tab bar.
struct MiniGameView: View {
    @StateObject private var viewModel = MiniGameViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GameWebView(award: viewModel.award) { message in
            if message["type"] as? String == "close" {
                dismiss()
            } else {
                viewModel.handle(message: message)
            }
        }
        .ignoresSafeArea()
        .statusBarHidden()
        // A failed save used to be silent: the card fell back to the pre-game ledger and read
        // as a real (wrong) result. Say so instead.
        .alert("Score Not Saved",
               isPresented: Binding(get: { viewModel.errorMessage != nil },
                                    set: { if !$0 { viewModel.errorMessage = nil } })) {
            Button("OK", role: .cancel) { viewModel.errorMessage = nil }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }
}

// MARK: - Web view

private struct GameWebView: UIViewRepresentable {
    static let handlerName = "myezGame"

    let award: MiniGameViewModel.GameAward?
    let onMessage: ([String: Any]) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onMessage: onMessage)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        // The handler is held weakly via the proxy so the web view doesn't retain the coordinator
        config.userContentController.add(WeakMessageHandler(context.coordinator), name: Self.handlerName)

        let webView = SafeAreaWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never

        if let url = Bundle.main.url(forResource: "minigame", withExtension: "html") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            print("❌ minigame.html missing from the app bundle")
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        guard let award = award, award.id != context.coordinator.sentAwardID else { return }
        context.coordinator.sentAwardID = award.id
        webView.evaluateJavaScript(
            "window.myezSetAward && window.myezSetAward({ ezPoints: \(award.ezPoints), dayTotal: \(award.dayTotal), carryCoins: \(award.carryCoins), signedIn: \(award.signedIn) })"
        )
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: handlerName)
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        let onMessage: ([String: Any]) -> Void
        var sentAwardID: UUID?

        init(onMessage: @escaping ([String: Any]) -> Void) {
            self.onMessage = onMessage
        }

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any] else { return }
            onMessage(body)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            (webView as? SafeAreaWebView)?.sendSafeArea()
        }
    }
}

// The scroll view uses .never insets, so CSS env(safe-area-inset-*) can come back 0 and the
// game's top bar ends up under the camera. Hand the page the window's real insets instead.
private final class SafeAreaWebView: WKWebView {
    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        sendSafeArea()
    }

    func sendSafeArea() {
        let insets = window?.safeAreaInsets ?? safeAreaInsets
        evaluateJavaScript("window.myezSetSafeArea && window.myezSetSafeArea(\(insets.top), \(insets.bottom))")
    }
}

private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?

    init(_ target: WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

#Preview {
    MiniGameView()
}
