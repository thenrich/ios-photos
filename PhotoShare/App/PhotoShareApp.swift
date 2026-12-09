import SwiftUI

@main
struct PhotoShareApp: App {
    @State private var session = PhotoSession()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
        }
    }
}

enum Route: Hashable {
    case camera
    case select
    case share
}

/// Flow: Customer info -> Camera -> Select (max 5) -> Share (QR / text)
struct RootView: View {
    @Environment(PhotoSession.self) private var session
    @State private var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
            CustomerInfoView(onStart: { path.append(.camera) })
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .camera:
                        CameraScreen(onDone: { path.append(.select) })
                    case .select:
                        SelectPhotosView(onContinue: { path.append(.share) })
                    case .share:
                        ShareView(onFinish: {
                            session.reset()
                            path.removeAll()
                        })
                    }
                }
        }
    }
}
