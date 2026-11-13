import SwiftUI
import FirebaseDatabase

struct BrowseView: View {
    @StateObject private var browserController = BrowserController()
    @EnvironmentObject private var appState: AppState

    /// Set once this tab has navigated somewhere deliberately. `loadBrowseURL` reads the store
    /// home from Firebase asynchronously, so without this it lands *after* a deal link opened
    /// while the read was in flight and replaces it — the user taps a deal and is bounced to the
    /// store home a beat later.
    @State private var hasNavigated = false

    /// Height of the browser's own back-button strip, below the status bar.
    static let browserBarHeight: CGFloat = 36

    /// Pulls the toolbar up into the bottom of the status bar area. Tightens the chrome without
    /// crowding the clock, and the reserved scroll inset below is reduced to match.
    static let browserBarTopLift: CGFloat = 6

    /// The tab's starting page, remembered so Home can return to it without re-reading Firebase.
    @State private var homeURL: URL?

    private func drainPendingURL() {
        guard let url = appState.pendingBrowseURL else { return }
        hasNavigated = true
        browserController.navigate(to: url)
        appState.pendingBrowseURL = nil
    }

    /// Reads `general_urls/browse_url` — the page the tab opens on, and where Home returns to.
    private func fetchHomeURL(then act: @escaping (URL) -> Void) {
        Database.database().reference().child("general_urls").child("browse_url")
            .observeSingleEvent(of: .value) { snapshot in
                guard let urlString = snapshot.value as? String,
                      let url = URL(string: urlString) else {
                    print("❌ general_urls/browse_url missing or not a URL")
                    return
                }
                DispatchQueue.main.async { act(url) }
            }
    }

    private func loadBrowseURL() {
        fetchHomeURL { url in
            // Remembered either way, so Home works even when a deal link opened this tab.
            homeURL = url
            // Re-checked here: a deal may have opened while the read was in flight.
            guard !hasNavigated else { return }
            hasNavigated = true
            browserController.navigate(to: url)
        }
    }

    private func goHome() {
        if let homeURL {
            print("✅ Browser home -> \(homeURL.absoluteString)")
            browserController.navigate(to: homeURL)
            return
        }
        // Config has not arrived yet — fetch it and go as soon as it does.
        fetchHomeURL { url in
            homeURL = url
            print("✅ Browser home (fetched) -> \(url.absoluteString)")
            browserController.navigate(to: url)
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            AuthenticatedBrowserContainer(controller: browserController)
                .ignoresSafeArea()

            // A real toolbar rather than a chevron floating loose over the page. It carries the
            // brand red up into the status bar so the app chrome and the site header read as one
            // surface, and the web view reserves `browserBarHeight` beneath it so nothing is
            // hidden at rest.
            ZStack {
                // Centred independently of the buttons, so it stays put as they change state.
                Image("logo")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 20)
                    .foregroundColor(.white)

                HStack(spacing: 0) {
                    BrowserBarButton(systemImage: "chevron.left",
                                     enabled: browserController.canGoBack,
                                     action: { browserController.goBack() })

                    BrowserBarButton(systemImage: "chevron.right",
                                     enabled: browserController.canGoForward,
                                     action: { browserController.goForward() })

                    Spacer()

                    BrowserBarButton(systemImage: "house", enabled: true, action: goHome)
                }
                .padding(.horizontal, 2)
            }
            .frame(height: Self.browserBarHeight)
            .padding(.top, -Self.browserBarTopLift)
            .background(AppColors.accentRed.ignoresSafeArea(edges: .top))
        }
        .background(AppColors.dark.ignoresSafeArea())
        .navigationBarHidden(true)
        .onAppear {
            drainPendingURL()
            loadBrowseURL()
        }
        .onChange(of: appState.pendingBrowseURL) { _, url in
            guard url != nil else { return }
            drainPendingURL()
        }
    }
}

/// One control in the browser toolbar. Disabled buttons stay in place and dim rather than
/// disappearing, so the row does not reflow as history changes.
private struct BrowserBarButton: View {
    let systemImage: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white.opacity(enabled ? 1 : 0.4))
                // 44pt wide keeps Apple's minimum target width on a bar that is only 36pt tall.
                .frame(width: 44, height: BrowseView.browserBarHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

final class BrowserController: ObservableObject {
    weak var viewController: AuthenticatedBrowserViewController?
    private(set) var queuedURL: URL?

    /// Mirrors the web view's history so the toolbar can dim buttons that would do nothing.
    @Published var canGoBack = false
    @Published var canGoForward = false

    func goBack() { viewController?.goBack() }
    func goForward() { viewController?.goForward() }

    func navigate(to url: URL) {
        if let vc = viewController {
            vc.navigate(to: url)
            queuedURL = nil
        } else {
            queuedURL = url
        }
    }

    func drainQueue() {
        guard let url = queuedURL, let vc = viewController else { return }
        vc.navigate(to: url)
        queuedURL = nil
    }
}

struct AuthenticatedBrowserContainer: UIViewControllerRepresentable {
    @ObservedObject var controller: BrowserController

    private static let shopifyCSS = """
        body { padding-left: 0 !important; padding-right: 0 !important; margin: 0 !important; }
        footer, .site-footer, #shopify-section-footer, .footer { display: none !important; }
        .header__logo { display: none !important; }
        .mobile-menu__section--loose { display: none !important; }
        .mobile-menu__custom-badge { display: none !important; }
        .header__action-item--account { display: none !important; }
        .rfq-btn, .rfq-collection-btn, .rfq-btn-cart,
        [class*="rfq-btn"], [class*="grfq"], [id*="rfq-btn"], [id*="grfq"],
        .g-rfq-button, .globo-rfq-btn { display: none !important; }
        /* Compact the site header so it and the app toolbar together leave room for content.
           Measured against the live DOM: the nav row is pinned by a 64px min-height on .header,
           and the search bar is absolutely positioned below it, so both have to move. Takes the
           header from 123px to 88px. */
        .header { min-height: 44px !important; height: 44px !important;
                  padding-top: 4px !important; padding-bottom: 4px !important; }
        .header__search-bar-wrapper { top: 44px !important; height: 44px !important; }
        .search-bar { padding-bottom: 8px !important; }
        .search-bar__input, .search-bar__input-wrapper, .search-bar__top,
        .search-bar__top-wrapper, .search-bar__submit {
            height: 36px !important; min-height: 36px !important;
        }
        /* Matches the visible header exactly: the section otherwise reserves its original
           height and leaves a white strip between the search bar and the page. */
        #shopify-section-header { height: 88px !important; }
        """

    // Runs at document start — blocks chat/accessibility widget scripts before they execute.
    private static let widgetBlockerJS = """
        (function() {
            var blocked = [
                'tawk.to', 'tawk.min.js',
                'userway.org', 'cdn.userway',
                'accessibe.com', 'acsbapp.com',
                'equalweb.com',
                'tidio.com', 'tidio.co',
                'gorgias.io', 'gorgias.com',
                'zendesk.com', 'zopim.com',
                'intercom.io', 'intercom.com',
                'freshchat.com', 'freshworks.com',
                'livechatinc.com', 'livechat.com',
                'crisp.chat', 'smartsupp.com',
                'olark.com', 'drift.com',
                'accessibilityassistant.com', 'cdn.accessibilityassistant'
            ];
            function isBlocked(src) {
                if (!src) return false;
                var s = src.toLowerCase();
                for (var i = 0; i < blocked.length; i++) {
                    if (s.indexOf(blocked[i]) !== -1) return true;
                }
                return false;
            }
            function patch(proto, method) {
                var orig = proto[method];
                proto[method] = function(child) {
                    if (child) {
                        var tag = (child.tagName || '').toLowerCase();
                        if (tag === 'script' || tag === 'iframe') {
                            var src = child.src || child.getAttribute('src') || '';
                            if (isBlocked(src)) return child;
                        }
                    }
                    return orig.apply(this, arguments);
                };
            }
            patch(Element.prototype, 'appendChild');
            patch(Element.prototype, 'insertBefore');
        })();
        """

    // Runs at document end — removes third-party RFQ widgets and auto-fills the checkout email.
    private static func cartPageJS(email: String) -> String {
        // Escape the email so it's safe inside a JS string literal
        let safeEmail = email.replacingOccurrences(of: "\\", with: "\\\\")
                             .replacingOccurrences(of: "\"", with: "\\\"")
        return """
        (function() {
            var userEmail = "\(safeEmail)";

            // Remove third-party RFQ widgets
            var rfqText = 'request a quote';
            function removeRFQWidgets() {
                document.querySelectorAll('.rfq-btn, .rfq-collection-btn, .rfq-btn-cart, .g-rfq-button, .globo-rfq-btn').forEach(function(el) { el.remove(); });
                document.querySelectorAll('button, a, [role="button"]').forEach(function(el) {
                    if ((el.textContent || '').trim().toLowerCase() === rfqText) el.remove();
                });
            }
            removeRFQWidgets();
            [400, 1000, 2500].forEach(function(ms) { setTimeout(removeRFQWidgets, ms); });
            new MutationObserver(removeRFQWidgets).observe(document.body, { childList: true, subtree: true });

            // Auto add to cart when URL contains ?autoAddToCart=1
            (function() {
                var params = new URLSearchParams(window.location.search);
                if (params.get('autoAddToCart') !== '1') return;
                var shouldCheckout = params.get('autoCheckout') === '1';
                var attempted = false;
                function tryAdd() {
                    if (attempted) return;
                    var form = document.querySelector('form[action*="/cart/add"]');
                    if (!form) return;
                    var idInput = form.querySelector('input[name="id"], select[name="id"]');
                    if (!idInput || !idInput.value) return;
                    attempted = true;
                    fetch('/cart/add.js', {
                        method: 'POST',
                        headers: { 'Content-Type': 'application/json' },
                        body: JSON.stringify({ items: [{ id: parseInt(idInput.value), quantity: 1 }] })
                    })
                    .then(function() {
                        window.location.href = shouldCheckout ? '/checkout' : '/cart';
                    })
                    .catch(function() {
                        var btn = form.querySelector('[type="submit"], [name="add"]');
                        if (btn) btn.click();
                    });
                }
                [300, 800, 1500, 3000].forEach(function(ms) { setTimeout(tryAdd, ms); });
            })();

            // Auto-fill email on cart and checkout pages
            if (!userEmail) return;
            function fillEmail() {
                var selectors = [
                    '#email', 'input[name="email"]', 'input[type="email"]',
                    '#checkout_email', '#checkout_email_or_phone',
                    '[data-email]', 'input[autocomplete="email"]'
                ];
                selectors.forEach(function(sel) {
                    document.querySelectorAll(sel).forEach(function(input) {
                        if (!input.value) {
                            input.value = userEmail;
                            input.dispatchEvent(new Event('input', { bubbles: true }));
                            input.dispatchEvent(new Event('change', { bubbles: true }));
                        }
                    });
                });
            }
            fillEmail();
            [500, 1500, 3000].forEach(function(ms) { setTimeout(fillEmail, ms); });
            new MutationObserver(fillEmail).observe(document.body, { childList: true, subtree: true });
        })();
        """
    }

    func makeUIViewController(context: Context) -> AuthenticatedBrowserViewController {
        let vc = AuthenticatedBrowserViewController()
        vc.configure(
            url: nil,
            title: "Browse",
            earlyJS: Self.widgetBlockerJS,
            customCSS: Self.shopifyCSS,
            customJS: Self.cartPageJS(email: userInformation.email),
            showNavButtons: false,
            blockCheckoutNavigation: false
        )
        vc.bottomChromeHeight = CustomTabBar.barHeight
        vc.topChromeHeight = BrowseView.browserBarHeight - BrowseView.browserBarTopLift
        vc.onNavigationStateChange = { [controller] back, forward in
            DispatchQueue.main.async {
                controller.canGoBack = back
                controller.canGoForward = forward
            }
        }
        controller.viewController = vc
        return vc
    }

    func updateUIViewController(_ uiViewController: AuthenticatedBrowserViewController, context: Context) {
        controller.viewController = uiViewController
        controller.drainQueue()
    }
}
