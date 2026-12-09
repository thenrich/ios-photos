import AVFoundation
import SwiftUI
import UIKit

/// Wraps an AVCaptureSession so the user can take many photos in a row
/// without the stock picker closing after each shot.
///
/// Configured for maximum still quality:
/// - Uses the multi-camera "virtual" device where available (like the Camera app),
///   so iOS picks the best lens automatically, including macro on Pro models.
/// - `.quality` prioritization enables Deep Fusion / Smart HDR processing.
/// - Tap-to-focus/expose, then back to continuous autofocus when the scene changes.
final class CameraController: NSObject, ObservableObject {
    let session = AVCaptureSession()

    @Published private(set) var authorizationDenied = false
    @Published private(set) var cameraUnavailable = false

    /// Called on the main thread with the JPEG data of each captured photo.
    var onPhoto: ((Data) -> Void)?

    private let photoOutput = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "PhotoShare.camera.session")
    private var device: AVCaptureDevice?
    private var isConfigured = false
    private var subjectAreaObserver: NSObjectProtocol?

    deinit {
        if let subjectAreaObserver { NotificationCenter.default.removeObserver(subjectAreaObserver) }
    }

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard let self else { return }
                if granted {
                    self.configureAndRun()
                } else {
                    DispatchQueue.main.async { self.authorizationDenied = true }
                }
            }
        default:
            authorizationDenied = true
        }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    func capturePhoto() {
        sessionQueue.async {
            guard self.isConfigured, self.session.isRunning else { return }
            // JPEG (not HEIC) so the photos open everywhere, including Android and Windows.
            let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            settings.photoQualityPrioritization = self.photoOutput.maxPhotoQualityPrioritization
            settings.maxPhotoDimensions = self.photoOutput.maxPhotoDimensions
            if let connection = self.photoOutput.connection(with: .video),
               connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90 // app is portrait-only
            }
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    /// `devicePoint` is in capture-device coordinates (0...1), from the preview layer.
    func focus(at devicePoint: CGPoint) {
        sessionQueue.async {
            guard let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported, device.isFocusModeSupported(.autoFocus) {
                    device.focusPointOfInterest = devicePoint
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.autoExpose) {
                    device.exposurePointOfInterest = devicePoint
                    device.exposureMode = .autoExpose
                }
                device.isSubjectAreaChangeMonitoringEnabled = true
                device.unlockForConfiguration()
            } catch {
                print("Focus failed: \(error)")
            }
        }
    }

    // MARK: - Setup

    private static func bestBackCamera() -> AVCaptureDevice? {
        // Virtual multi-camera devices first: they switch lenses automatically.
        let preferred: [AVCaptureDevice.DeviceType] = [
            .builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera,
        ]
        for type in preferred {
            if let device = AVCaptureDevice.default(type, for: .video, position: .back) {
                return device
            }
        }
        return nil
    }

    private func configureAndRun() {
        sessionQueue.async {
            if !self.isConfigured {
                self.session.beginConfiguration()
                self.session.sessionPreset = .photo

                guard
                    let device = Self.bestBackCamera(),
                    let input = try? AVCaptureDeviceInput(device: device),
                    self.session.canAddInput(input),
                    self.session.canAddOutput(self.photoOutput)
                else {
                    self.session.commitConfiguration()
                    DispatchQueue.main.async { self.cameraUnavailable = true }
                    return
                }

                self.session.addInput(input)
                self.session.addOutput(self.photoOutput)
                self.photoOutput.maxPhotoQualityPrioritization = .quality
                // Default ~12MP output. To use the full 48MP sensor on newer Pro models, set
                // maxPhotoDimensions to device.activeFormat.supportedMaxPhotoDimensions.last
                // (files become ~4x larger, so uploads take longer).
                self.session.commitConfiguration()

                self.configureDevice(device)
                self.device = device
                self.isConfigured = true
            }
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    private func configureDevice(_ device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            // On devices with an ultra-wide, zoom factor 1.0 is the ultra-wide lens.
            // Start at the main (1x) lens, like the Camera app does.
            if device.deviceType == .builtInTripleCamera || device.deviceType == .builtInDualWideCamera,
               let wideFactor = device.virtualDeviceSwitchOverVideoZoomFactors.first {
                device.videoZoomFactor = CGFloat(truncating: wideFactor)
            }
            device.unlockForConfiguration()
        } catch {
            print("Camera configuration failed: \(error)")
        }

        // After a tap-to-focus, return to continuous focus when the scene changes.
        subjectAreaObserver = NotificationCenter.default.addObserver(
            forName: AVCaptureDevice.subjectAreaDidChangeNotification,
            object: device,
            queue: nil
        ) { [weak self] _ in
            self?.sessionQueue.async {
                guard let device = self?.device, (try? device.lockForConfiguration()) != nil else { return }
                let center = CGPoint(x: 0.5, y: 0.5)
                if device.isFocusPointOfInterestSupported { device.focusPointOfInterest = center }
                if device.isExposurePointOfInterestSupported { device.exposurePointOfInterest = center }
                if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
                if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
                device.isSubjectAreaChangeMonitoringEnabled = false
                device.unlockForConfiguration()
            }
        }
    }
}

extension CameraController: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        if let error {
            print("Photo capture failed: \(error)")
            return
        }
        guard let data = photo.fileDataRepresentation() else { return }
        DispatchQueue.main.async { self.onPhoto?(data) }
    }
}

/// Live camera preview backed by AVCaptureVideoPreviewLayer, with tap-to-focus.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    var onTapToFocus: (CGPoint) -> Void = { _ in }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        var onTapToFocus: ((CGPoint) -> Void)?

        override init(frame: CGRect) {
            super.init(frame: frame)
            addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(handleTap(_:))))
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
            let point = gesture.location(in: self)
            onTapToFocus?(previewLayer.captureDevicePointConverted(fromLayerPoint: point))
            showFocusIndicator(at: point)
        }

        private func showFocusIndicator(at point: CGPoint) {
            let box = UIView(frame: CGRect(x: 0, y: 0, width: 80, height: 80))
            box.center = point
            box.layer.borderColor = UIColor.systemYellow.cgColor
            box.layer.borderWidth = 2
            box.isUserInteractionEnabled = false
            box.transform = CGAffineTransform(scaleX: 1.4, y: 1.4)
            addSubview(box)
            UIView.animate(withDuration: 0.2, animations: { box.transform = .identity }) { _ in
                UIView.animate(withDuration: 0.3, delay: 0.6, options: [], animations: { box.alpha = 0 }) { _ in
                    box.removeFromSuperview()
                }
            }
        }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.onTapToFocus = onTapToFocus
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.onTapToFocus = onTapToFocus
    }
}
