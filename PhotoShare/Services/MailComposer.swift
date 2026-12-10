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
        URL(string: "mailto:\(encodeAddress(address))?subject=\(encode(subject))&body=\(encode(body))")
    }

    /// Opens a pre-filled compose screen in the Gmail app (if installed).
    /// Opening fails (rather than crashing) when Gmail isn't installed, so callers can fall back.
    static func gmailURL(to address: String, subject: String, body: String) -> URL? {
        URL(string: "googlegmail://co?to=\(encodeAddress(address))&subject=\(encode(subject))&body=\(encode(body))")
    }

    private static let unreserved: CharacterSet = {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return allowed
    }()

    private static func encode(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }

    private static func encodeAddress(_ s: String) -> String {
        var allowed = unreserved
        allowed.insert("@")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }
}
