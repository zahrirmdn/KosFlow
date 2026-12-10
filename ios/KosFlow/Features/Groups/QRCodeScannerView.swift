@preconcurrency import AVFoundation
import PhotosUI
import SwiftUI
import UIKit
import VisionKit

struct QRCodeScannerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    let onCodeDetected: (String) -> Void

    enum CameraState: Equatable {
        case checking
        case ready
        case unavailable
        case denied
    }

    @State private var cameraState: CameraState = .checking
    @State private var isTorchOn = false
    @State private var hasTorch = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var isProcessingImage = false
    @State private var warningBannerMessage: String?
    @State private var lastRejectedPayload: String?
    @State private var lastRejectedAt: Date = .distantPast
    @State private var didDeliverValidCode = false

    var body: some View {
        ZStack {
            backgroundStage

            VStack(spacing: 0) {
                topBar

                Spacer()

                if cameraState == .checking {
                    ProgressView()
                        .tint(.white)
                } else if cameraState != .ready {
                    cameraFallbackCard
                }

                Spacer()

                if let warningBannerMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(KosFlowColors.semanticWarning)
                        Text(warningBannerMessage)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color.white)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        Capsule()
                            .fill(Color(hex: 0x1C1F26).opacity(0.92))
                            .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    )
                    .padding(.horizontal, 24)
                    .padding(.bottom, 14)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if cameraState == .ready {
                    VStack(spacing: 14) {
                        Text("Arahkan kamera ke QR undangan grup KosFlow")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.90))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)

                        bottomGalleryControl
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .task {
            await resolveCameraAvailability()
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task { await scanSelectedPhoto(newItem) }
        }
    }

    @ViewBuilder
    private var backgroundStage: some View {
        if cameraState == .ready {
            ZStack {
                CameraQRScannerRepresentable(
                    isTorchOn: $isTorchOn,
                    hasTorch: $hasTorch,
                    onPayloadScanned: { payload in
                        handleScannedPayload(payload)
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()

                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [Color.black.opacity(0.45), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 150)

                    Spacer()

                    LinearGradient(
                        colors: [Color.clear, Color.black.opacity(0.55)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 190)
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }
        } else {
            Color(hex: 0x111318)
                .ignoresSafeArea()
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 38, height: 38)
                    .background(Color.white.opacity(0.14))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Tutup scanner")

            Spacer()

            Text("Scan QR Grup")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.white)

            Spacer()

            if cameraState == .ready && hasTorch {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    isTorchOn.toggle()
                } label: {
                    Image(systemName: isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isTorchOn ? KosFlowColors.semanticWarning : Color.white)
                        .frame(width: 38, height: 38)
                        .background(isTorchOn ? Color.white.opacity(0.24) : Color.white.opacity(0.14))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isTorchOn ? "Matikan senter" : "Nyalakan senter")
            } else {
                Color.clear.frame(width: 38, height: 38)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    private var viewfinderOverlay: some View {
        VStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Color.white.opacity(0.92), lineWidth: 2.5)
                    .frame(width: 246, height: 246)
            }

            Text("Arahkan kamera ke QR undangan grup KosFlow")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.88))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
    }

    private var cameraFallbackCard: some View {
        VStack(spacing: 16) {
            Circle()
                .fill(Color.white.opacity(0.10))
                .frame(width: 68, height: 68)
                .overlay(
                    Image(systemName: cameraState == .denied ? "camera.fill.badge.ellipsis" : "qrcode.viewfinder")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(Color.white)
                )

            Text(cameraState == .denied ? "Akses Kamera Ditolak" : "Kamera Tidak Tersedia")
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(Color.white)

            Text(
                cameraState == .denied
                    ? "Izinkan akses kamera di Pengaturan untuk memindai QR, atau pilih gambar QR langsung dari Galeri."
                    : "Perangkat ini tidak memiliki kamera aktif. Pilih gambar QR undangan grup langsung dari Galeri."
            )
            .font(.system(size: 13.5))
            .foregroundStyle(Color.white.opacity(0.72))
            .multilineTextAlignment(.center)

            VStack(spacing: 10) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    HStack(spacing: 8) {
                        if isProcessingImage {
                            ProgressView().tint(Color.white)
                        } else {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        Text("Pilih QR dari Galeri")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(KosFlowColors.accentPrimary)
                    )
                }
                .disabled(isProcessingImage)

                if cameraState == .denied {
                    Button {
                        if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                            openURL(settingsURL)
                        }
                    } label: {
                        Text("Buka Pengaturan")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color.white.opacity(0.12))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: 340)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(hex: 0x1C1F26))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.white.opacity(0.10), lineWidth: 1)
                )
        )
        .padding(.horizontal, 24)
    }

    private var bottomGalleryControl: some View {
        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
            HStack(spacing: 8) {
                if isProcessingImage {
                    ProgressView().tint(Color.white)
                } else {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 14, weight: .semibold))
                }
                Text("Pilih dari Galeri")
                    .font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 18)
            .frame(height: 44)
            .background(
                Capsule()
                    .fill(Color.white.opacity(0.16))
                    .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
            )
        }
        .disabled(isProcessingImage)
        .padding(.bottom, 32)
    }

    private func resolveCameraAvailability() async {
        guard AVCaptureDevice.default(for: .video) != nil else {
            cameraState = .unavailable
            return
        }

        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .authorized:
            cameraState = .ready
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            cameraState = granted ? .ready : .denied
        case .denied, .restricted:
            cameraState = .denied
        @unknown default:
            cameraState = .unavailable
        }
    }

    private func handleScannedPayload(_ payload: String) {
        guard !didDeliverValidCode else { return }

        if let inviteCode = GroupQRHelper.parseInviteCode(from: payload) {
            deliverValidCode(inviteCode)
            return
        }

        let now = Date()
        if payload == lastRejectedPayload && now.timeIntervalSince(lastRejectedAt) < 2.2 {
            return
        }
        lastRejectedPayload = payload
        lastRejectedAt = now
        showTransientWarning("QR ini bukan undangan grup KosFlow")
    }

    private func scanSelectedPhoto(_ item: PhotosPickerItem) async {
        isProcessingImage = true
        defer {
            isProcessingImage = false
            selectedPhotoItem = nil
        }

        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data)
        else {
            showTransientWarning("Gambar tidak dapat dibaca")
            return
        }

        let detectedCode = await Task.detached(priority: .userInitiated) {
            GroupQRHelper.detectInviteCode(in: image)
        }.value

        if let inviteCode = detectedCode {
            deliverValidCode(inviteCode)
        } else {
            showTransientWarning("QR ini bukan undangan grup KosFlow")
        }
    }

    private func deliverValidCode(_ inviteCode: String) {
        guard !didDeliverValidCode else { return }
        didDeliverValidCode = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
        onCodeDetected(inviteCode)
    }

    private func showTransientWarning(_ message: String) {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        withAnimation(.easeInOut(duration: 0.2)) {
            warningBannerMessage = message
        }
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            if warningBannerMessage == message {
                withAnimation(.easeInOut(duration: 0.2)) {
                    warningBannerMessage = nil
                }
            }
        }
    }
}

private struct ViewfinderCutoutMask: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        let boxSize: CGFloat = 246
        let cutoutRect = CGRect(
            x: (rect.width - boxSize) / 2,
            y: (rect.height - boxSize) / 2,
            width: boxSize,
            height: boxSize
        )
        path.addRoundedRect(in: cutoutRect, cornerSize: CGSize(width: 24, height: 24))
        return path
    }
}

// MARK: - VisionKit DataScanner / AVFoundation Camera Representable

private struct CameraQRScannerRepresentable: UIViewControllerRepresentable {
    @Binding var isTorchOn: Bool
    @Binding var hasTorch: Bool
    let onPayloadScanned: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPayloadScanned: onPayloadScanned)
    }

    func makeUIViewController(context: Context) -> UIViewController {
        if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
            let container = VisionKitQRContainerViewController()
            container.onQRPayload = { [weak coordinator = context.coordinator] payload in
                coordinator?.didDetectQRPayload(payload)
            }
            return container
        }

        let controller = ScannerContainerViewController()
        controller.delegate = context.coordinator
        context.coordinator.controller = controller
        return controller
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        context.coordinator.onPayloadScanned = onPayloadScanned

        if let visionController = uiViewController as? VisionKitQRContainerViewController {
            if context.coordinator.lastTorchOn != isTorchOn {
                context.coordinator.lastTorchOn = isTorchOn
                visionController.setTorch(enabled: isTorchOn)
            }
            DispatchQueue.main.async {
                if hasTorch != visionController.deviceHasTorch {
                    hasTorch = visionController.deviceHasTorch
                }
            }
        } else if let avController = uiViewController as? ScannerContainerViewController {
            if context.coordinator.lastTorchOn != isTorchOn {
                context.coordinator.lastTorchOn = isTorchOn
                avController.setTorch(enabled: isTorchOn)
            }
            DispatchQueue.main.async {
                if hasTorch != avController.deviceHasTorch {
                    hasTorch = avController.deviceHasTorch
                }
            }
        }
    }

    static func dismantleUIViewController(_ uiViewController: UIViewController, coordinator: Coordinator) {
        if let visionController = uiViewController as? VisionKitQRContainerViewController {
            visionController.stopAndCleanup()
        } else if let avController = uiViewController as? ScannerContainerViewController {
            avController.setTorch(enabled: false)
        }
    }

    final class Coordinator: NSObject, ScannerContainerViewControllerDelegate {
        var lastTorchOn: Bool = false
        var onPayloadScanned: (String) -> Void
        weak var controller: ScannerContainerViewController?

        init(onPayloadScanned: @escaping (String) -> Void) {
            self.onPayloadScanned = onPayloadScanned
        }

        func didDetectQRPayload(_ payload: String) {
            onPayloadScanned(payload)
        }
    }
}

private final class VisionKitQRContainerViewController: UIViewController, DataScannerViewControllerDelegate {
    var onQRPayload: (@MainActor @Sendable (String) -> Void)?
    private var scannerVC: DataScannerViewController?
    private let videoDevice = AVCaptureDevice.default(for: .video)

    var deviceHasTorch: Bool {
        videoDevice?.hasTorch ?? false
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: false,
            isHighlightingEnabled: false
        )
        scanner.delegate = self
        addChild(scanner)
        scanner.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scanner.view)
        NSLayoutConstraint.activate([
            scanner.view.topAnchor.constraint(equalTo: view.topAnchor),
            scanner.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scanner.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scanner.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        scanner.didMove(toParent: self)
        self.scannerVC = scanner
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        try? scannerVC?.startScanning()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopAndCleanup()
    }

    func stopAndCleanup() {
        setTorch(enabled: false)
        scannerVC?.stopScanning()
    }

    func setTorch(enabled: Bool) {
        guard let device = videoDevice, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = enabled ? .on : .off
            device.unlockForConfiguration()
        } catch {
            // Ignore torch failure gracefully
        }
    }

    nonisolated func dataScanner(
        _ dataScanner: DataScannerViewController,
        didAdd addedItems: [RecognizedItem],
        allItems: [RecognizedItem]
    ) {
        for item in addedItems {
            if case .barcode(let barcode) = item,
               let payload = barcode.payloadStringValue {
                Task { @MainActor [weak self] in
                    self?.onQRPayload?(payload)
                }
                return
            }
        }
    }
}

@MainActor
private protocol ScannerContainerViewControllerDelegate: AnyObject {
    func didDetectQRPayload(_ payload: String)
}

private final class ScannerContainerViewController: UIViewController {
    weak var delegate: ScannerContainerViewControllerDelegate?
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.kosflow.qr.camera")
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var videoDevice: AVCaptureDevice?
    private var isConfigured = false

    var deviceHasTorch: Bool {
        videoDevice?.hasTorch ?? false
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        configureCaptureSession()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let captureSession = session
        sessionQueue.async {
            if !captureSession.isRunning {
                captureSession.startRunning()
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        setTorch(enabled: false)
        let captureSession = session
        sessionQueue.async {
            if captureSession.isRunning {
                captureSession.stopRunning()
            }
        }
    }

    func setTorch(enabled: Bool) {
        guard let device = videoDevice, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = enabled ? .on : .off
            device.unlockForConfiguration()
        } catch {
            // Ignore torch failure gracefully
        }
    }

    private func configureCaptureSession() {
        guard !isConfigured,
              let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input)
        else {
            return
        }

        videoDevice = device
        session.beginConfiguration()
        session.addInput(input)

        let metadataOutput = AVCaptureMetadataOutput()
        if session.canAddOutput(metadataOutput) {
            session.addOutput(metadataOutput)
            metadataOutput.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
            if metadataOutput.availableMetadataObjectTypes.contains(.qr) {
                metadataOutput.metadataObjectTypes = [.qr]
            }
        }
        session.commitConfiguration()

        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        view.layer.addSublayer(preview)
        previewLayer = preview
        isConfigured = true
    }
}

extension ScannerContainerViewController: AVCaptureMetadataOutputObjectsDelegate {
    nonisolated func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard let readable = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              readable.type == .qr,
              let payload = readable.stringValue
        else {
            return
        }

        Task { @MainActor [weak self] in
            self?.delegate?.didDetectQRPayload(payload)
        }
    }
}
