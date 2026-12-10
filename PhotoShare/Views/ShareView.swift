import MessageUI
import SwiftUI

/// Uploads the selected photos (each gets its own link), then shows one QR code per photo,
/// texts all the links, or emails all the links.
/// SMS needs a mobile number and email needs an address; if one is missing, the app asks for it first.
struct ShareView: View {
    @Environment(PhotoSession.self) private var session
    @Environment(\.openURL) private var openURL
    let onFinish: () -> Void

    private enum UploadState {
        case idle
        case uploading(done: Int, total: Int)
        case uploaded([URL])
        case failed(String)
    }

    private enum Action { case qr, sms, email }

    private struct Notice: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    @State private var state: UploadState = .idle
    @State private var qrImages: [UIImage] = []
    @State private var showQR = false

    @State private var showSMSComposer = false
    @State private var showMailComposer = false
    @State private var textSent = false
    @State private var emailSent = false

    // Prompts for a missing/invalid phone number or email.
    @State private var askPhone = false
    @State private var askEmail = false
    @State private var phoneDraft = ""
    @State private var emailDraft = ""

    @State private var notice: Notice?
    @State private var confirmFinish = false

    private let uploader = S3Uploader()
    private let emailSubject = "Your photos"

    private var links: [URL]? {
        if case .uploaded(let urls) = state { return urls }
        return nil
    }

    private var isUploading: Bool {
        if case .uploading = state { return true }
        return false
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                thumbnails
                statusView

                if showQR, let links {
                    qrSection(links: links)
                }

                VStack(spacing: 12) {
                    Button { perform(.qr) } label: {
                        Label(session.selectedPhotos.count == 1 ? "Show QR Code" : "Show QR Codes",
                              systemImage: "qrcode")
                            .frame(maxWidth: .infinity)
                    }

                    Button { perform(.sms) } label: {
                        Label(session.normalizedPhone == nil ? "Send via SMS" : "Send via SMS to \(session.phoneNumber)",
                              systemImage: "message.fill")
                            .frame(maxWidth: .infinity)
                    }
                    // Alerts are attached to separate views so they don't conflict.
                    .alert("Customer’s mobile number", isPresented: $askPhone) {
                        TextField("Mobile number", text: $phoneDraft)
                            .keyboardType(.phonePad)
                        Button("Cancel", role: .cancel) {}
                        Button("Send") { submitPhone() }
                    } message: {
                        Text("Needed to send the links by SMS.")
                    }

                    Button { perform(.email) } label: {
                        Label(session.normalizedEmail.map { "Send via Email to \($0)" } ?? "Send via Email",
                              systemImage: "envelope.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .alert("Customer’s email", isPresented: $askEmail) {
                        TextField("name@example.com", text: $emailDraft)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Cancel", role: .cancel) {}
                        Button("Send") { submitEmail() }
                    } message: {
                        Text("Needed to send the links by email.")
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(isUploading)

                Button("Finish – Next Customer") { confirmFinish = true }
                    .controlSize(.large)
                    .disabled(isUploading)
            }
            .padding()
        }
        .navigationTitle("Share Photos")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showSMSComposer) {
            if let links, let phone = session.normalizedPhone {
                MessageComposer(recipients: [phone], body: messageBody(for: links)) { result in
                    showSMSComposer = false
                    if result == .sent { textSent = true }
                }
                .ignoresSafeArea()
            }
        }
        .sheet(isPresented: $showMailComposer) {
            if let links, let email = session.normalizedEmail {
                MailComposer(recipients: [email], subject: emailSubject, body: messageBody(for: links)) { result in
                    showMailComposer = false
                    if result == .sent { emailSent = true }
                }
                .ignoresSafeArea()
            }
        }
        .alert(notice?.title ?? "",
               isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } }),
               presenting: notice) { _ in
            Button("OK", role: .cancel) {}
        } message: { notice in
            Text(notice.message)
        }
        .confirmationDialog("Start the next customer?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("Clear Photos & Start Over", role: .destructive, action: onFinish)
        } message: {
            Text("Photos are removed from this device. Uploaded photos stay at their links.")
        }
    }

    // MARK: - Subviews

    private var thumbnails: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(session.selectedPhotos) { photo in
                    Image(uiImage: photo.thumbnail)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }

    private var sentSummary: String {
        switch (textSent, emailSent) {
        case (true, true): return "Links texted and emailed to \(session.firstName)"
        case (true, false): return "Links texted to \(session.firstName)"
        case (false, true): return "Links emailed to \(session.firstName)"
        case (false, false): return "Uploaded"
        }
    }

    @ViewBuilder
    private var statusView: some View {
        switch state {
        case .idle:
            Text("Each photo gets its own private link. Photos upload when you pick an option.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        case .uploading(let done, let total):
            ProgressView(value: Double(done), total: Double(total)) {
                Text("Uploading \(done) of \(total)…")
            }
        case .uploaded:
            Label(sentSummary, systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .failed(let message):
            VStack(spacing: 4) {
                Label("Upload failed. Tap a button to try again.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// One QR code per photo; swipe between them.
    private func qrSection(links: [URL]) -> some View {
        let photos = session.selectedPhotos
        let pages = Array(zip(qrImages, photos).enumerated())
        return VStack(spacing: 10) {
            TabView {
                ForEach(pages, id: \.offset) { index, page in
                    VStack(spacing: 12) {
                        Image(uiImage: page.0)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 240)
                            .padding(14)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        HStack(spacing: 10) {
                            Image(uiImage: page.1.thumbnail)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 40, height: 40)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            Text("Photo \(index + 1) of \(pages.count)")
                                .font(.headline)
                        }
                    }
                    .padding(.bottom, 36) // room for the page dots
                }
            }
            .tabViewStyle(.page(indexDisplayMode: pages.count > 1 ? .always : .never))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .frame(height: 400)

            Text((pages.count > 1
                  ? "Scan each code with the phone’s camera, swiping to the next photo after each one. "
                  : "Scan with the phone’s camera. ") + saveInstructions)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            ShareLink("More options", item: messageBody(for: links))
                .font(.footnote)
        }
        .transition(.opacity)
    }

    // MARK: - Actions

    private func messageBody(for links: [URL]) -> String {
        let greeting = session.firstName.isEmpty ? "Hi!" : "Hi \(session.firstName)!"
        let intro = links.count == 1 ? "Here is your photo:" : "Here are your \(links.count) photos:"
        let list = links.map(\.absoluteString).joined(separator: "\n\n")
        return "\(greeting) \(intro)\n\n\(list)\n\n\(saveInstructions)"
    }

    /// How the customer keeps a photo; depends on whether links download or display.
    private var saveInstructions: String {
        AppConfig.downloadPhotoLinks
            ? "Open a link to download the photo. On iPhone, tap Download; it's saved in the Files app."
            : "Open a link, then press and hold the photo to save it."
    }

    @MainActor
    private func perform(_ action: Action) {
        // Make sure we have the contact detail this action needs before uploading anything.
        switch action {
        case .sms where session.normalizedPhone == nil:
            phoneDraft = session.phoneNumber
            askPhone = true
            return
        case .email where session.normalizedEmail == nil:
            emailDraft = session.email
            askEmail = true
            return
        default:
            break
        }

        if let links {
            run(action, links: links)
            return
        }
        guard !isUploading else { return }
        Task { await upload(then: action) }
    }

    @MainActor
    private func submitPhone() {
        guard PhoneNumber.normalize(phoneDraft) != nil else {
            showNoticeAfterPrompt(Notice(title: "Invalid mobile number",
                message: "“\(phoneDraft)” isn’t a valid mobile number. Use a leading + for international numbers."))
            return
        }
        session.phoneNumber = phoneDraft
        afterPromptDismisses { perform(.sms) }
    }

    @MainActor
    private func submitEmail() {
        guard EmailAddress.normalize(emailDraft) != nil else {
            showNoticeAfterPrompt(Notice(title: "Invalid email", message: "“\(emailDraft)” isn’t a valid email address."))
            return
        }
        session.email = emailDraft
        afterPromptDismisses { perform(.email) }
    }

    /// Runs `work` once the entry prompt has finished dismissing, so another alert or
    /// the Messages/Mail sheet can be presented reliably.
    @MainActor
    private func afterPromptDismisses(_ work: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            work()
        }
    }

    @MainActor
    private func showNoticeAfterPrompt(_ newNotice: Notice) {
        afterPromptDismisses { notice = newNotice }
    }

    @MainActor
    private func upload(then action: Action) async {
        let photos = session.selectedPhotos
        guard !photos.isEmpty else { return }
        let total = photos.count
        state = .uploading(done: 0, total: total)
        do {
            let urls = try await uploader.upload(photos.map(\.jpegData),
                                                 folder: session.uploadFolderName) { done in
                state = .uploading(done: done, total: total)
            }
            qrImages = urls.compactMap { QRCode.image(for: $0.absoluteString) }
            state = .uploaded(urls)
            run(action, links: urls)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    @MainActor
    private func run(_ action: Action, links: [URL]) {
        switch action {
        case .qr:
            withAnimation { showQR = true }

        case .sms:
            if MFMessageComposeViewController.canSendText() {
                showSMSComposer = true
            } else {
                notice = Notice(title: "This device can’t send text messages",
                                message: "Use the QR codes or email instead, or “More options” to share the links another way.")
                withAnimation { showQR = true } // reveal "More options"
            }

        case .email:
            guard let email = session.normalizedEmail else { return }
            let body = messageBody(for: links)
            if AppConfig.preferGmailApp,
               let gmailURL = MailComposer.gmailURL(to: email, subject: emailSubject, body: body) {
                // Opens a pre-filled draft in the Gmail app; if Gmail isn't installed, fall back to Mail.
                openURL(gmailURL) { accepted in
                    if accepted {
                        emailSent = true // best guess: we can't see whether it was actually sent
                    } else {
                        sendWithMailApp(to: email, body: body)
                    }
                }
            } else {
                sendWithMailApp(to: email, body: body)
            }
        }
    }

    @MainActor
    private func sendWithMailApp(to email: String, body: String) {
        if MFMailComposeViewController.canSendMail() {
            showMailComposer = true
        } else if let url = MailComposer.mailtoURL(to: email, subject: emailSubject, body: body) {
            // No account in Apple Mail: hand off to the default mail app (Gmail, Outlook, …).
            openURL(url) { accepted in
                if accepted {
                    emailSent = true // best guess: we can't see whether it was actually sent
                } else {
                    notice = Notice(title: "No email app set up",
                                    message: "Install Gmail or add an account in Settings → Apps → Mail, or use the QR codes or SMS instead.")
                }
            }
        }
    }
}
