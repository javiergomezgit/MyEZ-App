import SwiftUI
import FirebaseDatabase

/// One purchased product line, as the nightly SalesMaster job records it at
/// `users/{uid}/transactions/{key}`.
///
/// The key comes in two formats — `{orderNo}_{sku}` for new entries, a bare number for old
/// ones — so it is kept only for identity and never parsed. Every field the screen shows has
/// to come out of the value.
struct PurchaseItem: Identifiable {
    let id: String
    let sku: String
    let qty: Int
    let total: Double
    let weight: Int
    let score: Int
    /// `"weight"` for inflatables (20% of the total), `"money"` for accessories (50%).
    let scoreKind: String
    let purchasedAt: Date?

    var isWeightScored: Bool { scoreKind.lowercased() == "weight" }
}

/// Reads the purchase ledger. Read-only: this node belongs to the backend, and the app must
/// never write it.
final class PurchaseHistoryViewModel: ObservableObject {
    @Published var items: [PurchaseItem] = []
    @Published var isLoading = true
    @Published var errorMessage: String?

    private lazy var dbRef: DatabaseReference = Database.database().reference()

    private var firebaseUID: String {
        UserDefaults.standard.string(forKey: "firebaseUID") ?? ""
    }

    /// Everything the summary card shows, computed once rather than three passes in the body.
    var totals: (spent: Double, points: Int, lines: Int) {
        items.reduce(into: (spent: 0.0, points: 0, lines: 0)) { running, item in
            running.spent += item.total
            running.points += item.score
            running.lines += 1
        }
    }

    /// Newest month first, each month's lines newest first. Lines with no date fall into a
    /// trailing group rather than being dropped — an old entry is still a purchase.
    var sections: [(title: String, items: [PurchaseItem])] {
        let calendar = Calendar.current
        var order: [String] = []
        var grouped: [String: [PurchaseItem]] = [:]

        for item in items {
            let title: String
            if let date = item.purchasedAt {
                title = Self.monthFormatter.string(from: calendar.startOfDay(for: date))
            } else {
                title = "Earlier"
            }
            if grouped[title] == nil { order.append(title) }
            grouped[title, default: []].append(item)
        }

        return order.map { ($0, grouped[$0] ?? []) }
    }

    private static let monthFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        return formatter
    }()

    func load() {
        guard !firebaseUID.isEmpty else {
            isLoading = false
            errorMessage = "Sign in to see your purchases."
            return
        }

        isLoading = true

        // `observeSingleEvent`, not `getData`: a denied read reaches `withCancel` with its real
        // reason, where `getData` would report it as the client being offline.
        dbRef.child("users").child(firebaseUID).child("transactions")
            .observeSingleEvent(of: .value, with: { [weak self] snapshot in
                guard let self = self else { return }

                var parsed: [PurchaseItem] = []
                for case let child as DataSnapshot in snapshot.children {
                    guard let value = child.value as? [String: Any] else { continue }
                    let seconds = Self.intFromAny(value["createdOn"]) ?? 0
                    parsed.append(PurchaseItem(id: child.key,
                                               sku: value["sku"] as? String ?? child.key,
                                               qty: Self.intFromAny(value["qty"]) ?? 1,
                                               total: Self.doubleFromAny(value["total"]) ?? 0,
                                               weight: Self.intFromAny(value["weight"]) ?? 0,
                                               score: Self.intFromAny(value["score"]) ?? 0,
                                               scoreKind: value["type_score"] as? String ?? "",
                                               purchasedAt: seconds > 0
                                                   ? Date(timeIntervalSince1970: TimeInterval(seconds))
                                                   : nil))
                }

                // Undated entries last: `nil` sorts after every real date.
                let sorted = parsed.sorted {
                    ($0.purchasedAt ?? .distantPast) > ($1.purchasedAt ?? .distantPast)
                }

                DispatchQueue.main.async {
                    self.items = sorted
                    self.isLoading = false
                    self.errorMessage = nil
                    print("✅ Purchase history loaded: \(sorted.count) lines")
                }
            }, withCancel: { [weak self] error in
                print("❌ Purchase history unavailable: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    self?.items = []
                    self?.isLoading = false
                    self?.errorMessage = "Your purchases could not be loaded right now."
                }
            })
    }

    /// Numbers arrive as Int, Double, NSNumber or String depending on the writer.
    private static func intFromAny(_ value: Any?) -> Int? {
        switch value {
        case let number as NSNumber: return number.intValue
        case let string as String: return Int(Double(string) ?? 0)
        default: return nil
        }
    }

    private static func doubleFromAny(_ value: Any?) -> Double? {
        switch value {
        case let number as NSNumber: return number.doubleValue
        case let string as String: return Double(string)
        default: return nil
        }
    }
}

/// The record behind the units grid: every product line SalesMaster has billed, with the EZ
/// Points it earned. Pushed from MyEZ rather than shown there — it is a reference, not a
/// daily errand.
struct PurchaseHistoryView: View {
    @StateObject private var viewModel = PurchaseHistoryViewModel()

    var body: some View {
        ZStack {
            SceneBackgroundView()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    if viewModel.isLoading {
                        ProgressView()
                            .padding(.top, 60)
                    } else if let message = viewModel.errorMessage {
                        emptyState(message)
                    } else if viewModel.items.isEmpty {
                        emptyState("No purchases yet. Anything you buy from EZ Inflatables shows up here the next morning.")
                    } else {
                        summaryCard

                        ForEach(viewModel.sections, id: \.title) { section in
                            VStack(alignment: .leading, spacing: 10) {
                                Text(section.title)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(AppColors.textSecondary)
                                    .textCase(.uppercase)
                                    .tracking(0.6)

                                ForEach(section.items) { item in
                                    PurchaseRow(item: item)
                                }
                            }
                        }
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, 100)
            }
            .padding(.horizontal, 20)
            .refreshable { viewModel.load() }
        }
        .navigationTitle("Purchase History")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { viewModel.load() }
    }

    private var summaryCard: some View {
        let totals = viewModel.totals
        return HStack(spacing: 0) {
            summaryColumn(title: "Lines", value: "\(totals.lines)")
            divider
            summaryColumn(title: "Spent", value: PurchaseRow.money(totals.spent))
            divider
            summaryColumn(title: "EZ Points", value: totals.points.formatted())
        }
        .padding(.vertical, 16)
        .sceneCard(cornerRadius: 20, fillColor: AppColors.surfacePrimary)
    }

    private var divider: some View {
        Rectangle()
            .fill(AppColors.borderSubtle)
            .frame(width: 1, height: 34)
    }

    private func summaryColumn(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 18, weight: .heavy))
                .foregroundColor(AppColors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(AppColors.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func emptyState(_ message: String) -> some View {
        Text(message)
            .font(.system(size: 15, weight: .medium))
            .foregroundColor(AppColors.textSecondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 10)
            .padding(.top, 60)
    }
}

private struct PurchaseRow: View {
    let item: PurchaseItem

    /// Whole dollars: SalesMaster totals are whole numbers and the cents are noise on a list.
    static func money(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        formatter.maximumFractionDigits = value == value.rounded() ? 0 : 2
        return formatter.string(from: NSNumber(value: value)) ?? "$\(Int(value))"
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, yyyy"
        return formatter
    }()

    private var subtitle: String {
        var parts: [String] = []
        if let date = item.purchasedAt { parts.append(Self.dayFormatter.string(from: date)) }
        if item.qty > 1 { parts.append("Qty \(item.qty)") }
        if item.weight > 0 { parts.append("\(item.weight.formatted()) lbs") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                // The SKU stands in for a product name: Firebase carries no readable name for
                // a line yet. Swap this for the name when it does.
                Text(item.sku)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(AppColors.textPrimary)
                    .lineLimit(1)

                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(AppColors.textSecondary)
                }
            }

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 4) {
                Text(Self.money(item.total))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(AppColors.textPrimary)

                if item.score > 0 {
                    Text("+\(item.score.formatted()) pts")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(item.isWeightScored ? AppColors.accentBlueText : AppColors.textSecondary)
                }
            }
        }
        .padding(14)
        .sceneCard(cornerRadius: 18, fillColor: AppColors.surfacePrimary)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.sku), \(Self.money(item.total))"
                            + (item.qty > 1 ? ", quantity \(item.qty)" : "")
                            + (item.score > 0 ? ", earned \(item.score) points" : "")
                            + (item.purchasedAt.map { ", \(Self.dayFormatter.string(from: $0))" } ?? ""))
    }
}
