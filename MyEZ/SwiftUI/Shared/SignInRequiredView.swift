import SwiftUI

/// Shown in place of a tab that needs a real Firebase session when the viewer is a guest.
///
/// Guests arrive here through the Skip buttons, which set `AppState.isAuthenticated` without
/// creating any session. Every Firebase-backed screen fails for them, so this replaces a raw
/// "Permission Denied" with something that says what is missing and offers a way out.
struct SignInRequiredView: View {
    /// Named in the sentence, e.g. "your deals" -> "Sign in to see your deals."
    let feature: String
    let onSignIn: () -> Void

    var body: some View {
        ZStack {
            AppColors.backgroundBottom.ignoresSafeArea()

            VStack(spacing: 20) {
                Image(systemName: "lock")
                    .font(.system(size: 34, weight: .regular))
                    .foregroundColor(AppColors.logoTint)

                VStack(spacing: 8) {
                    Text("Sign in to see \(feature)")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(AppColors.textPrimary)
                        .multilineTextAlignment(.center)

                    Text("You're browsing as a guest. Create an account or sign in to unlock this.")
                        .font(.system(size: 14, weight: .regular))
                        .foregroundColor(AppColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button(action: onSignIn) {
                    Text("Sign In")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(
                            LinearGradient(
                                colors: [AppColors.buttonBlueStart, AppColors.buttonBlueEnd],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .clipShape(Capsule())
                        .highContrastEdge(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(26)
            .sceneCard()
            .padding(.horizontal, 28)
            .padding(.bottom, 100) // clears the 75pt custom tab bar
        }
        // Contact needs no Firebase session, so it stays reachable for guests.
        .overlay(alignment: .bottomTrailing) {
            ContactFloatingButton()
                .padding(.trailing, 20)
                .padding(.bottom, 95) // clears the 75pt custom tab bar
        }
    }
}
