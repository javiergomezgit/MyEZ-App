import Foundation
import FirebaseAuth

final class AuthViewModel: ObservableObject {
    @Published var email = ""
    @Published var password = ""
    @Published var name = ""
    @Published var verifyPassword = ""
    @Published var isLoading = false
    @Published var errorMessage: String?
    /// Success notices. Kept separate from `errorMessage` so "we sent the email" and
    /// "that account doesn't exist" can't be mistaken for each other — they were both
    /// routed through the error channel and shown in the same untitled alert.
    @Published var infoMessage: String?
    /// Set when signup hits an imported account, so the view can offer to send
    /// the set-password link instead of showing a dead-end error.
    @Published var showAccountExists = false

    func login(appState: AppState) {
        let emailTrimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !emailTrimmed.isEmpty, !password.isEmpty else {
            errorMessage = "Please enter email and password."
            return
        }
        isLoading = true
        AuthService.shared.signIn(email: emailTrimmed, password: password) { [weak self] result in
            DispatchQueue.main.async {
                self?.isLoading = false
                switch result {
                case .success:
                    appState.markAuthenticated()
                    let token = AppDelegate.deviceIDToken
                    if !token.isEmpty, let uid = Auth.auth().currentUser?.uid {
                        AuthService.shared.updateFCMToken(firebaseUID: uid, token: token)
                    }
                case .failure(let error):
                    self?.errorMessage = error.localizedDescription
                }
            }
        }
    }

    func sendPasswordReset() {
        let emailTrimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !emailTrimmed.isEmpty else {
            errorMessage = "Please enter your email."
            return
        }
        AuthService.shared.sendPasswordReset(email: emailTrimmed) { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success:
                    self?.infoMessage = "We've sent a password reset link to \(emailTrimmed)."
                case .failure(let error):
                    self?.errorMessage = error.localizedDescription
                }
            }
        }
    }

    func signup(appState: AppState) {
        let emailTrimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !emailTrimmed.isEmpty, !password.isEmpty, !verifyPassword.isEmpty else {
            errorMessage = "Please fill in all fields."
            return
        }
        guard password == verifyPassword else {
            errorMessage = "Passwords not matching, try again."
            return
        }
        guard isValidEmail(emailTrimmed) else {
            errorMessage = "Please enter a valid email address."
            return
        }
        isLoading = true
        AuthService.shared.registerUser(name: name, email: emailTrimmed, password: password) { [weak self] result in
            DispatchQueue.main.async {
                self?.isLoading = false
                switch result {
                case .success:
                    appState.markAuthenticated()
                    let token = AppDelegate.deviceIDToken
                    if !token.isEmpty, let uid = Auth.auth().currentUser?.uid {
                        AuthService.shared.updateFCMToken(firebaseUID: uid, token: token)
                    }
                case .failure(.accountExists):
                    self?.showAccountExists = true
                case .failure(let error):
                    self?.errorMessage = error.localizedDescription
                }
            }
        }
    }

    /// Sends the Firebase action link an imported customer uses to set their
    /// first password. Same endpoint as "Forgot Password", different wording.
    func sendSetPasswordLink() {
        let emailTrimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !emailTrimmed.isEmpty else { return }
        AuthService.shared.sendPasswordReset(email: emailTrimmed) { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success:
                    self?.infoMessage = "We've sent a link to \(emailTrimmed) so you can set your password."
                case .failure(let error):
                    self?.errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func isValidEmail(_ email: String) -> Bool {
        return email.contains("@") && email.contains(".") && email.count >= 6
    }
}
