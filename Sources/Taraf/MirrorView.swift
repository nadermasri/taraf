import AVFoundation
import SwiftUI

/// A quick look at yourself before a call. The camera only runs while this tab is open.
struct MirrorView: View {
    @EnvironmentObject var np: NowPlayingService
    @State private var status = AVCaptureDevice.authorizationStatus(for: .video)

    var body: some View {
        Group {
            switch status {
            case .authorized:
                CameraPreview()
                    .aspectRatio(16 / 10, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(np.accent.opacity(0.5), lineWidth: 1)
                    )
                    .shadow(color: np.accent.opacity(0.3), radius: 12)
            case .notDetermined:
                prompt("Check how you look before a call.", button: "Turn on camera") {
                    AVCaptureDevice.requestAccess(for: .video) { _ in
                        DispatchQueue.main.async { status = AVCaptureDevice.authorizationStatus(for: .video) }
                    }
                }
            default:
                prompt("Taraf can't use the camera. You can allow it in System Settings.", button: "Open System Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func prompt(_ text: String, button: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "camera.fill")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(np.accent)
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
            Button(action: action) {
                Text(button)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(np.accent))
            }
            .buttonStyle(.plain)
        }
    }
}

struct CameraPreview: NSViewRepresentable {
    func makeNSView(context: Context) -> PreviewView { PreviewView() }
    func updateNSView(_ nsView: PreviewView, context: Context) {}
    static func dismantleNSView(_ nsView: PreviewView, coordinator: ()) { nsView.stop() }

    final class PreviewView: NSView {
        private let session = AVCaptureSession()
        private let previewLayer: AVCaptureVideoPreviewLayer
        private static let queue = DispatchQueue(label: "taraf.camera")

        override init(frame: NSRect) {
            previewLayer = AVCaptureVideoPreviewLayer(session: session)
            super.init(frame: frame)
            wantsLayer = true
            layer?.backgroundColor = NSColor.black.cgColor
            previewLayer.videoGravity = .resizeAspectFill
            layer?.addSublayer(previewLayer)

            let session = self.session
            Self.queue.async {
                session.beginConfiguration()
                session.sessionPreset = .high
                if let device = AVCaptureDevice.default(for: .video),
                   let input = try? AVCaptureDeviceInput(device: device),
                   session.canAddInput(input) {
                    session.addInput(input)
                }
                session.commitConfiguration()
                session.startRunning()
            }
        }

        required init?(coder: NSCoder) { fatalError() }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            previewLayer.frame = bounds
            if let conn = previewLayer.connection, conn.isVideoMirroringSupported {
                conn.automaticallyAdjustsVideoMirroring = false
                conn.isVideoMirrored = true
            }
            CATransaction.commit()
        }

        func stop() {
            let session = self.session
            Self.queue.async { session.stopRunning() }
        }
    }
}
