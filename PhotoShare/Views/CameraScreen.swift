import SwiftUI

struct CameraScreen: View {
    @Environment(PhotoSession.self) private var session
    @StateObject private var camera = CameraController()
    let onDone: () -> Void

    @State private var flash = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if camera.authorizationDenied {
                deniedView
            } else if camera.cameraUnavailable {
                Text("No camera available on this device.")
                    .foregroundStyle(.white)
            } else {
                CameraPreview(session: camera.session,
                              onTapToFocus: { [camera] point in camera.focus(at: point) })
                    .ignoresSafeArea()
            }

            // Shutter flash feedback
            Color.white
                .opacity(flash ? 0.6 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            VStack {
                Spacer()
                controls
            }
        }
        .navigationTitle(session.customerName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .sensoryFeedback(.impact, trigger: session.photos.count)
        .onAppear {
            let session = self.session
            camera.onPhoto = { data in
                if let photo = CapturedPhoto(jpegData: data) {
                    session.add(photo)
                }
            }
            camera.start()
        }
        .onDisappear { camera.stop() }
    }

    private var controls: some View {
        HStack {
            // Last photo + count
            ZStack(alignment: .topTrailing) {
                if let last = session.photos.last {
                    Image(uiImage: last.thumbnail)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white, lineWidth: 2))
                    Text("\(session.photos.count)")
                        .font(.caption.bold())
                        .padding(5)
                        .background(Circle().fill(.red))
                        .foregroundStyle(.white)
                        .offset(x: 8, y: -8)
                } else {
                    Color.clear.frame(width: 56, height: 56)
                }
            }
            .frame(maxWidth: .infinity)

            shutterButton
                .frame(maxWidth: .infinity)

            Button {
                onDone()
            } label: {
                Text("Done")
                    .font(.headline)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(session.photos.isEmpty ? .gray : .yellow))
                    .foregroundStyle(.black)
            }
            .disabled(session.photos.isEmpty)
            .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 24)
        .background(.black.opacity(0.4))
    }

    @ViewBuilder
    private var shutterButton: some View {
        #if targetEnvironment(simulator)
        // The simulator has no camera: add generated sample photos so the flow can be tested.
        Button("Add Sample") {
            if let data = SamplePhoto.make(index: session.photos.count + 1),
               let photo = CapturedPhoto(jpegData: data) {
                session.add(photo)
            }
        }
        .buttonStyle(.borderedProminent)
        #else
        Button {
            camera.capturePhoto()
            flash = true
            Task {
                try? await Task.sleep(for: .milliseconds(60))
                withAnimation(.easeOut(duration: 0.25)) { flash = false }
            }
        } label: {
            ZStack {
                Circle().stroke(.white, lineWidth: 4).frame(width: 76, height: 76)
                Circle().fill(.white).frame(width: 62, height: 62)
            }
        }
        .disabled(camera.authorizationDenied || camera.cameraUnavailable)
        .accessibilityLabel("Take photo")
        #endif
    }

    private var deniedView: some View {
        VStack(spacing: 16) {
            Text("Camera access is turned off.")
                .foregroundStyle(.white)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
        }
    }
}

#if targetEnvironment(simulator)
enum SamplePhoto {
    static func make(index: Int) -> Data? {
        let size = CGSize(width: 1200, height: 1600)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor(hue: CGFloat(index % 12) / 12, saturation: 0.6, brightness: 0.85, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            ("Sample \(index)" as NSString).draw(
                at: CGPoint(x: 120, y: 720),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 150), .foregroundColor: UIColor.white]
            )
        }
        return image.jpegData(compressionQuality: 0.85)
    }
}
#endif
