import MessageUI
import SwiftUI

/// Pre-filled email sheet using the device's Mail app account.
/// Only usable when `MFMailComposeViewController.canSendMail()` is true;
/// otherwise ShareView falls back to a mailto: link (opens Gmail, Outlook, etc. if set as default).
struct MailComposer: UIViewControllerRepresentable {
    let recipients: [String]
    let subject: String
    let body: String
    let onFinish: (MFMailComposeResult) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: onFinish)
    }

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let controller = MFMailComposeViewController()
        controller.setToRecipients(recipients)
        controller.setSubject(subject)
        controller.setMessageBody(body, isHTML: false)
        controller.mailComposeDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: MFMailComposeViewController, context: Context) {}

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let onFinish: (MFMailComposeResult) -> Void

        init(onFinish: @escaping (MFMailComposeResult) -> Void) {
            self.onFinish = onFinish
        }

        func mailComposeController(_ controller: MFMailComposeViewController,
                                   didFinishWith result: MFMailComposeResult,
                                   error: Error?) {
            onFinish(result)
        }
    }

    /// mailto: URL for when the Mail app has no account set up.
    static func mailtoURL(to address: String, subject: String, body: String) -> URL? {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        func encode(_ s: String) -> String {
            s.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        }
        var addressAllowed = allowed
        addressAllowed.insert("@")
        let to = address.addingPercentEncoding(withAllowedCharacters: addressAllowed) ?? ""
        return URL(string: "mailto:\(to)?subject=\(encode(subject))&body=\(encode(body))")
    }
}
