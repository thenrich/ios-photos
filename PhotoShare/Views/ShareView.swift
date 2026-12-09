import MessageUI
import SwiftUI

/// Uploads the selected photos (each gets its own link), then either
/// shows one QR code per photo or texts all the links in one message.
struct ShareView: View {
    @Environment(PhotoSession.self) private var session
    let onFinish: () -> Void

    private enum UploadState {
        case idle
        case uploading(done: Int, total: Int)
        case uploaded([URL])
        case failed(String)
    }

    private enum Action { case qr, sms }

    @State private var state: UploadState = .idle
    @State private var qrImages: [UIImage] = []
    @State private var showQR = false
    @State private var showComposer = false
    @State private var showCannotText = false
    @State private var textSent = false
    @State private var confirmFinish = false

    private let uploader = S3Uploader()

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
                        Label("Send via SMS to \(session.phoneNumber)", systemImage: "message.fill")
                            .frame(maxWidth: .infinity)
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
        .sheet(isPresented: $showComposer) {
            if let links, let phone = session.normalizedPhone {
                MessageComposer(recipients: [phone], body: messageBody(for: links)) { result in
                    showComposer = false
                    if result == .sent { textSent = true }
                }
                .ignoresSafeArea()
            }
        }
        .alert("This device can't send text messages", isPresented: $showCannotText) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Use the QR codes instead, or “More options” to share the links another way.")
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
            Label(textSent ? "Links texted to \(session.firstName)" : "Uploaded",
                  systemImage: "checkmark.circle.fill")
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

            Text(pages.count > 1
                 ? "Scan each code with the phone’s camera, swiping to the next photo after each one. Press and hold an opened photo to save it."
                 : "Scan with the phone’s camera, then press and hold the photo to save it.")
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
        return "\(greeting) \(intro)\n\n\(list)\n\nOpen a link, then press and hold the photo to save it."
    }

    @MainActor
    private func perform(_ action: Action) {
        if let links {
            run(action, links: links)
            return
        }
        guard !isUploading else { return }
        Task { await upload(then: action) }
    }

    @MainActor
    private func upload(then action: Action) async {
        let photos = session.selectedPhotos
        guard !photos.isEmpty else { return }
        let total = photos.count
        state = .uploading(done: 0, total: total)
        do {
            let urls = try await uploader.upload(photos.map(\.jpegData)) { done in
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
                showComposer = true
            } else {
                showCannotText = true
                withAnimation { showQR = true } // reveal "More options"
            }
        }
    }
}
