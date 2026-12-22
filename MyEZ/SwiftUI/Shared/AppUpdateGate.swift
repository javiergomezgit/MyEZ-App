import SwiftUI
import FirebaseDatabase

/// Blocks the app when the installed build is older than the minimum version published in Firebase.
///
/// The gate is driven by `appConfig/ios/minimumVersion`. Raise that value after a release and every
/// device still on an older build is stopped at the update screen on its next launch — or straight
/// away, since the node is observed live rather than read once.
///
/// It fails open on purpose: a missing node, an unreadable value, a permission error or no network
/// all leave the app usable. The cost of a false block (an unusable app that only a new release can
/// unstick) is far higher than the cost of a missed one.
final class AppUpdateViewModel: ObservableObject {
    @Published var updateRequired = false
    @Published var message: String?
    @Published var storeURL: URL?

    private lazy var dbRef: DatabaseReference = Database.database().reference()
    private var handle: DatabaseHandle?

    /// The running build's `CFBundleShortVersionString`, e.g. "1.0.6".
    static var installedVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    func start() {
        guard handle == nil else { return }
        let ref = dbRef.child("appConfig").child("ios")
        handle = ref.observe(.value) { [weak self] snapshot in
            guard let self else { return }
            guard let dict = snapshot.value as? [String: Any] else {
                DispatchQueue.main.async { self.updateRequired = false }
                return
            }
            let minimum = Self.versionString(in: dict, keys: ["minimumVersion", "minVersion", "minimum_version"])
            let text = Self.stringValue(in: dict, keys: ["message", "updateMessage", "update_message"])
            let url = Self.stringValue(in: dict, keys: ["appStoreURL", "appStoreUrl", "storeURL", "storeUrl", "url"])
                .flatMap(URL.init(string:))
            let installed = Self.installedVersion
            let blocked = minimum.map { Self.isVersion(installed, olderThan: $0) } ?? false
            if blocked {
                print("⚠️ Update required — installed \(installed), minimum \(minimum ?? "?")")
            }
            DispatchQueue.main.async {
                self.message = text
                self.storeURL = url
                self.updateRequired = blocked
            }
        } withCancel: { [weak self] error in
            // Expected for guests while appConfig has no public read rule: the gate simply stays
            // off. Unreadable config must never lock anyone out.
            print("⚠️ Update config unreadable, gate off: \(error.localizedDescription)")
            DispatchQueue.main.async { self?.updateRequired = false }
        }
    }

    deinit {
        if let handle { dbRef.child("appConfig").child("ios").removeObserver(withHandle: handle) }
    }

    // MARK: - Parsing

    /// Compares dotted numeric versions component by component, padding the shorter one with zeros,
    /// so "1.0.6" reads as older than "1.1" and "1.10" as newer than "1.9".
    static func isVersion(_ lhs: String, olderThan rhs: String) -> Bool {
        let a = components(lhs), b = components(rhs)
        for i in 0..<max(a.count, b.count) {
            let l = i < a.count ? a[i] : 0
            let r = i < b.count ? b[i] : 0
            if l != r { return l < r }
        }
        return false
    }

    private static func components(_ version: String) -> [Int] {
        version.split(separator: ".").map { Int($0.filter(\.isNumber)) ?? 0 }
    }

    /// A version typed into the console unquoted arrives as a number, so "1.1" can come back as a
    /// Double. Anything else is read as written.
    private static func versionString(in dict: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let v = dict[key] as? String, !v.trimmingCharacters(in: .whitespaces).isEmpty { return v }
            if let v = dict[key] as? NSNumber { return v.stringValue }
        }
        return nil
    }

    private static func stringValue(in dict: [String: Any], keys: [String]) -> String? {
        keys.lazy.compactMap { dict[$0] as? String }
            .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

// MARK: - Screen

struct ForcedUpdateView: View {
    let message: String?
    let storeURL: URL?

    private var defaultMessage: String {
        "This version of MyEZ is out of date. Update to keep using the app."
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [AppColors.backgroundTop, AppColors.backgroundBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                Image("logo")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64, height: 64)
                    .foregroundColor(AppColors.logoTint)

                VStack(spacing: 10) {
                    Text("Update Required")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(AppColors.textPrimary)

                    Text(message?.isEmpty == false ? message! : defaultMessage)
                        .font(.system(size: 16, weight: .regular))
                        .foregroundColor(AppColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button {
                    openStore()
                } label: {
                    Text("Update Now")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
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

                Text("Version \(AppUpdateViewModel.installedVersion)")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundColor(AppColors.textMuted)
            }
            .padding(28)
            .sceneCard()
            .padding(.horizontal, 28)
        }
        // No dismiss gesture, no back button, nothing behind it: this is the whole app until they update.
        .interactiveDismissDisabled(true)
    }

    private func openStore() {
        // Falls back to the App Store's own app so the button is never a dead end if the config
        // node has no link yet.
        let url = storeURL ?? URL(string: "itms-apps://itunes.apple.com/")!
        UIApplication.shared.open(url)
    }
}
