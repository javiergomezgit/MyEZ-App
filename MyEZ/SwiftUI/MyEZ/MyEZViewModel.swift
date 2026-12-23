import Foundation
import FirebaseDatabase
import UIKit

/// Where a unit sits in the purchase pipeline, as SalesMaster records it.
///
/// Keys and order come from the backend spec; the fill is step ÷ 5. A key not listed here
/// parses as `nil` and renders "Status unavailable" rather than a wrong bar.
///
/// `complete` means shipped or picked up. SalesMaster does not record delivery, so the app
/// must not claim a unit was delivered — only that it left.
enum OrderStage: String, CaseIterable {
    case notShipped = "not_shipped"
    case inProgress = "in_progress"
    case readyForShipment = "ready_for_shipment"
    case inTransit = "in_transit"
    case complete = "complete"

    var label: String {
        switch self {
        case .notShipped: return "Not Shipped"
        case .inProgress: return "In Progress"
        case .readyForShipment: return "Ready for Shipment"
        case .inTransit: return "In Transit"
        case .complete: return "Complete"
        }
    }

    /// Position in the pipeline, 0...1 — the fill of the small bar under a unit.
    /// This measures progress through the stages, never money.
    var progress: Double {
        guard let index = Self.allCases.firstIndex(of: self) else { return 0 }
        return Double(index + 1) / Double(Self.allCases.count)
    }

    /// The end of the pipeline. Not the same as delivered, which SalesMaster never knows.
    var isFinished: Bool { self == .complete }
}

final class MyEZViewModel: ObservableObject {
    /// One line of an order, matched to a unit card by `sku`.
    struct OrderLine: Identifiable {
        let id: String
        let sku: String
        let qty: Int
        let stage: OrderStage?
        let etaAt: Date?
    }

    /// An order the customer still owes money on.
    ///
    /// The bar on this is **money**: how much of the order has been paid. It is deliberately
    /// unrelated to the stage bars on the units — an order can be paid in full and still be
    /// weeks from shipping, and a unit can be delivered while its order carries a balance.
    struct OrderDisplayItem: Identifiable {
        let id: String
        let orderNumber: String
        let total: Double
        let amountPaid: Double
        let balanceDue: Double
        let currency: String
        let etaAt: Date?
        let lines: [OrderLine]

        /// `amountPaid ÷ total`, clamped. Read rather than derived from `balanceDue` so a
        /// credit or refund can't make the bar disagree with the balance shown beside it.
        var paidProgress: Double {
            guard total > 0 else { return 0 }
            return min(1, max(0, amountPaid / total))
        }
    }

    /// What one unit card shows beneath its quantity.
    struct UnitStatus {
        let stage: OrderStage?
        let etaAt: Date?

        /// "Complete", "Coming Jan 14", else the stage's own label. Never "Delivered" —
        /// SalesMaster records shipment, not receipt.
        var text: String {
            guard let stage = stage else { return "Status unavailable" }
            if stage.isFinished { return stage.label }
            if let eta = etaAt { return "Coming \(Self.dayFormatter.string(from: eta))" }
            return stage.label
        }

        var progress: Double { stage?.progress ?? 0 }

        private static let dayFormatter: DateFormatter = {
            let formatter = DateFormatter()
            formatter.dateFormat = "MMM d"
            return formatter
        }()
    }

    struct UnitDisplayItem: Identifiable {
        let id = UUID()
        let sku: String
        let qty: Int
        var imageURL: URL?
    }

    struct TopUserDisplay: Identifiable {
        let id = UUID()
        let place: Int
        let scoreText: String
        let displayText: String
        let medal: String
    }

    @Published var displayUnits: [UnitDisplayItem] = []
    @Published var isAuthenticated: Bool = false
    @Published var categoryName: String = userInformation.typeUser
    @Published var categoryImageName: String = userInformation.typeUser
    @Published var ownedUnitsText: String = "You own \(userInformation.weight) Pounds of inflatable"
    @Published var topUsers: [TopUserDisplay] = []
    @Published var monthlyPlace: Int = 0
    @Published var monthlyScore: Int = 0
    @Published var isLoadingLeaderboard: Bool = true
    @Published var ownedWeight: Int = 0
    @Published var manualLink: String = ""
    @Published var unitLink: String = ""
    @Published var selectedUnit: UnitDisplayItem?
    @Published var showingDownload = false
    /// Orders with a balance outstanding, newest first.
    @Published var openOrders: [OrderDisplayItem] = []
    /// Stage per SKU, for the chip on a unit card. Keyed by SKU because that is what the
    /// units grid has — a SKU on more than one order takes the least advanced stage, since
    /// that is the one the customer is still waiting on.
    @Published var unitStatuses: [String: UnitStatus] = [:]

    private lazy var dbRef: DatabaseReference = Database.database().reference()

    private var firebaseUID: String {
        UserDefaults.standard.string(forKey: "firebaseUID") ?? ""
    }

    func load() {
        syncAuthenticationState()
        loadUnitsFromFirebase()
        loadInfoHeader()
        loadTopUsers()
        loadOrders()
    }

    func refreshAll() {
        syncAuthenticationState()
        loadUnitsFromFirebase()
        loadInfoHeader()
        loadTopUsers()
        loadOrders()
    }

    func select(unit: UnitDisplayItem) {
        selectedUnit = unit
        fetchLinks(for: unit)
    }

    private func loadUnitsFromFirebase() {
        guard isAuthenticated, !firebaseUID.isEmpty else {
            displayUnits = []
            print("⚠️ MyEZ units fetch skipped: user is not signed in")
            return
        }

        dbRef.child("users").child(firebaseUID).child("units").getData { [weak self] error, snapshot in
            guard let self = self else { return }
            if let error = error {
                DispatchQueue.main.async { self.displayUnits = [] }
                print("❌ Failed to fetch units: \(error.localizedDescription)")
                return
            }
            guard let snapshot = snapshot, snapshot.exists(),
                  let dict = snapshot.value as? [String: Any] else {
                DispatchQueue.main.async { self.displayUnits = [] }
                return
            }

            var units: [UnitDisplayItem] = dict.compactMap { sku, rawQty in
                guard sku != "SKU" else { return nil }
                let qty = Self.intFromAny(rawQty) ?? 1
                return UnitDisplayItem(sku: sku, qty: qty)
            }.sorted { $0.sku < $1.sku }

            DispatchQueue.main.async { self.displayUnits = units }

            self.dbRef.child("product_images").getData { [weak self] _, imgSnapshot in
                guard let self = self,
                      let imgDict = imgSnapshot?.value as? [String: Any] else { return }
                for i in units.indices {
                    if let urlString = imgDict[units[i].sku] as? String {
                        units[i].imageURL = URL(string: urlString)
                    }
                }
                DispatchQueue.main.async { self.displayUnits = units }
            }
        }
    }

    private func syncAuthenticationState() {
        let uid = firebaseUID
        isAuthenticated = UserSession.shared.load() != nil && !uid.isEmpty
    }

    private func loadInfoHeader() {
        guard !firebaseUID.isEmpty else { return }
        dbRef.child("users").child(firebaseUID).getData { [weak self] _, snapshot in
            guard let self = self,
                  let dict = snapshot?.value as? [String: Any] else { return }
            let weight = Self.intFromAny(dict["owned_weight"] as Any) ?? userInformation.weight
            userInformation.weight = weight
            userInformation.typeUser = checkTypeUser(weightUnits: weight)
            let resolvedType = userInformation.typeUser.isEmpty ? "minimumweight" : userInformation.typeUser
            DispatchQueue.main.async {
                self.categoryName = resolvedType.uppercased()
                self.categoryImageName = resolvedType
                self.ownedUnitsText = "You own \(weight) Pounds of inflatable"
                self.ownedWeight = weight
            }
        }
    }

    private func loadTopUsers() {
        isLoadingLeaderboard = true
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM"
        let monthKey = formatter.string(from: Date())
        let uid = firebaseUID

        dbRef.child("leaderboards").child(monthKey).getData { [weak self] _, snapshot in
            guard let self = self else { return }
            guard let snapshot = snapshot,
                  let entries = snapshot.value as? [String: Any] else {
                DispatchQueue.main.async {
                    self.topUsers = []
                    self.monthlyPlace = 0
                    self.isLoadingLeaderboard = false
                }
                return
            }

            let scored: [(uid: String, score: Int, display: String)] = entries.compactMap { entryUID, value in
                guard let dict = value as? [String: Any],
                      let score = Self.intFromAny(dict["score"] as Any) else { return nil }
                let display = dict["display"] as? String ?? "—"
                return (entryUID, score, display)
            }.sorted { $0.score > $1.score }

            let numberFormatter = NumberFormatter()
            numberFormatter.numberStyle = .decimal

            let top5 = scored.prefix(5)
            let topDisplays: [TopUserDisplay] = top5.enumerated().map { index, entry in
                let formattedScore = numberFormatter.string(from: NSNumber(value: entry.score)) ?? "\(entry.score)"
                return TopUserDisplay(
                    place: index + 1,
                    scoreText: "\(formattedScore) pts",
                    displayText: entry.display,
                    medal: Self.medal(for: index)
                )
            }

            let currentIndex = scored.firstIndex { $0.uid == uid }
            let currentPlace = currentIndex.map { $0 + 1 } ?? 0
            let currentScore = currentIndex.map { scored[$0].score } ?? 0

            DispatchQueue.main.async {
                self.topUsers = topDisplays
                self.monthlyPlace = currentPlace
                self.monthlyScore = currentScore
                self.isLoadingLeaderboard = false
            }
        }
    }

    private static func medal(for index: Int) -> String {
        switch index {
        case 0: return "🥇"
        case 1: return "🥈"
        case 2: return "🥉"
        default: return "⭐️"
        }
    }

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

    private func fetchLinks(for unit: UnitDisplayItem) {
        manualLink = ""
        unitLink = ""
        dbRef.child("general_urls").getData { [weak self] _, snapshot in
            self?.manualLink = (snapshot?.value as? NSDictionary)?["manual_url"] as? String ?? ""
        }
        dbRef.child("unitsLink").getData { [weak self] _, snapshot in
            guard let self = self else { return }
            self.unitLink = (snapshot?.value as? NSDictionary)?[unit.sku] as? String ?? ""
            DispatchQueue.main.async { self.showingDownload = true }
        }
    }

    /// Reads `orders/{uid}`. Shape is specified in `ORDERS-SCHEMA.md`; nothing writes it yet,
    /// so in practice this finds nothing and both displays stay hidden.
    private func loadOrders() {
        guard isAuthenticated, !firebaseUID.isEmpty else {
            openOrders = []
            unitStatuses = [:]
            return
        }

        // `observeSingleEvent`, not `getData`: `getData` fails outright when the client has not
        // finished connecting, and reports it as "client offline" even when the real cause is a
        // rejected read. That is exactly what it did here. This form waits for the connection
        // and sends a denied read to `withCancel` with the true reason.
        dbRef.child("orders").child(firebaseUID).observeSingleEvent(of: .value, with: { [weak self] snapshot in
            guard let self = self else { return }
            guard snapshot.exists(), let raw = snapshot.value as? [String: Any] else {
                // The new node doesn't exist yet. `users/{uid}/orders` already carries
                // balances nightly, so fall back to it for the payment bars; it has no
                // lines, so unit stages stay empty until the new node ships.
                self.loadLegacyOrders()
                return
            }

            var orders: [(order: OrderDisplayItem, placedAt: Int)] = []
            var statuses: [String: UnitStatus] = [:]

            for (orderId, value) in raw {
                guard let dict = value as? [String: Any] else { continue }
                // A cancelled order is neither owed nor coming, so it informs neither display.
                let status = (dict["status"] as? String ?? "open").lowercased()
                guard status != "cancelled" else { continue }

                let total = Self.doubleFromAny(dict["total"]) ?? 0
                let paid = Self.doubleFromAny(dict["amountPaid"]) ?? 0
                let balance = Self.doubleFromAny(dict["balanceDue"]) ?? max(0, total - paid)
                let orderEta = Self.dateFromAny(dict["etaAt"])

                let rawLines = dict["lines"] as? [String: Any] ?? [:]
                let lines: [OrderLine] = rawLines.compactMap { lineId, lineValue in
                    guard let line = lineValue as? [String: Any],
                          let sku = line["sku"] as? String else { return nil }
                    // A line's own date wins; two lines on one order can ship apart.
                    let eta = Self.dateFromAny(line["etaAt"]) ?? orderEta
                    let stage = (line["stage"] as? String).flatMap(OrderStage.init(rawValue:))

                    // Least advanced stage wins: it is what the customer is still waiting on.
                    let candidate = UnitStatus(stage: stage, etaAt: eta)
                    if let existing = statuses[sku], existing.progress <= candidate.progress {
                        // keep the existing, less advanced one
                    } else {
                        statuses[sku] = candidate
                    }

                    return OrderLine(id: lineId,
                                     sku: sku,
                                     qty: Self.intFromAny(line["qty"] ?? 1) ?? 1,
                                     stage: stage,
                                     etaAt: eta)
                }.sorted { $0.sku < $1.sku }

                // Only unpaid orders get a bar; a settled order has nothing to chase.
                guard balance > 0.009 else { continue }

                orders.append((OrderDisplayItem(id: orderId,
                                                orderNumber: dict["orderNumber"] as? String ?? orderId,
                                                total: total,
                                                amountPaid: paid,
                                                balanceDue: balance,
                                                currency: dict["currency"] as? String ?? "USD",
                                                etaAt: orderEta,
                                                lines: lines),
                               Self.intFromAny(dict["placedAt"] ?? 0) ?? 0))
            }

            let sorted = orders.sorted { $0.placedAt > $1.placedAt }.map(\.order)
            DispatchQueue.main.async {
                self.openOrders = sorted
                self.unitStatuses = statuses
                print("✅ Orders loaded: \(sorted.count) unpaid of \(raw.count)")
            }
        }, withCancel: { [weak self] error in
            // A denied or failed read is not the same as no orders: the older node may still
            // be readable, so try it rather than showing nothing.
            print("⚠️ Orders unavailable: \(error.localizedDescription)")
            self?.loadLegacyOrders()
        })
    }

    /// `users/{uid}/orders/{orderNo}` = `{createdOn, status, total, paid, balance, updatedAt}`.
    ///
    /// The older node the nightly job already writes. Payment bars only — it carries no line
    /// items, so it can say nothing about stages. Delete this once the backend ships
    /// `orders/{uid}` and has backfilled it.
    private func loadLegacyOrders() {
        dbRef.child("users").child(firebaseUID).child("orders").observeSingleEvent(of: .value, with: { [weak self] snapshot in
            guard let self = self else { return }
            guard snapshot.exists(), let raw = snapshot.value as? [String: Any] else {
                print("⚠️ No legacy orders at users/\(self.firebaseUID)/orders")
                DispatchQueue.main.async {
                    self.openOrders = []
                    self.unitStatuses = [:]
                }
                return
            }

            var orders: [(order: OrderDisplayItem, placedAt: Int)] = []
            for (orderNo, value) in raw {
                guard let dict = value as? [String: Any] else { continue }
                let total = Self.doubleFromAny(dict["total"]) ?? 0
                let paid = Self.doubleFromAny(dict["paid"]) ?? 0
                let balance = Self.doubleFromAny(dict["balance"]) ?? max(0, total - paid)
                guard balance > 0.009 else { continue }

                orders.append((OrderDisplayItem(id: orderNo,
                                                orderNumber: orderNo,
                                                total: total,
                                                amountPaid: paid,
                                                balanceDue: balance,
                                                currency: "USD",
                                                etaAt: nil,
                                                lines: []),
                               Self.intFromAny(dict["createdOn"] ?? 0) ?? 0))
            }

            let sorted = orders.sorted { $0.placedAt > $1.placedAt }.map(\.order)
            DispatchQueue.main.async {
                self.openOrders = sorted
                self.unitStatuses = [:]
                print("✅ Orders loaded from the legacy node: \(sorted.count) unpaid of \(raw.count)")
            }
        }, withCancel: { [weak self] error in
            print("⚠️ Legacy orders unavailable: \(error.localizedDescription)")
            DispatchQueue.main.async {
                self?.openOrders = []
                self?.unitStatuses = [:]
            }
        })
    }

    /// Money arrives as Double, Int, NSNumber or String depending on the writer.
    private static func doubleFromAny(_ value: Any?) -> Double? {
        switch value {
        case let number as NSNumber: return number.doubleValue
        case let text as String: return Double(text)
        default: return nil
        }
    }

    /// Epoch seconds. Zero and negatives mean "unknown", not 1970.
    private static func dateFromAny(_ value: Any?) -> Date? {
        guard let seconds = doubleFromAny(value), seconds > 0 else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    private static func intFromAny(_ value: Any) -> Int? {
        if let i = value as? Int { return i }
        if let d = value as? Double { return Int(d) }
        if let s = value as? String { return Int(s) }
        return nil
    }
}
