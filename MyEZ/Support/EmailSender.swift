//
//  SupportEmailSender.swift
//  MyEZ
//
//  Created by Javier Gomez on 2/6/26.
//  Copyright © 2026 JDev. All rights reserved.
//

import MessageUI

final class EmailSender: NSObject, MFMailComposeViewControllerDelegate {
    /// `MFMailComposeViewController.mailComposeDelegate` is a **weak** reference. A sender created
    /// as a local (`let sender = EmailSender()`) deallocates the moment the presenting function
    /// returns, the delegate goes nil, and `mailComposeController(_:didFinishWith:)` never fires —
    /// leaving the mail sheet with no way to dismiss itself. One shared instance outlives every
    /// presentation, so the callback always lands. Matches `AuthService.shared` / `UserSession.shared`.
    static let shared = EmailSender()

    private override init() { super.init() }

    func presentEmailSender(
        from vc: UIViewController,
        to recipients: [String],
        subject: String,
        body: String) {
            
            guard MFMailComposeViewController.canSendMail() else {
                vc.presentMailFallbackAlert()
                return
            }
            
            let mail = MFMailComposeViewController()
            mail.mailComposeDelegate = self
            mail.setToRecipients(recipients)
            mail.setSubject(subject)
            mail.setMessageBody(body, isHTML: false)
            
            vc.present(mail, animated: true)
        }
    
    func mailComposeController(_ controller: MFMailComposeViewController,
                               didFinishWith result: MFMailComposeResult,
                               error: Error?) {
        controller.dismiss(animated: true)
    }
}

private extension UIViewController {
    func presentMailFallbackAlert() {
        let alert = UIAlertController(
            title: "Mail Not Configured",
            message: "Please add a Mail account on this device, or contact us at javier@ezinflatables.com",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}
