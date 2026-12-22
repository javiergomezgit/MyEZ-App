//
//  DealsView.swift
//  MyEZ
//
//  Created by Javier Gomez on 3/9/26.
//  Copyright © 2026 JDev. All rights reserved.
//

import SwiftUI
import FirebaseDatabase

// MARK: - Tab

private enum DealsTab: CaseIterable {
    case points, deals

    var label: String {
        switch self {
        case .points: return "🎯 Points"
        case .deals:  return "💰 Deals"
        }
    }
}

// MARK: - Main View

struct DealsView: View {
    @StateObject private var dealsVM  = DealsViewModel(path: "dealsLinks")
    @StateObject private var pointsVM = DealsViewModel(path: "pointsActivities")
    @EnvironmentObject private var appState: AppState
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    @State private var selectedTab: DealsTab = .points
    @State private var blogItem: IdentifiableURL?
    @State private var showingPurchaseConfirm = false
    @State private var showingGame = false

    private var activeVM: DealsViewModel {
        selectedTab == .deals ? dealsVM : pointsVM
    }

    var body: some View {
        VStack(spacing: 0) {
            tabPicker
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 8)

            tabContent
        }
        .overlay(alignment: .bottomTrailing) {
            gameButton
                .padding(.trailing, 20)
                .padding(.bottom, 95) // clears the 75pt custom tab bar
        }
        .fullScreenCover(isPresented: $showingGame) {
            MiniGameView()
        }
        .background { SceneBackgroundView() }
        .toolbar(.hidden, for: .navigationBar)
        .task { dealsVM.load(); pointsVM.load() }
        .onAppear { checkPendingPurchase() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { checkPendingPurchase() }
        }
        .alert("Purchase Complete?", isPresented: $showingPurchaseConfirm) {
            Button("Yes, I completed it") {
                if let dealID = appState.pendingPointsDealID,
                   let deal = pointsVM.deals.first(where: { $0.id == dealID }) {
                    recordActivity(for: deal)
                }
                appState.pendingPointsDealID = nil
            }
            Button("No", role: .cancel) {
                appState.pendingPointsDealID = nil
            }
        } message: {
            Text("Did you complete your purchase? Your points will be added if you did.")
        }
        .sheet(item: $blogItem) { item in
            SafariView(url: item.url).ignoresSafeArea()
        }
    }

    // MARK: Game Button

    private var gameButton: some View {
        Button {
            showingGame = true
        } label: {
            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 60, height: 60)
                .background(
                    Circle().fill(LinearGradient(colors: [AppColors.buttonRedStart, AppColors.buttonRedEnd],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                )
                .highContrastEdge(Circle())
                .shadow(color: Color.black.opacity(0.2), radius: 10, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Play \(MiniGameViewModel.gameTitle)")
    }

    // MARK: Tab Picker

    private var tabPicker: some View {
        let isLight = colorScheme == .light
        return HStack(spacing: 0) {
            ForEach(DealsTab.allCases, id: \.self) { tab in
                let isSelected = selectedTab == tab
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { selectedTab = tab }
                } label: {
                    Text(tab.label)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(isSelected ? .white : AppColors.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isSelected
                                    ? LinearGradient(colors: [AppColors.buttonRedStart, AppColors.buttonRedEnd],
                                                     startPoint: .leading, endPoint: .trailing)
                                    : LinearGradient(colors: [Color.clear, Color.clear],
                                                     startPoint: .leading, endPoint: .trailing))
                        )
                        .highContrastEdge(RoundedRectangle(cornerRadius: 10, style: .continuous), isActive: isSelected)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(isLight ? Color.white : AppColors.surfaceSecondary)
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(AppColors.borderSubtle, lineWidth: isLight || contrast == .increased ? 1 : 0)
                )
        )
    }

    // MARK: Tab Content

    @ViewBuilder
    private var tabContent: some View {
        if activeVM.isLoading {
            Spacer()
            ProgressView("Loading...")
                .tint(AppColors.textPrimary)
                .foregroundColor(AppColors.textPrimary)
            Spacer()
        } else if let errorMessage = activeVM.errorMessage {
            Spacer()
            DealsFeedbackView(
                title: "Unable to load \(selectedTab == .points ? "points" : "deals")",
                message: errorMessage,
                buttonTitle: "Try Again",
                action: activeVM.load
            )
            .padding(.horizontal, 28)
            Spacer()
        } else {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    Text(selectedTab.label)
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(AppColors.textPrimary)

                    if activeVM.deals.isEmpty {
                        DealsEmptyView(tab: selectedTab == .points ? "Points" : "Deals", onRefresh: activeVM.load)
                    } else {
                        VStack(spacing: 28) {
                            ForEach(activeVM.deals) { deal in
                                DealCard(deal: deal) { handleAction(for: deal) }
                            }
                        }
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, 100)
            }
            .padding(.horizontal, 20)
            .refreshable { activeVM.load() }
        }
    }

    private func handleAction(for deal: DealsViewModel.DealItem) {
        // One line per tap, so a console paste is enough to tell what a card actually did.
        // Every `return` below logs its reason: a silent return is how a dud deal used to
        // vanish without trace.
        print("👆 TAP '\(deal.name)' [id=\(deal.id)] type=\(deal.normalizedActionType) " +
              "score=\(deal.score) expires=\(deal.expiryLabel ?? "never") value=\(deal.actionValue)")

        // The card disables its own button, but every other entry point is guarded here too:
        // an expired deal must never reach checkout or a discount code.
        guard !deal.isExpired else {
            print("⚠️ Ignored action on expired deal \(deal.name)")
            return
        }
        switch deal.normalizedActionType {
        case "go_to", "go_to_link":
            guard let url = URL(string: deal.actionValue) else {
                print("❌ go_to: actionValue is not a URL — \(deal.actionValue)")
                return
            }
            print("✅ go_to -> \(url.absoluteString)")
            appState.pendingBrowseURL = url
            appState.selectedTab = .browse

        case "add_to_cart":
            openAddToCart(deal: deal)

        case "call_now":
            let digits = deal.actionValue.filter(\.isNumber)
            guard !digits.isEmpty, let url = URL(string: "tel://\(digits)") else {
                print("❌ call_now: no usable digits in \(deal.actionValue)")
                return
            }
            print("✅ call_now -> \(url.absoluteString) (silent no-op in the simulator)")
            UIApplication.shared.open(url)

        case "email_now":
            guard let topVC = UIApplication.shared.topMostViewController() else {
                print("❌ email_now: no view controller to present from")
                return
            }
            print("✅ email_now -> \(deal.actionValue)")
            EmailSender.shared.presentEmailSender(from: topVC, to: [deal.actionValue],
                                      subject: "MyEZ – \(deal.name)", body: "")

        case "text_now":
            let digits = deal.actionValue.filter(\.isNumber)
            guard !digits.isEmpty, let url = URL(string: "sms:\(digits)") else {
                print("❌ text_now: no usable digits in \(deal.actionValue)")
                return
            }
            print("✅ text_now -> \(url.absoluteString)")
            UIApplication.shared.open(url)

        case "blog_reading":
            let raw = deal.actionValue.trimmingCharacters(in: .whitespacesAndNewlines)
            let urlString = raw.hasPrefix("http") ? raw : "https://\(raw)"
            guard let url = URL(string: urlString) else {
                print("❌ blog_reading: not a URL — \(raw)")
                return
            }
            print("✅ blog_reading -> \(url.absoluteString)")
            blogItem = IdentifiableURL(url: url)
            recordActivity(for: deal)

        case "buy_product":
            print("✅ buy_product -> \(deal.actionValue)")
            appState.pendingPointsDealID = deal.id
            openBuyProduct(deal: deal)

        case "post_sharing":
            print("✅ post_sharing — opening share sheet")
            sharePost(deal: deal)

        case "social_sharing":
            print("✅ social_sharing — opening share sheet")
            shareSocial(deal: deal)

        case "share_anything":
            print("✅ share_anything — opening share sheet")
            shareAnything(deal: deal)

        default:
            print("❌ Unknown actionType '\(deal.actionType)' — card does nothing")
        }
    }

    private func sharePost(deal: DealsViewModel.DealItem) {
        let message = "🔥 Just read this from EZ Inflatables — \(deal.name). Check it out!"
        let items: [Any] = [message, URL(string: deal.actionValue)].compactMap { $0 }
        presentShareSheet(items: items, deal: deal)
    }

    private func shareSocial(deal: DealsViewModel.DealItem) {
        let message = "🔥 Just read this from EZ Inflatables — \(deal.name). Check it out!"
        let items: [Any] = [message, URL(string: deal.actionValue)].compactMap { $0 }
        presentShareSheet(items: items, deal: deal)
    }

    private func shareAnything(deal: DealsViewModel.DealItem) {
        let message = "🎉 Sharing this with you from EZ Inflatables — \(deal.name). Don't miss it!"
        let items: [Any] = [message, URL(string: deal.actionValue)].compactMap { $0 }
        presentShareSheet(items: items, deal: deal)
    }

    private func presentShareSheet(items: [Any], deal: DealsViewModel.DealItem) {
        guard let topVC = UIApplication.shared.topMostViewController() else { return }
        let ac = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let popover = ac.popoverPresentationController {
            popover.sourceView = topVC.view
            popover.sourceRect = CGRect(x: topVC.view.bounds.midX, y: topVC.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        ac.completionWithItemsHandler = { activity, completed, _, error in
            if let error {
                print("❌ Share failed: \(error.localizedDescription)")
            }
            guard completed else {
                print("⚠️ Share cancelled — no points awarded for '\(deal.name)'")
                return
            }
            print("✅ Shared via \(activity?.rawValue ?? "unknown") — recording \(deal.score) pts")
            recordActivity(for: deal)
        }
        topVC.present(ac, animated: true)
    }

    // DEALS: navigates to the product page with ?autoAddToCart=1.
    // The JS injected in BrowseView reads the variant from the page form,
    // calls Shopify's AJAX cart API, and redirects to /cart.
    private func openAddToCart(deal: DealsViewModel.DealItem) {
        let raw = deal.actionValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let urlString = raw.hasPrefix("http") ? raw : "https://\(raw)"
        guard var comps = URLComponents(string: urlString) else {
            print("❌ add_to_cart: not a URL — \(raw)")
            return
        }
        var items = comps.queryItems ?? []
        items.append(URLQueryItem(name: "autoAddToCart", value: "1"))
        comps.queryItems = items
        guard let finalURL = comps.url else {
            print("❌ add_to_cart: could not build URL from \(urlString)")
            return
        }
        print("✅ add_to_cart -> \(finalURL.absoluteString)")
        DispatchQueue.main.async {
            appState.pendingBrowseURL = finalURL
            appState.selectedTab = .browse
        }
    }

    // POINTS: applies coupon then navigates to the product page with
    // ?autoAddToCart=1&autoCheckout=1. The JS auto-adds the item and
    // redirects to /checkout where the email is pre-filled.
    private func openBuyProduct(deal: DealsViewModel.DealItem) {
        let raw = deal.actionValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let urlString = raw.hasPrefix("http") ? raw : "https://\(raw)"
        guard var productComps = URLComponents(string: urlString),
              let host = productComps.host else { return }

        var qItems = productComps.queryItems ?? []
        qItems.append(URLQueryItem(name: "autoAddToCart", value: "1"))
        qItems.append(URLQueryItem(name: "autoCheckout", value: "1"))
        productComps.queryItems = qItems
        guard let productURL = productComps.url else { return }
        let redirectPath = productURL.path + "?" + (productURL.query ?? "")

        let navigate: (String) -> Void = { code in
            var discountComps = URLComponents(string: "https://\(host)/discount/\(code)")
            discountComps?.queryItems = [URLQueryItem(name: "redirect", value: redirectPath)]
            guard let finalURL = discountComps?.url else { return }
            DispatchQueue.main.async {
                appState.pendingBrowseURL = finalURL
                appState.selectedTab = .browse
            }
        }

        if let code = deal.couponCode, !code.isEmpty {
            navigate(code)
        } else {
            Database.database().reference().child("coupon_code")
                .observeSingleEvent(of: .value) { snapshot in
                    let code = snapshot.value as? String ?? ""
                    navigate(code)
                }
        }
    }

    private func checkPendingPurchase() {
        guard appState.pendingPointsDealID != nil else { return }
        showingPurchaseConfirm = true
    }

    private func recordActivity(for deal: DealsViewModel.DealItem) {
        let uid = UserDefaults.standard.string(forKey: "firebaseUID") ?? ""
        guard !uid.isEmpty else {
            print("❌ No firebaseUID — points NOT recorded for '\(deal.name)'")
            return
        }

        let db = Database.database().reference()
        let transactionRef = db.child("users").child(uid)
            .child("pointTransactions").child(deal.id)

        // Only record once — if the activity ID already exists, skip
        transactionRef.observeSingleEvent(of: .value) { snapshot in
            guard !snapshot.exists() else {
                print("⚠️ '\(deal.name)' already recorded — no points awarded (this is correct)")
                return
            }

            let data: [String: Any] = [
                "doneDate": Date().timeIntervalSince1970,
                "score": deal.score,
                "type": deal.actionType
            ]
            transactionRef.setValue(data)
            print("✅ Recorded pointTransactions/\(deal.id) — score \(deal.score)")

            guard deal.score > 0 else {
                print("ℹ️ '\(deal.name)' has score 0 — leaderboard not touched")
                return
            }

            let monthKey = LeaderboardDisplay.currentMonthKey

            db.child("leaderboards").child(monthKey).child(uid).child("score")
                .setValue(ServerValue.increment(NSNumber(value: deal.score)))
            print("✅ Leaderboard \(monthKey) +\(deal.score)")

            // The increment above creates the row with a score and nothing else, so the
            // name has to be written too or it renders as "—".
            LeaderboardDisplay.sync(uid: uid, db: db)
        }
    }
}

// MARK: - Deal Card

private struct DealCard: View {
    let deal: DealsViewModel.DealItem
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Color(AppColors.surfaceSecondary)
                .overlay(
                    AsyncImage(url: deal.imageURL) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        case .failure:
                            fallbackImageView
                        case .empty:
                            ZStack {
                                AppColors.surfaceSecondary
                                ProgressView().tint(AppColors.accentRedText)
                            }
                        @unknown default:
                            fallbackImageView
                        }
                    }
                )
                .clipped()
            .frame(maxWidth: .infinity)
            .frame(height: 190)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            HStack(alignment: .top, spacing: 8) {
                Text(deal.name)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(AppColors.textPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let expiryLabel = deal.expiryLabel {
                    ExpiryPill(label: expiryLabel, isSoon: deal.isExpiringSoon)
                }
            }

            HStack(alignment: .top, spacing: 8) {
                if let subtitle = deal.subtitle {
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundColor(AppColors.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Spacer()
                }

                if let countdown = deal.countdownLabel {
                    Text(countdown)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(deal.isExpiringSoon ? AppColors.alertText : AppColors.textMuted)
                        .multilineTextAlignment(.trailing)
                }
            }

            HStack(spacing: 12) {
                Button(action: action) {
                    HStack(spacing: 6) {
                        Text(deal.isExpired ? "Expired" : deal.buttonTitle)
                            .font(.system(size: 15, weight: .semibold))
                        if deal.isExpired {
                            Image(systemName: "clock.badge.xmark")
                                .font(.system(size: 13, weight: .bold))
                        } else if deal.normalizedActionType == "go_to", let emoji = deal.emoji {
                            Text(emoji)
                                .font(.system(size: 15))
                        } else {
                            Image(systemName: deal.buttonIcon)
                                .font(.system(size: 13, weight: .bold))
                        }
                    }
                    .foregroundColor(deal.isExpired ? AppColors.textMuted : .white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 13)
                    .frame(maxWidth: .infinity)
                    .background(
                        LinearGradient(
                            colors: deal.isExpired
                                ? [AppColors.surfaceSecondary, AppColors.surfaceSecondary]
                                : deal.isPointsActivity
                                    ? [AppColors.buttonBlueStart, AppColors.buttonBlueEnd]
                                    : [AppColors.buttonRedStart, AppColors.buttonRedEnd],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(AppColors.borderSubtle, lineWidth: deal.isExpired ? 1 : 0)
                    )
                    .highContrastEdge(RoundedRectangle(cornerRadius: 12, style: .continuous), isActive: !deal.isExpired)
                }
                .buttonStyle(.plain)
                // An expired offer must not reach checkout. The label alone used to say it was
                // over while the button still worked.
                .disabled(deal.isExpired)

            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sceneCard(cornerRadius: 22, fillColor: AppColors.surfacePrimary)
    }

    private var fallbackImageView: some View {
        ZStack {
            LinearGradient(
                colors: [AppColors.surfaceSecondary, AppColors.surfaceElevated],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            if deal.normalizedActionType == "go_to" {
                Text(deal.emoji ?? "⭐")
                    .font(.system(size: 60))
            } else {
                Image(systemName: "tag.fill")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundColor(AppColors.textMuted)
            }
        }
    }
}

// MARK: - Expiry Pill

private struct ExpiryPill: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let label: String
    let isSoon: Bool

    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(isSoon ? AppColors.alertText : AppColors.textMuted)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill((isSoon ? AppColors.buttonRedStart : AppColors.textMuted).opacity(contrast == .increased ? 0 : 0.10))
            )
            .overlay(
                Capsule()
                    .strokeBorder(isSoon ? AppColors.alertText : AppColors.textMuted,
                                  lineWidth: contrast == .increased ? 1 : 0)
            )
    }
}

// MARK: - Empty State

private struct DealsEmptyView: View {
    let tab: String
    let onRefresh: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(AppColors.buttonRedStart.opacity(0.08))
                    .frame(width: 88, height: 88)
                Image(systemName: "tag.slash.fill")
                    .font(.system(size: 36, weight: .medium))
                    .foregroundColor(AppColors.accentRedText)
            }

            VStack(spacing: 8) {
                Text("No Active \(tab)")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(AppColors.textPrimary)

                Text("Check back soon — new offers are added regularly.")
                    .font(.system(size: 14))
                    .foregroundColor(AppColors.textSecondary)
                    .multilineTextAlignment(.center)
            }

            Button("Refresh", action: onRefresh)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 28)
                .padding(.vertical, 13)
                .background(
                    LinearGradient(
                        colors: [AppColors.buttonRedStart, AppColors.buttonRedEnd],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    in: Capsule()
                )
                .highContrastEdge(Capsule())
        }
        .padding(32)
        .frame(maxWidth: .infinity)
        .sceneCard()
        .padding(.top, 40)
    }
}

// MARK: - Feedback View

private struct DealsFeedbackView: View {
    let title: String
    let message: String
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Text(title)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(AppColors.textPrimary)

            Text(message)
                .font(.system(size: 15))
                .foregroundColor(AppColors.textSecondary)
                .multilineTextAlignment(.center)

            Button(buttonTitle, action: action)
                .font(.system(size: 15, weight: .semibold))
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [AppColors.buttonRedStart, AppColors.buttonRedEnd],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                )
                .highContrastEdge(Capsule())
                .foregroundColor(.white)
        }
        .padding(24)
        .sceneCard()
    }
}

// MARK: - ViewModel

final class DealsViewModel: ObservableObject {
    struct DealItem: Identifiable {
        let id: String
        let actionType: String
        let actionValue: String
        let emoji: String?
        let subtype: String?
        let imageURL: URL?
        let name: String
        let subtitle: String?
        let sort: Int
        let expiresAt: Date?
        let score: Int
        let couponCode: String?

        var buttonTitle: String {
            switch normalizedActionType {
            case "go_to":
                guard let sub = subtype, !sub.isEmpty else { return "Go To" }
                return sub.replacingOccurrences(of: "_", with: " ").capitalized
            case "go_to_link":      return "View Offer"
            case "call_now":        return "Call Now"
            case "email_now":       return "Email Us"
            case "text_now":        return "Text Us"
            case "add_to_cart":     return "Add to Cart"
            case "blog_reading":    return "Read More"
            case "post_sharing":    return "Share Post"
            case "social_sharing":  return "Share Social Media"
            case "buy_product":     return "Buy Now"
            case "share_anything":  return "Share"
            default:                return "View Offer"
            }
        }

        var buttonIcon: String {
            switch normalizedActionType {
            case "go_to":           return "arrow.up.right"
            case "go_to_link":      return "arrow.up.right"
            case "call_now":        return "phone.fill"
            case "email_now":       return "envelope.fill"
            case "text_now":        return "message.fill"
            case "add_to_cart":     return "cart.badge.plus"
            case "blog_reading":    return "book.fill"
            case "post_sharing":    return "square.and.arrow.up"
            case "social_sharing":  return "person.2.fill"
            case "buy_product":     return "bag.fill"
            case "share_anything":  return "square.and.arrow.up"
            default:                return "tag.fill"
            }
        }

        var normalizedActionType: String {
            actionType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }

        var isPointsActivity: Bool { score > 0 }

        var expiryLabel: String? {
            guard let date = expiresAt else { return nil }
            guard date > Date() else { return "Expired" }
            // The year is only shown when the deal does not end in the current one. Two deals a
            // year apart both read "Ends Dec 30" otherwise, which badly understates the far one.
            let calendar = Calendar.current
            let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: Date())
            let formatter = DateFormatter()
            formatter.dateFormat = sameYear ? "MMM d" : "MMM d, yyyy"
            return "Ends \(formatter.string(from: date))"
        }

        var countdownLabel: String? {
            guard let date = expiresAt else { return nil }
            let seconds = date.timeIntervalSince(Date())
            guard seconds > 0 else { return nil }
            let days = Int(seconds / 86400)
            let hours = Int(seconds.truncatingRemainder(dividingBy: 86400) / 3600)
            if days > 0 { return "\(days) day\(days == 1 ? "" : "s"), \(hours) hr\(hours == 1 ? "" : "s")" }
            let minutes = Int(seconds.truncatingRemainder(dividingBy: 3600) / 60)
            if hours > 0 { return "\(hours) hr\(hours == 1 ? "" : "s"), \(minutes) min" }
            return "\(minutes) min"
        }

        var isExpiringSoon: Bool {
            guard let date = expiresAt else { return false }
            return date.timeIntervalSince(Date()) < 3 * 86400
        }

        /// A deal past its expiry date. Items with no `expiresAt` never expire.
        var isExpired: Bool {
            guard let date = expiresAt else { return false }
            return date <= Date()
        }
    }

    @Published var deals: [DealItem] = []
    @Published var isLoading = true
    @Published var errorMessage: String?

    private lazy var dbRef: DatabaseReference = Database.database().reference()
    private let path: String

    init(path: String) {
        self.path = path
    }

    func load() {
        isLoading = true
        errorMessage = nil

        dbRef.child(path).observeSingleEvent(of: .value) { [weak self] snapshot in
            guard let self else { return }
            let items = Self.extractDealItems(from: snapshot)
                .sorted { lhs, rhs in
                    lhs.sort == rhs.sort
                        ? lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                        : lhs.sort < rhs.sort
                }
            print("✅ \(self.path): \(snapshot.childrenCount) rows in Firebase, \(items.count) shown")
            DispatchQueue.main.async {
                // Every published item is shown. This used to be capped at 5, which silently hid
                // the sixth deal onwards with no error and no sign of it from the admin side.
                self.deals = items
                self.errorMessage = items.isEmpty ? "No items found." : nil
                self.isLoading = false
            }
        } withCancel: { [weak self] error in
            DispatchQueue.main.async {
                self?.errorMessage = error.localizedDescription
                self?.deals = []
                self?.isLoading = false
            }
        }
    }

    // kept for backward compatibility with call sites that used loadDeals()
    func loadDeals() { load() }

    private static func extractDealItems(from snapshot: DataSnapshot) -> [DealItem] {
        let directItems = snapshot.children.allObjects
            .compactMap { $0 as? DataSnapshot }
            .compactMap(makeDealItem(from:))
        if !directItems.isEmpty { return directItems }
        return snapshot.children.allObjects
            .compactMap { $0 as? DataSnapshot }
            .flatMap { parent in
                parent.children.allObjects
                    .compactMap { $0 as? DataSnapshot }
                    .compactMap(makeDealItem(from:))
            }
    }

    private static func makeDealItem(from snapshot: DataSnapshot) -> DealItem? {
        guard let value = snapshot.value as? [String: Any] else {
            print("⚠️ Deal '\(snapshot.key)' skipped: not an object")
            return nil
        }

        let actionType  = stringValue(in: value, keys: ["actionType", "action_type"])
        let actionValue = stringValue(in: value, keys: ["actionValue", "action_value"])
        let emoji       = stringValue(in: value, keys: ["emoji"])
        let subtype     = stringValue(in: value, keys: ["subtype"])
        let imageURL    = stringValue(in: value, keys: ["imageURL", "imageUrl", "image_url"])
        let name        = stringValue(in: value, keys: ["name", "title"]) ?? "Deal"
        let subtitle    = stringValue(in: value, keys: ["subtitle", "description", "benefit"])
        let sort        = intValue(in: value, keys: ["sort"]) ?? Int.max
        let expiresAt   = dateValue(in: value, keys: ["expiresAt", "expires_at", "expiry", "expiration"])
        let score       = intValue(in: value, keys: ["score", "points"]) ?? 0
        let couponCode  = stringValue(in: value, keys: ["coupon_code", "couponCode"])

        // A deal missing either of these is dropped from the feed. Say so: a silently
        // missing deal looks identical to one that never saved.
        guard let actionType, let actionValue else {
            print("⚠️ Deal '\(snapshot.key)' (\(name)) skipped: missing \(actionType == nil ? "actionType" : "actionValue"). Keys present: \(value.keys.sorted())")
            return nil
        }

        return DealItem(
            id: snapshot.key,
            actionType: actionType,
            actionValue: actionValue,
            emoji: emoji,
            subtype: subtype,
            imageURL: imageURL.flatMap(URL.init(string:)),
            name: name,
            subtitle: subtitle,
            sort: sort,
            expiresAt: expiresAt,
            score: score,
            couponCode: couponCode
        )
    }

    private static func stringValue(in dict: [String: Any], keys: [String]) -> String? {
        keys.lazy.compactMap { dict[$0] as? String }
            .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private static func intValue(in dict: [String: Any], keys: [String]) -> Int? {
        for key in keys {
            if let v = dict[key] as? Int { return v }
            if let v = dict[key] as? NSNumber { return v.intValue }
            if let v = dict[key] as? String, let i = Int(v) { return i }
        }
        return nil
    }

    private static func dateValue(in dict: [String: Any], keys: [String]) -> Date? {
        for key in keys {
            if let ts = dict[key] as? Double {
                let s = ts > 1_000_000_000_00 ? ts / 1000.0 : ts
                return Date(timeIntervalSince1970: s)
            }
            if let ts = dict[key] as? NSNumber {
                let raw = ts.doubleValue
                let s = raw > 1_000_000_000_00 ? raw / 1000.0 : raw
                return Date(timeIntervalSince1970: s)
            }
            if let str = dict[key] as? String {
                if let d = ISO8601DateFormatter().date(from: str) { return d }
                let df = DateFormatter(); df.dateFormat = "yyyy-MM-dd"
                if let d = df.date(from: str) { return d }
            }
        }
        return nil
    }
}
