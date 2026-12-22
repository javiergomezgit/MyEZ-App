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
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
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

                if summary.carryCoins > 0 {
                    Text("\(summary.carryCoins) coins banked toward your next point.")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundColor(AppColors.textSecondary)
                }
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

    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How it works")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(AppColors.textMuted)

            Text("Every \(MiniGameViewModel.coinsPerEZPoint) coins earn 1 EZ Point. Coins left over stay banked for your next game, and quitting a run still banks it.")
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
