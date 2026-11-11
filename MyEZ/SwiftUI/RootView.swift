import SwiftUI

struct RootView: View {
    @ObservedObject var appState: AppState
    @StateObject private var update = AppUpdateViewModel()
    @AppStorage("didCompleteWalkthrough") private var didCompleteWalkthrough = false
    
    var body: some View {
        Group {
            if update.updateRequired {
                // Sits above everything, signed in or not: an out-of-date build goes no further.
                ForcedUpdateView(message: update.message, storeURL: update.storeURL)
            } else if appState.isAuthenticated {
                RootTabView(appState: appState)
            } else if !didCompleteWalkthrough {
                WalkthroughView {
                    didCompleteWalkthrough = true
                }
            } else {
                AuthFlowView(appState: appState)
            }
        }
        .onAppear { update.start() }
    }
}
