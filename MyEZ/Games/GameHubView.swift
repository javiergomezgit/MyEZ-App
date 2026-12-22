import SwiftUI

// The Game tab. It is a landing screen, not the game itself: the game stays a
// .fullScreenCover so it can cover the custom tab bar and so its own close button
// still has something to dismiss.
struct GameHubView: View {
    @StateObject private var viewModel = MiniGameViewModel()
    @State private var showingGame = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                header
                todayCard
                monthCard
                allTimeCard
                howItWorks
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 95) // clears the 75pt custom tab bar
        }
        .background { SceneBackgroundView() }
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $showingGame, onDismiss: viewModel.loadSummary) {
            MiniGameView()
        }
        .task { viewModel.loadSummary() }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(spacing: 14) {
            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 34, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 76, height: 76)
                .background(
                    Circle().fill(LinearGradient(colors: [AppColors.buttonRedStart, AppColors.buttonRedEnd],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                )
                .highContrastEdge(Circle())

            Text(MiniGameViewModel.gameTitle)
                .font(.system(size: 26, weight: .bold))
                .foregroundColor(AppColors.textPrimary)

            Text("Ride the slide, collect coins, turn them into EZ Points.")
                .font(.system(size: 15, weight: .regular))
                .foregroundColor(AppColors.textSecondary)
                .multilineTextAlignment(.center)

            Button {
                showingGame = true
            } label: {
                Text("Play")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 180, height: 48)
                    .background(
                        Capsule().fill(LinearGradient(colors: [AppColors.buttonRedStart, AppColors.buttonRedEnd],
                                                      startPoint: .leading, endPoint: .trailing))
                    )
                    .highContrastEdge(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
        .sceneCard()
    }

    private var todayCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Today")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(AppColors.textMuted)

            if let summary = viewModel.summary {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(summary.earnedToday)")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundColor(AppColors.textPrimary)
                    Text("of \(MiniGameViewModel.dailyEZPointCap) EZ Points")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(AppColors.textSecondary)
                }

                ProgressView(value: Double(summary.earnedToday),
                             total: Double(MiniGameViewModel.dailyEZPointCap))
                    .tint(AppColors.accentRed)

                Text(summary.remainingToday > 0
                     ? "\(summary.remainingToday) left before today's cap."
                     : "Daily cap reached — it resets tomorrow.")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundColor(AppColors.textSecondary)
            } else {
                Text("Loading…")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundColor(AppColors.textMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .sceneCard()
    }

    private var monthCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(monthName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(AppColors.textMuted)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(viewModel.summary?.earnedThisMonth ?? 0)")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(AppColors.textPrimary)
                Text("EZ Points from the game")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundColor(AppColors.textSecondary)
            }

            Text("Counts toward this month's leaderboard.")
                .font(.system(size: 13, weight: .regular))
                .foregroundColor(AppColors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .sceneCard()
    }

    private var allTimeCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("All time")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(AppColors.textMuted)

            HStack(spacing: 0) {
                statColumn("EZ Points", viewModel.summary?.lifetimeEZPoints ?? 0)
                divider
                statColumn("Best score", viewModel.summary?.bestScore ?? 0)
                divider
                statColumn("Games", viewModel.summary?.gamesPlayed ?? 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .sceneCard()
    }

    private func statColumn(_ label: String, _ value: Int) -> some View {
        VStack(spacing: 4) {
            Text("\(value)")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(AppColors.textPrimary)
            Text(label)
                .font(.system(size: 12, weight: .regular))
                .foregroundColor(AppColors.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var divider: some View {
        Rectangle()
            .fill(AppColors.borderSubtle)
            .frame(width: 1, height: 32)
    }

    private var monthName: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM"
        return formatter.string(from: Date())
    }

    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How it works")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(AppColors.textMuted)

            Text("Every \(MiniGameViewModel.coinsPerEZPoint) coins you collect earn 1 EZ Point, up to \(MiniGameViewModel.dailyEZPointCap) EZ Points a day. Points you earn here count toward the monthly leaderboard.")
                .font(.system(size: 14, weight: .regular))
                .foregroundColor(AppColors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .sceneCard()
    }
}

#Preview {
    GameHubView()
}
