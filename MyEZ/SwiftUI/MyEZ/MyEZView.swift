import SwiftUI
import Kingfisher
import FirebaseDatabase

struct MyEZView: View {
    @StateObject private var viewModel = MyEZViewModel()
    @StateObject private var prizeVM = MonthlyPrizeViewModel()
    @State private var showingRanks = false
    @State private var showingMonthlyPrize = false

    // .top, not the default .center: only units on a live order carry a status strip, so
    // cards in a row differ in height and a centred short card floats out of line.
    private let columns = [
        GridItem(.flexible(), spacing: 14, alignment: .top),
        GridItem(.flexible(), spacing: 14, alignment: .top)
    ]

    private var rankTheme: RankTheme {
        RankTheme.forRank(viewModel.categoryImageName.isEmpty ? "minimumweight" : viewModel.categoryImageName)
    }

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM"
        return "\(formatter.string(from: Date())) Top Users"
    }

    var body: some View {
        ZStack {
            SceneBackgroundView()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    rankHeader
                    TopUsersCard(topUsers: viewModel.topUsers, monthlyPlace: viewModel.monthlyPlace, monthlyScore: viewModel.monthlyScore, isLoading: viewModel.isLoadingLeaderboard, headerColor: rankTheme.accent, headerTextColor: rankTheme.base, title: monthTitle, prize: prizeVM.prize, onPrizeTap: { showingMonthlyPrize = true })
                    ordersSection
                    productsSection
                    purchaseHistoryLink
                        .padding(.bottom, 100)
                }
                .padding(.top, 12)
            }
            .padding(.horizontal, 20)
            .refreshable { viewModel.refreshAll(); prizeVM.load() }
        }
        .onAppear { viewModel.load(); prizeVM.load() }
        .sheet(isPresented: $viewModel.showingDownload) {
            if let unit = viewModel.selectedUnit {
                DownloadUnitSheet(unit: unit,
                                  manualLink: viewModel.manualLink,
                                  linkState: viewModel.unitLinkState)
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $showingMonthlyPrize) {
            MonthlyPrizeSheet()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    /// The ledger behind the grid above. A link rather than a section: it is a reference you
    /// look up occasionally, and the list can run to hundreds of lines.
    @ViewBuilder
    private var purchaseHistoryLink: some View {
        if viewModel.isAuthenticated {
            NavigationLink {
                PurchaseHistoryView()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(AppColors.logoTint)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Purchase History")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(AppColors.textPrimary)

                        Text("Every line you have bought, and the points it earned")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(AppColors.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }

                    Spacer(minLength: 0)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(AppColors.textMuted)
                }
                .padding(16)
                .sceneCard(cornerRadius: 20, fillColor: AppColors.surfacePrimary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Purchase History")
            .accessibilityHint("Opens every product line you have bought")
        }
    }

    /// One card per unpaid order. Hidden entirely when nothing is owed, so the tab doesn't
    /// grow an empty "Orders" heading for the many customers who owe nothing.
    @ViewBuilder
    private var ordersSection: some View {
        if viewModel.isAuthenticated, !viewModel.openOrders.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Open Orders")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(AppColors.textPrimary)

                    Spacer()

                    Text("\(viewModel.openOrders.count) unpaid")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(AppColors.textSecondary)
                }

                ForEach(viewModel.openOrders) { order in
                    OrderCard(order: order)
                }
            }
        }
    }

    /// Products sit above the leaderboard: fetching a manual or a photo is a daily errand,
    /// checking the league table is not. The grid stays on the background rather than inside a
    /// card — the unit cards are already `surfacePrimary`, so a container of the same fill would
    /// swallow them.
    private var productsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your Products")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(AppColors.textPrimary)

                Spacer()

                if viewModel.isAuthenticated, !viewModel.displayUnits.isEmpty {
                    Text("\(viewModel.displayUnits.count) units")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(AppColors.textSecondary)
                }
            }

            if viewModel.isAuthenticated {
                if viewModel.displayUnits.isEmpty {
                    Text("If your units are not appearing here, please contact us.")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(AppColors.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(viewModel.displayUnits) { unit in
                            UnitCard(unit: unit,
                                     status: viewModel.unitStatuses[unit.sku]) {
                                viewModel.select(unit: unit)
                            }
                        }
                    }
                }
            } else {
                SignedOutProductsMessage()

                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(0..<3, id: \.self) { _ in
                        PlaceholderUnitCard()
                    }
                }
            }
        }
    }

    private var rankHeader: some View {
        HStack(spacing: 10) {
            Image(viewModel.categoryImageName.isEmpty ? "minimumweight" : viewModel.categoryImageName)
                .resizable()
                .scaledToFit()
                .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text("Your Rank")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(AppColors.textSecondary)

                Text(viewModel.categoryName.isEmpty ? "MINIMUMWEIGHT" : viewModel.categoryName)
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundColor(AppColors.textPrimary)
                    .tracking(0.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                Text("Owned")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(AppColors.textSecondary)

                Text("\(viewModel.ownedWeight.formatted()) lbs")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundColor(AppColors.textPrimary)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .sceneCard(cornerRadius: 26, fillColor: AppColors.surfacePrimary)
        .onTapGesture { showingRanks = true }
        .sheet(isPresented: $showingRanks) {
            RanksView(currentRank: viewModel.categoryImageName)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }
}

struct SignedOutProductsMessage: View {
    var body: some View {
        Text("Sign in to download your inflatables photos.")
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(AppColors.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct UnitCard: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let unit: MyEZViewModel.UnitDisplayItem
    /// Absent when the SKU is on no live order — most owned units, most of the time.
    let status: MyEZViewModel.UnitStatus?
    let onTap: () -> Void

    var body: some View {
        // A Button, not an `.onTapGesture`: a tap gesture carries no button trait, so VoiceOver
        // never announced these as controls and the files sheet was unreachable with it on.
        Button(action: onTap) {
            VStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(AppColors.surfaceSecondary)
                    .frame(height: 112)
                    .overlay {
                        if let url = unit.imageURL {
                            KFImage(url)
                                .placeholder { ProgressView() }
                                .fade(duration: 0.3)
                                .resizable()
                                .scaledToFit()
                                .scaleEffect(1.1)
                        } else {
                            Image("logoLaunch")
                                .resizable()
                                .scaledToFit()
                                .padding(18)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        // The SKU stands in for a product name: Firebase carries no readable
                        // name for a unit yet. Swap this for the name when it does.
                        Text(unit.sku)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(AppColors.textPrimary)
                            .lineLimit(1)

                        Text("Qty: \(unit.qty)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(AppColors.textSecondary)
                    }

                    Spacer(minLength: 0)

                    // Says the card opens something; without it nothing marked these tappable.
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(AppColors.logoTint)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)

                if let status = status {
                    VStack(alignment: .leading, spacing: 5) {
                        ProgressBar(value: status.progress,
                                    tint: status.stage?.isFinished == true
                                        ? AppColors.accentGreen
                                        : AppColors.accentBlue,
                                    height: 5)

                        Text(status.text)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(AppColors.textSecondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
                } else {
                    // Nothing in motion means the unit is theirs: it arrived, or it never had
                    // a live order. Say so rather than leaving the card to trail off — an
                    // unmarked card next to a marked one reads as missing information.
                    ownedBadge
                        .padding(.horizontal, 10)
                        .padding(.bottom, 10)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(AppColors.surfacePrimary)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(AppColors.borderSubtle, lineWidth: contrast.cardBorderWidth)
                    )
                    .shadow(color: Color.black.opacity(0.07), radius: 6, x: 0, y: 3)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(status.map { "\(unit.sku), quantity \(unit.qty), \($0.text)" }
                            ?? "\(unit.sku), quantity \(unit.qty), owned")
        .accessibilityHint("Opens photos and the manual")
    }

    /// Sits where the stage strip sits, so the two never appear at once and the card is the
    /// same height either way.
    private var ownedBadge: some View {
        HStack(spacing: 5) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 12, weight: .bold))

            Text("Owned")
                .font(.system(size: 11, weight: .bold))
                .tracking(0.3)
        }
        .foregroundColor(AppColors.accentGreen)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            Capsule().fill(AppColors.accentGreen.opacity(0.12))
        )
        .highContrastEdge(Capsule())
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// An unpaid order. The bar measures **money paid**, not how far along the order is —
/// the stage bars live on the unit cards and are a separate thing entirely.
struct OrderCard: View {
    let order: MyEZViewModel.OrderDisplayItem

    private static func money(_ value: Double, currency: String) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency.isEmpty ? "USD" : currency
        formatter.maximumFractionDigits = value == value.rounded() ? 0 : 2
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(order.orderNumber)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(AppColors.textPrimary)

                Spacer()

                Text("\(Self.money(order.balanceDue, currency: order.currency)) due")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(AppColors.accentRedText)
            }

            ProgressBar(value: order.paidProgress, tint: AppColors.accentGreen)

            HStack {
                Text("\(Self.money(order.amountPaid, currency: order.currency)) paid")
                Spacer()
                Text("of \(Self.money(order.total, currency: order.currency))")
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(AppColors.textSecondary)
        }
        .padding(16)
        .sceneCard(cornerRadius: 20, fillColor: AppColors.surfacePrimary)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Order \(order.orderNumber), \(Self.money(order.balanceDue, currency: order.currency)) still due of \(Self.money(order.total, currency: order.currency))")
    }
}

/// A plain capsule bar. Used for both meanings, with a different tint each time, so the
/// two never look like the same measurement.
struct ProgressBar: View {
    let value: Double
    let tint: Color
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(AppColors.surfaceSecondary)
                Capsule()
                    .fill(tint)
                    .frame(width: max(0, min(1, value)) * geometry.size.width)
            }
        }
        .frame(height: height)
    }
}

struct PlaceholderUnitCard: View {
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(AppColors.surfaceSecondary)

                Image("logoLaunch")
                    .resizable()
                    .scaledToFit()
                    .padding(20)
            }
            .frame(height: 158)

            Text("Sign In To View")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(AppColors.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
        }
        .sceneCard(cornerRadius: 18, fillColor: AppColors.surfacePrimary)
    }
}

struct TopUsersCard: View {
    let topUsers: [MyEZViewModel.TopUserDisplay]
    let monthlyPlace: Int
    let monthlyScore: Int
    let isLoading: Bool
    let headerColor: Color
    let headerTextColor: Color
    let title: String
    let prize: MonthlyPrizeViewModel.PrizeItem?
    let onPrizeTap: () -> Void

    /// Collapsed by default: the card shows the prize and where the viewer stands, and the full
    /// table only on request. Expanded, it used to push everything else off the first screen.
    @State private var isShowingAll = false

    private static func ordinalString(_ value: Int) -> String {
        let tens = (value / 10) % 10
        let ones = value % 10
        if tens == 1 { return "\(value)th" }
        switch ones {
        case 1: return "\(value)st"
        case 2: return "\(value)nd"
        case 3: return "\(value)rd"
        default: return "\(value)th"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(headerTextColor)
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(headerColor)
                    .clipShape(
                        .rect(
                            topLeadingRadius: 22,
                            bottomLeadingRadius: 0,
                            bottomTrailingRadius: 0,
                            topTrailingRadius: 22
                        )
                    )
            )
            .contentShape(Rectangle())
            .onTapGesture { onPrizeTap() }

            prizeBanner
                .padding(.horizontal, 12)
                .padding(.top, 12)

            summaryBanner
                .padding(.horizontal, 18)
                .padding(.top, 14)

            if isShowingAll {
                VStack(spacing: 12) {
                    HStack {
                        Text("PLACE")
                            .frame(width: 72, alignment: .leading)
                        Text("SCORE")
                            .frame(width: 80, alignment: .leading)
                        Text("NAME")
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(AppColors.textSecondary)
                    .padding(.horizontal, 6)

                    if topUsers.isEmpty {
                        Text("No leaderboard data yet.")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(AppColors.textMuted)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 8)
                    } else {
                        ForEach(topUsers) { user in
                            TopUserRow(
                                place: "\(user.place)",
                                score: user.scoreText,
                                display: user.displayText,
                                medal: user.medal
                            )
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 14)
            }

            Button {
                withAnimation(.easeInOut(duration: 0.2)) { isShowingAll.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text(isShowingAll ? "Hide all users" : "Show all users")
                        .font(.system(size: 15, weight: .semibold))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .rotationEffect(.degrees(isShowingAll ? 180 : 0))
                }
                .foregroundColor(AppColors.logoTint)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(isShowingAll ? "Collapses the leaderboard" : "Shows every ranked user")

            if isShowingAll {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .medium))
                    Text("Pull to refresh")
                        .font(.system(size: 15, weight: .medium))
                }
                .foregroundColor(AppColors.textSecondary)
                .padding(.bottom, 14)
            }
        }
        .sceneCard(cornerRadius: 22, fillColor: AppColors.surfacePrimary)
    }

    private var prizeBanner: some View {
        Button(action: onPrizeTap) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(headerColor.opacity(0.22))
                        .frame(width: 48, height: 48)

                    if let url = prize?.imageURL {
                        AsyncImage(url: url) { phase in
                            if let image = phase.image {
                                image.resizable().scaledToFill()
                            } else {
                                Text(prize?.emoji ?? "\u{1F381}").font(.system(size: 24))
                            }
                        }
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else {
                        Text(prize?.emoji ?? "\u{1F381}").font(.system(size: 24))
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("THIS MONTH\u{2019}S PRIZE")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(AppColors.textSecondary)

                    Text(prize?.name ?? "Tap to see what you can win")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(AppColors.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    if let expiry = prize?.expiryLabel {
                        Text(expiry)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(prize?.isExpiringSoon == true ? AppColors.alertText : AppColors.textMuted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(AppColors.textSecondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(headerColor.opacity(0.12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(headerColor.opacity(0.35), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var summaryBanner: some View {
        Group {
            if monthlyPlace > 0 {
                (
                    Text("I'm in ")
                        .foregroundColor(AppColors.textPrimary)
                    + Text(Self.ordinalString(monthlyPlace) + " place")
                        .foregroundColor(AppColors.accentRedText)
                    + Text(" for the month with ")
                        .foregroundColor(AppColors.textPrimary)
                    + Text("\(monthlyScore) pts")
                        .foregroundColor(AppColors.accentRedText)
                    + Text(".")
                        .foregroundColor(AppColors.textPrimary)
                )
                .multilineTextAlignment(.center)
            } else if isLoading {
                Text("Loading your rank...")
                    .foregroundColor(AppColors.textPrimary)
                    .multilineTextAlignment(.center)
            } else {
                Text("No points yet this month — make a purchase to get on the board!")
                    .foregroundColor(AppColors.textPrimary)
                    .multilineTextAlignment(.center)
            }
        }
        .font(.system(size: 15, weight: .bold))
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AppColors.surfaceSecondary)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(AppColors.borderSubtle, lineWidth: 1)
                )
        )
    }
}

struct TopUserRow: View {
    let place: String
    let score: String
    let display: String
    let medal: String

    var body: some View {
        HStack(spacing: 0) {
            Text("\(medal)  \(place)")
                .foregroundColor(AppColors.textPrimary)
                .frame(width: 72, alignment: .leading)

            Text(score.replacingOccurrences(of: "lbs", with: "pts"))
                .foregroundColor(AppColors.accentGreen)
                .frame(width: 80, alignment: .leading)

            Text(display)
                .foregroundColor(AppColors.textPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .font(.system(size: 15, weight: .bold))
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(AppColors.surfaceSecondary)
        )
    }
}


struct DownloadUnitSheet: View {
    let unit: MyEZViewModel.UnitDisplayItem
    let manualLink: String
    /// Resolved by the view model: a Dropbox folder link from the links API, the product
    /// image when that call fails, or nothing at all. The sheet opens on `.loading` and
    /// updates in place, so a slow service shows a spinner instead of a dead button.
    let linkState: MyEZViewModel.UnitLinkState

    @State private var showingLinkAlert: Bool = false
    @State private var showingManualPDF: Bool = false

    private var resolvedLink: String {
        switch linkState {
        case .files(let link), .imageOnly(let link): return link
        case .loading, .unavailable: return ""
        }
    }

    private var isFilesLink: Bool {
        if case .files = linkState { return true }
        return false
    }

    var body: some View {
        ZStack {
            SceneBackgroundView()

            VStack(spacing: 18) {
                Group {
                    if let url = unit.imageURL {
                        KFImage(url)
                            .placeholder {
                                ProgressView()
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 180)
                            }
                            .fade(duration: 0.3)
                            .resizable()
                            .scaledToFit()
                    } else {
                        Image("logoLaunch")
                            .resizable()
                            .scaledToFit()
                    }
                }
                .frame(height: 180)

                Text(unit.sku)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(AppColors.textPrimary)

                switch linkState {
                case .loading:
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(.white)
                        Text("Finding your files…")
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(AppColors.buttonBlueStart.opacity(0.55))
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .highContrastEdge(RoundedRectangle(cornerRadius: 14, style: .continuous))

                case .files, .imageOnly:
                    Button(isFilesLink ? "Download Files" : "Download Image") {
                        showingLinkAlert = true
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(AppColors.buttonBlueStart)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .highContrastEdge(RoundedRectangle(cornerRadius: 14, style: .continuous))

                case .unavailable:
                    Button("Contact Us") {
                        guard let topVC = UIApplication.shared.topMostViewController() else { return }
                        EmailSender.shared.presentEmailSender(
                            from: topVC,
                            to: ["javier@ezinflatables.com"],
                            subject: "Download Request – \(unit.sku)",
                            body: "Hi, I need the download files for my unit: \(unit.sku)."
                        )
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(AppColors.buttonRedStart)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .highContrastEdge(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                Button("Download Manual") {
                    guard !manualLink.isEmpty else { return }
                    showingManualPDF = true
                }
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(manualLink.isEmpty ? AppColors.buttonGhostFill.opacity(0.5) : AppColors.buttonGhostFill)
                .foregroundColor(manualLink.isEmpty ? AppColors.textMuted : AppColors.textPrimary)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .disabled(manualLink.isEmpty)
                .sheet(isPresented: $showingManualPDF) {
                    if let url = URL(string: manualLink) {
                        SafariView(url: url)
                            .ignoresSafeArea()
                    }
                }

                Spacer()
            }
            .padding(24)
            .sceneCard(cornerRadius: 24, fillColor: AppColors.surfacePrimary)
            .padding(20)
        }
        .alert(Text(isFilesLink ? "Download Files" : "Download Image"), isPresented: $showingLinkAlert) {
            Button("Copy Link") {
                // A Dropbox share link downloads rather than previews with dl=1.
                let downloadLink = resolvedLink.replacingOccurrences(of: "dl=0", with: "dl=1")
                UIPasteboard.general.string = downloadLink
            }
            Button("Go to Website") {
                guard let url = URL(string: resolvedLink), !resolvedLink.isEmpty else { return }
                UIApplication.shared.open(url)
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Choose how to access the \(isFilesLink ? "files" : "image") for \(unit.sku).")
        }
    }

}


// MARK: - Monthly Prize Sheet

struct MonthlyPrizeSheet: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @StateObject private var vm = MonthlyPrizeViewModel()

    private let gradientTop    = AppColors.prizeGradientTop
    private let gradientBottom = AppColors.prizeGradientBottom
    private var imageSide: CGFloat { UIScreen.main.bounds.width - 40 }

    var body: some View {
        ZStack {
            // Warm festive background
            LinearGradient(
                colors: [gradientTop, gradientBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            Group {
                if vm.isLoading {
                    VStack(spacing: 14) {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(1.4)
                        Text("Loading prize...")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.white.opacity(contrast == .increased ? 1 : 0.85))
                    }
                } else if let prize = vm.prize {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {

                            // Hero header
                            VStack(spacing: 6) {
                                Text("🎁")
                                    .font(.system(size: 52))
                                Text("Monthly Prize")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(.white.opacity(contrast == .increased ? 1 : 0.8))
                                    .kerning(2)
                                    .textCase(.uppercase)
                                Text("TOP BUYER WINS FREE!")
                                    .font(.system(size: 26, weight: .heavy))
                                    .foregroundColor(.white)
                                    .multilineTextAlignment(.center)
                            }
                            .padding(.top, 32)
                            .padding(.bottom, 28)
                            .padding(.horizontal, 24)

                            // White card
                            VStack(alignment: .leading, spacing: 0) {

                                // Square image
                                ZStack {
                                    Color(AppColors.surfaceSecondary)
                                    if let url = prize.imageURL {
                                        AsyncImage(url: url) { image in
                                            image.resizable().scaledToFit()
                                        } placeholder: {
                                            Text(prize.emoji)
                                                .font(.system(size: imageSide * 0.45))
                                        }
                                    } else {
                                        Text(prize.emoji)
                                            .font(.system(size: imageSide * 0.45))
                                    }
                                }
                                .frame(width: imageSide, height: imageSide)
                                .clipShape(
                                        UnevenRoundedRectangle(
                                            topLeadingRadius: 24,
                                            bottomLeadingRadius: 0,
                                            bottomTrailingRadius: 0,
                                            topTrailingRadius: 24
                                        )
                                    )

                                // Info area
                                VStack(alignment: .leading, spacing: 12) {
                                    // "FREE" badge + name row
                                    HStack(alignment: .top, spacing: 10) {
                                        Text("FREE")
                                            .font(.system(size: 11, weight: .heavy))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(
                                                Capsule()
                                                    .fill(LinearGradient(
                                                        colors: [gradientTop, gradientBottom],
                                                        startPoint: .leading, endPoint: .trailing
                                                    ))
                                            )

                                        Text(prize.emoji + "  " + prize.name)
                                            .font(.system(size: 18, weight: .bold))
                                            .foregroundColor(AppColors.textPrimary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }

                                    // Subtitle
                                    if let subtitle = prize.subtitle {
                                        Text(subtitle)
                                            .font(.system(size: 14))
                                            .foregroundColor(AppColors.textSecondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }

                                    // Expiry
                                    if let expiry = prize.expiryLabel {
                                        HStack(spacing: 5) {
                                            Image(systemName: "clock")
                                                .font(.system(size: 12))
                                            Text(expiry)
                                                .font(.system(size: 13, weight: .medium))
                                        }
                                        .foregroundColor(prize.isExpiringSoon ? AppColors.accentRedText : AppColors.textMuted)
                                    }
                                }
                                .padding(20)
                            }
                            .background(AppColors.surfacePrimary)
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .shadow(color: Color.black.opacity(0.12), radius: 20, x: 0, y: 8)
                            .padding(.horizontal, 20)
                            .padding(.bottom, 40)
                        }
                    }
                } else {
                    VStack(spacing: 14) {
                        Text("🎁")
                            .font(.system(size: 52))
                        Text("No prize announced yet.\nCheck back soon!")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.white.opacity(contrast == .increased ? 1 : 0.85))
                            .multilineTextAlignment(.center)
                    }
                }
            }
        }
        .onAppear { vm.load() }
    }
}

final class MonthlyPrizeViewModel: ObservableObject {
    @Published var prize: PrizeItem?
    @Published var isLoading = true

    struct PrizeItem {
        let name: String
        let subtitle: String?
        let emoji: String
        let imageURL: URL?
        let expiresAt: Date?

        var expiryLabel: String? {
            guard let date = expiresAt else { return nil }
            guard date > Date() else { return "Ended" }
            let df = DateFormatter()
            df.dateStyle = .medium
            df.timeStyle = .none
            return "Ends \(df.string(from: date))"
        }

        var isExpiringSoon: Bool {
            guard let date = expiresAt else { return false }
            let remaining = date.timeIntervalSinceNow
            return remaining > 0 && remaining < 3 * 24 * 3600
        }
    }

    func load() {
        Database.database().reference().child("monthly_prize")
            .observeSingleEvent(of: .value) { [weak self] snapshot in
                let item = Self.parsePrize(from: snapshot)
                DispatchQueue.main.async {
                    self?.prize = item
                    self?.isLoading = false
                }
            }
    }

    private static func parsePrize(from snapshot: DataSnapshot) -> PrizeItem? {
        if let dict = snapshot.value as? [String: Any], dict["name"] != nil {
            return makePrizeItem(from: dict)
        }
        for case let child as DataSnapshot in snapshot.children {
            if let dict = child.value as? [String: Any] {
                return makePrizeItem(from: dict)
            }
        }
        return nil
    }

    private static func makePrizeItem(from dict: [String: Any]) -> PrizeItem? {
        let name = (dict["name"] as? String ?? dict["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let subtitle = dict["subtitle"] as? String ?? dict["description"] as? String
        let emoji = dict["emoji"] as? String ?? "🎁"
        let imageURLString = dict["imageURL"] as? String ?? dict["imageUrl"] as? String ?? dict["image_url"] as? String
        let imageURL = imageURLString.flatMap(URL.init(string:))
        let expiresAt = dateValue(in: dict, keys: ["expiresAt", "expires_at", "expiry", "expiration"])
        return PrizeItem(name: name, subtitle: subtitle, emoji: emoji, imageURL: imageURL, expiresAt: expiresAt)
    }

    private static func dateValue(in dict: [String: Any], keys: [String]) -> Date? {
        for key in keys {
            if let ts = dict[key] as? Double {
                let s = ts > 1_000_000_000_00 ? ts / 1000.0 : ts
                return Date(timeIntervalSince1970: s)
            }
            if let ts = dict[key] as? NSNumber {
                let s = ts.doubleValue > 1_000_000_000_00 ? ts.doubleValue / 1000.0 : ts.doubleValue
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
