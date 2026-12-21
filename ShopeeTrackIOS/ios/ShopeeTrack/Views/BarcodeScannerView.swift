import SwiftUI
import AVFoundation
import UIKit

/// Trình quét mã vạch & QR trên phiếu gửi hàng Shopee (Code128, Code39, EAN13, QR) chạy thật trên Camera iPhone/iPad.
struct BarcodeScannerView: View {
    @Environment(\.dismiss) private var dismiss
    var onScanned: (String) -> Void

    @State private var manualFallback = ""
    @State private var cameraError: String? = nil

    var body: some View {
        NavigationStack {
            ZStack {
                if let err = cameraError {
                    VStack(spacing: 16) {
                        Image(systemName: "camera.metering.unknown")
                            .font(.system(size: 48))
                            .foregroundStyle(.secondary)
                        Text(err)
                            .font(.subheadline)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 24)

                        HStack {
                            TextField("Nhập mã vận đơn thủ công...", text: $manualFallback)
                                .textFieldStyle(.roundedBorder)
                                .textInputAutocapitalization(.characters)
                            Button("Thêm") {
                                let norm = CarrierDetector.normalize(manualFallback)
                                guard !norm.isEmpty else { return }
                                onScanned(norm)
                                dismiss()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(.horizontal, 24)
                    }
                } else {
                    AVMetadataScannerRepresentable(
                        onCodeFound: { code in
                            onScanned(CarrierDetector.normalize(code))
                            dismiss()
                        },
                        onCameraFailure: { msg in
                            cameraError = msg
                        }
                    )
                    .ignoresSafeArea()

                    // Khung ngắm quét mã vận đơn
                    VStack {
                        Spacer()
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color.orange, lineWidth: 3)
                            .frame(width: 280, height: 150)
                            .background(Color.black.opacity(0.12))
                        Text("Đưa mã vạch hoặc QR trên phiếu gửi hàng Shopee vào khung")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(.top, 14)
                        Spacer()
                    }
                }
            }
            .navigationTitle("Quét mã vận đơn")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

struct AVMetadataScannerRepresentable: UIViewControllerRepresentable {
    var onCodeFound: (String) -> Void
    var onCameraFailure: (String) -> Void

    func makeUIViewController(context: Context) -> ScannerViewController {
        let vc = ScannerViewController()
        vc.onCodeFound = onCodeFound
        vc.onCameraFailure = onCameraFailure
        return vc
    }

    func updateUIViewController(_ uiViewController: ScannerViewController, context: Context) {}

    final class ScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        var onCodeFound: ((String) -> Void)?
        var onCameraFailure: ((String) -> Void)?

        private let captureSession = AVCaptureSession()
        private var previewLayer: AVCaptureVideoPreviewLayer?
        private var didEmit = false

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .black
            configureSession()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            previewLayer?.frame = view.layer.bounds
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            if captureSession.isRunning {
                captureSession.stopRunning()
            }
        }

        private func configureSession() {
            guard let videoDevice = AVCaptureDevice.default(for: .video) else {
                onCameraFailure?("Thiết bị hiện tại không có Camera khả dụng hoặc chưa cấp quyền Camera.")
                return
            }
            guard let videoInput = try? AVCaptureDeviceInput(device: videoDevice),
                  captureSession.canAddInput(videoInput) else {
                onCameraFailure?("Không thể khởi tạo luồng Camera. Hãy kiểm tra quyền Camera trong Cài đặt iOS.")
                return
            }
            captureSession.addInput(videoInput)

            let metadataOutput = AVCaptureMetadataOutput()
            guard captureSession.canAddOutput(metadataOutput) else {
                onCameraFailure?("Không thể đọc mã vạch trên thiết bị này.")
                return
            }
            captureSession.addOutput(metadataOutput)
            metadataOutput.setMetadataObjectsDelegate(self, queue: .main)
            let supported: [AVMetadataObject.ObjectType] = [.code128, .code39, .code93, .ean13, .ean8, .qr, .pdf417, .dataMatrix]
            metadataOutput.metadataObjectTypes = supported.filter {
                metadataOutput.availableMetadataObjectTypes.contains($0)
            }

            let preview = AVCaptureVideoPreviewLayer(session: captureSession)
            preview.frame = view.layer.bounds
            preview.videoGravity = .resizeAspectFill
            view.layer.addSublayer(preview)
            self.previewLayer = preview

            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.captureSession.startRunning()
            }
        }

        func metadataOutput(
            _ output: AVCaptureMetadataOutput,
            didOutput metadataObjects: [AVMetadataObject],
            from connection: AVCaptureConnection
        ) {
            guard !didEmit,
                  let readable = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
                  let value = readable.stringValue,
                  value.trimmingCharacters(in: .whitespacesAndNewlines).count >= 5 else {
                return
            }
            didEmit = true
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            captureSession.stopRunning()
            onCodeFound?(value)
        }
    }
}
