import Foundation
import FirebaseDatabase
import UIKit

// Records finished games for the signed-in user. Guests (who skipped sign-in) can play,
// but nothing is saved for them.
final class MiniGameViewModel: ObservableObject {
    static let gameTitle = "Weekend Warrior"
    static let gameKey = "minigame"
    // Every 10 coins earn 1 EZ Point. A game's score is its coins, 1:1.
    // Keep in sync with COINS_PER_EZ_POINT in minigame.html.
    static let coinsPerEZPoint = 10
    // The most EZ Points a player can earn from the game in one day. Keep in sync with
    // DAILY_EZ_POINT_CAP in minigame.html.
    static let dailyEZPointCap = 100

    @Published var errorMessage: String?
    // Today's standing, for the Game tab's landing screen. Read-only; nil until loaded.
    @Published var summary: Summary?
    // EZ Points for the last finished game, sent back to the results card. A new id per game.
    @Published var award: GameAward?

    struct GameAward: Equatable {
        let id = UUID()
        let ezPoints: Int
        // EZ Points earned from the game today including this one, never above dailyEZPointCap
        let dayTotal: Int
        // Coins banked toward the next EZ Point, so the card can show how many are left
        let carryCoins: Int
        let signedIn: Bool
    }

    private lazy var dbRef: DatabaseReference = Database.database().reference()

    private var firebaseUID: String {
        UserDefaults.standard.string(forKey: "firebaseUID") ?? ""
    }

    private var isSignedIn: Bool {
        UserSession.shared.load() != nil && !firebaseUID.isEmpty
    }

    // MARK: - Messages from the game

    func handle(message: [String: Any]) {
        guard let type = message["type"] as? String else { return }
        switch type {
        case "gameOver":
            let score = intFromAny(message["score"])
            let level = intFromAny(message["level"])
            recordGame(score: score, level: level)
        case "haptic":
            playHaptic(message["style"] as? String ?? "light")
        default:
            break
        }
    }

    // MARK: - Haptics

    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let heavyImpact = UIImpactFeedbackGenerator(style: .heavy)
    private let notification = UINotificationFeedbackGenerator()

    private func playHaptic(_ style: String) {
        switch style {
        case "medium": mediumImpact.impactOccurred()
        case "heavy": heavyImpact.impactOccurred()
        case "success": notification.notificationOccurred(.success)
        case "error": notification.notificationOccurred(.error)
        default:
            lightImpact.impactOccurred()
            lightImpact.prepare()
        }
    }

    // MARK: - Firebase

    // What every game so far is worth, replayed in play order.
    struct Ledger: Equatable {
        let ezPoints: Int    // EZ Points earned in total
        let earnedToday: Int // of those, the ones earned today
        let carryCoins: Int  // coins banked toward the next EZ Point
        // EZ Points per 'yyyy-MM-dd', so a caller can total any period without replaying again
        let earnedByDay: [String: Int]
    }

    // Coins are never rounded away: a game's leftover coins stay banked and count toward the next
    // EZ Point, on this day or any later one. Only the daily cap drops coins — once a day is maxed
    // out, the rest of that day's coins are spent. Keep in sync with ledgerFor in minigame.html.
    static func ledger(for games: [(score: Int, playedAt: Int)], today: String) -> Ledger {
        var carry = 0, total = 0
        var earnedByDay: [String: Int] = [:]
        for game in games.sorted(by: { $0.playedAt < $1.playedAt }) {
            let day = dayKey(for: game.playedAt)
            let earnedThisDay = earnedByDay[day] ?? 0
            let available = carry + max(0, game.score)
            let earned = min(dailyEZPointCap - earnedThisDay, available / coinsPerEZPoint)
            earnedByDay[day] = earnedThisDay + earned
            carry = earnedThisDay + earned >= dailyEZPointCap ? 0 : available - earned * coinsPerEZPoint
            total += earned
        }
        return Ledger(ezPoints: total, earnedToday: earnedByDay[today] ?? 0, carryCoins: carry,
                      earnedByDay: earnedByDay)
    }

    struct Summary: Equatable {
        let earnedToday: Int
        let earnedThisMonth: Int
        let lifetimeEZPoints: Int
        let bestScore: Int
        let gamesPlayed: Int

        var remainingToday: Int { max(0, MiniGameViewModel.dailyEZPointCap - earnedToday) }

        static let empty = Summary(earnedToday: 0, earnedThisMonth: 0, lifetimeEZPoints: 0,
                                   bestScore: 0, gamesPlayed: 0)
    }

    /// Replays the saved games through the same ledger the results card uses, without
    /// writing anything. Guests get zeroes rather than a Firebase read they cannot make.
    func loadSummary() {
        guard isSignedIn else {
            summary = .empty
            return
        }
        dbRef.child("users").child(firebaseUID).child("gameScores").child(Self.gameKey)
            .observeSingleEvent(of: .value, with: { [weak self] snapshot in
                guard let self = self else { return }
                let today = Self.dayKey(for: Int(Date().timeIntervalSince1970))
                let games = self.playedGames(in: snapshot.value as? [String: Any] ?? [:])
                // Today comes from the ledger, not from what was credited: it is what drives the
                // daily cap, so it has to agree with the rule the next game will be awarded by.
                let ledger = Self.ledger(for: games, today: today)
                self.loadAwardedPoints(monthPrefix: String(today.prefix(7))) { [weak self] month, lifetime in
                    let summary = Summary(earnedToday: ledger.earnedToday,
                                          earnedThisMonth: month,
                                          lifetimeEZPoints: lifetime,
                                          bestScore: games.map(\.score).max() ?? 0,
                                          gamesPlayed: games.count)
                    DispatchQueue.main.async { self?.summary = summary }
                }
            }) { error in
                print("⚠️ Game summary unavailable: \(error.localizedDescription)")
            }
    }

    /// Month and all-time totals come from `pointTransactions` — what the game actually
    /// credited — rather than from a replay of the saved games.
    ///
    /// A replay values every past game at today's rate. Games played before the rate changed
    /// from 15 to 10 coins per EZ Point were awarded at 15, and those transactions do not move,
    /// so a replay would claim more points than the player was ever given.
    private func loadAwardedPoints(monthPrefix: String,
                                   completion: @escaping (_ month: Int, _ lifetime: Int) -> Void) {
        dbRef.child("users").child(firebaseUID).child("pointTransactions")
            .observeSingleEvent(of: .value, with: { [weak self] snapshot in
                guard let self = self else { return completion(0, 0) }
                var month = 0, lifetime = 0
                for case let child as DataSnapshot in snapshot.children {
                    guard let entry = child.value as? [String: Any],
                          entry["type"] as? String == Self.gameKey else { continue }
                    let points = self.intFromAny(entry["score"])
                    lifetime += points
                    let doneDate = self.intFromAny(entry["doneDate"])
                    if doneDate > 0, Self.dayKey(for: doneDate).hasPrefix(monthPrefix) {
                        month += points
                    }
                }
                completion(month, lifetime)
            }) { error in
                print("⚠️ Awarded points unavailable: \(error.localizedDescription)")
                completion(0, 0)
            }
    }

    // 'yyyy-MM-dd' in device time, the day the cap resets on
    static func dayKey(for timestamp: Int) -> String {
        dayFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(timestamp)))
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    // users/{uid}/gameScores/{gameKey}/{autoId} = { score, level, playedAt }
    private func recordGame(score: Int, level: Int) {
        guard isSignedIn else {
            print("⚠️ Game finished as a guest; score not saved")
            award = GameAward(ezPoints: 0, dayTotal: 0, carryCoins: 0, signedIn: false)
            return
        }
        let scoresRef = dbRef.child("users").child(firebaseUID).child("gameScores").child(Self.gameKey)

        // Read every earlier game before saving, so the new game isn't counted against itself
        scoresRef.observeSingleEvent(of: .value, with: { [weak self] snapshot in
            guard let self = self else { return }
            let playedAt = Int(Date().timeIntervalSince1970)
            let today = Self.dayKey(for: playedAt)
            let earlier = self.playedGames(in: snapshot.value as? [String: Any] ?? [:])
            let before = Self.ledger(for: earlier, today: today)
            let after = Self.ledger(for: earlier + [(score: score, playedAt: playedAt)], today: today)
            let entry: [String: Any] = [
                "score": score,
                "level": level,
                "playedAt": playedAt
            ]
            let gameRef = scoresRef.childByAutoId()
            gameRef.setValue(entry) { [weak self] error, _ in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    if let error = error {
                        print("❌ Failed to save game score: \(error.localizedDescription)")
                        self.errorMessage = "Couldn't save your score."
                        self.award = GameAward(ezPoints: 0, dayTotal: before.earnedToday,
                                               carryCoins: before.carryCoins, signedIn: true)
                        return
                    }
                    let ezPoints = after.ezPoints - before.ezPoints
                    print("✅ Saved game score \(score) (level \(level), \(after.carryCoins) coins banked)")
                    self.award = GameAward(ezPoints: ezPoints, dayTotal: after.earnedToday,
                                           carryCoins: after.carryCoins, signedIn: true)
                    self.awardPoints(ezPoints, score: score, gameID: gameRef.key ?? UUID().uuidString)
                }
            }
        }) { [weak self] error in
            print("❌ Failed to read game scores: \(error.localizedDescription)")
            DispatchQueue.main.async {
                self?.errorMessage = "Couldn't save your score."
                self?.award = GameAward(ezPoints: 0, dayTotal: 0, carryCoins: 0, signedIn: true)
            }
        }
    }

    // Every saved game as (score, playedAt), the input the ledger replays
    private func playedGames(in games: [String: Any]) -> [(score: Int, playedAt: Int)] {
        games.values.compactMap { value in
            guard let dict = value as? [String: Any] else { return nil }
            return (score: intFromAny(dict["score"]), playedAt: intFromAny(dict["playedAt"]))
        }
    }

    // Records the EZ Points: a pointTransactions entry plus the monthly leaderboard, the same
    // records DealsView writes for a points deal.
    private func awardPoints(_ ezPoints: Int, score: Int, gameID: String) {
        guard ezPoints > 0 else { return }

        let transaction: [String: Any] = [
            "doneDate": Date().timeIntervalSince1970,
            "score": ezPoints,
            "type": Self.gameKey
        ]
        dbRef.child("users").child(firebaseUID).child("pointTransactions").child("game_\(gameID)")
            .setValue(transaction) { [weak self] error, _ in
                guard let self = self else { return }
                if let error = error {
                    print("❌ Failed to award game points: \(error.localizedDescription)")
                    DispatchQueue.main.async { self.errorMessage = "Couldn't add your EZ Points." }
                    return
                }

                let monthKey = LeaderboardDisplay.currentMonthKey
                self.dbRef.child("leaderboards").child(monthKey).child(self.firebaseUID).child("score")
                    .setValue(ServerValue.increment(NSNumber(value: ezPoints)))

                // Same as DealsView: the increment alone leaves the row nameless.
                LeaderboardDisplay.sync(uid: self.firebaseUID, db: self.dbRef)
                print("✅ Awarded \(ezPoints) EZ Points for game score \(score) (cap \(Self.dailyEZPointCap)/day)")
            }
    }

    private func intFromAny(_ value: Any?) -> Int {
        switch value {
        case let int as Int: return int
        case let double as Double: return Int(double)
        case let number as NSNumber: return number.intValue
        case let string as String: return Int(string) ?? 0
        default: return 0
        }
    }
}
