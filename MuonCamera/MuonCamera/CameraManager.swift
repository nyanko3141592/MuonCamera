//
//  CameraManager.swift
//  MuonCamera
//
//  Created by 高橋直希 on 2025/12/17.
//

import AVFoundation
import UIKit
import Combine
import Photos

enum CaptureMode {
    case photo
    case video
}

enum FlashMode: String, CaseIterable {
    case auto
    case on
    case off

    var next: FlashMode {
        switch self {
        case .auto: return .on
        case .on: return .off
        case .off: return .auto
        }
    }
}

// Zoom option for UI
struct ZoomOption: Equatable {
    let label: String
    let factor: CGFloat
}

class CameraManager: NSObject, ObservableObject {
    @Published var captureSession = AVCaptureSession()
    @Published var isCameraAuthorized = false
    @Published var permissionDenied = false
    @Published var lastPhotoThumbnail: UIImage?
    @Published var showFlash = false
    @Published var captureMode: CaptureMode = .photo
    @Published var isRecording = false
    @Published var currentZoomFactor: CGFloat = 1.0
    @Published var minZoomFactor: CGFloat = 1.0
    @Published var maxZoomFactor: CGFloat = 10.0
    @Published var flashMode: FlashMode = .off
    @Published var availableZoomOptions: [ZoomOption] = []
    @Published var isFocusing = false
    @Published var focusPoint: CGPoint = .zero
    @Published var isPinching = false

    private let settings = SettingsManager.shared

    var flashModeIcon: String {
        switch flashMode {
        case .auto: return "bolt.badge.automatic"
        case .on: return "bolt.fill"
        case .off: return "bolt.slash"
        }
    }

    func toggleFlashMode() {
        flashMode = flashMode.next
    }

    private var videoOutput = AVCaptureVideoDataOutput()
    private var movieOutput = AVCaptureMovieFileOutput()
    private var audioInput: AVCaptureDeviceInput?
    private var currentDevice: AVCaptureDevice?
    private let sessionQueue = DispatchQueue(label: "camera.session.queue")
    private var shouldCaptureNextFrame = false
    private var isSetup = false
    private var isBackCamera = true

    override init() {
        super.init()
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        self.isCameraAuthorized = (status == .authorized)
        self.permissionDenied = (status == .denied || status == .restricted)

        fetchLastPhotoFromLibrary()
    }

    func checkCameraPermission() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)

        switch status {
        case .authorized:
            DispatchQueue.main.async {
                self.isCameraAuthorized = true
                self.permissionDenied = false
            }
            if !isSetup {
                setupCamera()
            }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.isCameraAuthorized = granted
                    self?.permissionDenied = !granted
                    if granted {
                        self?.setupCamera()
                    }
                }
            }
        case .denied, .restricted:
            DispatchQueue.main.async {
                self.isCameraAuthorized = false
                self.permissionDenied = true
            }
        @unknown default:
            DispatchQueue.main.async {
                self.isCameraAuthorized = false
                self.permissionDenied = true
            }
        }
    }

    func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    func setupCamera() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            guard !self.isSetup else { return }

            self.isSetup = true
            self.captureSession.beginConfiguration()

            // Set resolution based on settings
            let preset: AVCaptureSession.Preset = self.settings.resolution == .high ? .high : .medium
            self.captureSession.sessionPreset = preset

            // Try to get the best multi-camera device for full zoom range
            let device = self.getBestBackCameraDevice()

            guard let device = device else {
                self.captureSession.commitConfiguration()
                return
            }

            self.currentDevice = device
            self.isBackCamera = true

            do {
                let input = try AVCaptureDeviceInput(device: device)

                if self.captureSession.canAddInput(input) {
                    self.captureSession.addInput(input)
                }

                // Audio input for video recording
                if let audioDevice = AVCaptureDevice.default(for: .audio) {
                    let audioInput = try AVCaptureDeviceInput(device: audioDevice)
                    if self.captureSession.canAddInput(audioInput) {
                        self.captureSession.addInput(audioInput)
                        self.audioInput = audioInput
                    }
                }

                // Video data output for photo capture
                self.videoOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "video.output.queue"))
                self.videoOutput.alwaysDiscardsLateVideoFrames = true
                self.videoOutput.videoSettings = [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
                ]

                if self.captureSession.canAddOutput(self.videoOutput) {
                    self.captureSession.addOutput(self.videoOutput)
                }

                // Movie file output for video recording
                if self.captureSession.canAddOutput(self.movieOutput) {
                    self.captureSession.addOutput(self.movieOutput)
                }

                if let connection = self.videoOutput.connection(with: .video) {
                    if connection.isVideoRotationAngleSupported(90) {
                        connection.videoRotationAngle = 90
                    }
                }

                if let movieConnection = self.movieOutput.connection(with: .video) {
                    if movieConnection.isVideoRotationAngleSupported(90) {
                        movieConnection.videoRotationAngle = 90
                    }
                }

                self.captureSession.commitConfiguration()
                self.captureSession.startRunning()

                // Update zoom range and available options
                self.updateZoomRange(for: device)
                self.detectAvailableCameras()
            } catch {
                print("Error setting up camera: \(error.localizedDescription)")
                self.captureSession.commitConfiguration()
            }
        }
    }

    /// Get the best back camera device that supports full zoom range
    private func getBestBackCameraDevice() -> AVCaptureDevice? {
        // Priority: Triple > DualWide > Dual > Wide
        let deviceTypes: [AVCaptureDevice.DeviceType] = [
            .builtInTripleCamera,
            .builtInDualWideCamera,
            .builtInDualCamera,
            .builtInWideAngleCamera
        ]

        let discoverySession = AVCaptureDevice.DiscoverySession(
            deviceTypes: deviceTypes,
            mediaType: .video,
            position: .back
        )

        // Log available devices for debugging
        print("📷 Available back camera devices:")
        for device in discoverySession.devices {
            print("  - \(device.deviceType.rawValue): \(device.localizedName)")
            print("    Zoom range: \(device.minAvailableVideoZoomFactor) - \(device.maxAvailableVideoZoomFactor)")
        }

        let selected = discoverySession.devices.first
        print("📷 Selected device: \(selected?.localizedName ?? "none")")

        return selected
    }

    private func detectAvailableCameras() {
        guard let device = currentDevice else {
            print("📷 detectAvailableCameras: No current device")
            return
        }

        var options: [ZoomOption] = []
        let minZoom = device.minAvailableVideoZoomFactor
        let maxZoom = min(device.maxAvailableVideoZoomFactor, 16.0)

        print("📷 Device: \(device.localizedName)")
        print("📷 Device type: \(device.deviceType.rawValue)")
        print("📷 Zoom range: \(minZoom) - \(maxZoom)")

        // Check what zoom levels are available based on device capabilities
        // Standard zoom levels: 0.5, 1, 2, 4, 8

        // 0.5x - Ultra wide (if available)
        if minZoom <= 0.5 {
            options.append(ZoomOption(label: ".5", factor: 0.5))
            print("📷 Adding 0.5x option")
        }

        // 1x - Wide (always available)
        options.append(ZoomOption(label: "1x", factor: 1.0))
        print("📷 Adding 1x option")

        // 2x
        if maxZoom >= 2.0 {
            options.append(ZoomOption(label: "2", factor: 2.0))
            print("📷 Adding 2x option")
        }

        // 4x
        if maxZoom >= 4.0 {
            options.append(ZoomOption(label: "4", factor: 4.0))
            print("📷 Adding 4x option")
        }

        // 8x
        if maxZoom >= 8.0 {
            options.append(ZoomOption(label: "8", factor: 8.0))
            print("📷 Adding 8x option")
        }

        print("📷 Final options: \(options.map { $0.label })")

        DispatchQueue.main.async { [weak self] in
            self?.availableZoomOptions = options
            self?.minZoomFactor = minZoom
            self?.maxZoomFactor = maxZoom
        }
    }

    private func updateZoomRange(for device: AVCaptureDevice) {
        DispatchQueue.main.async { [weak self] in
            self?.minZoomFactor = device.minAvailableVideoZoomFactor
            self?.maxZoomFactor = min(device.maxAvailableVideoZoomFactor, 10.0)
            self?.currentZoomFactor = device.videoZoomFactor
        }
    }

    func setZoom(_ factor: CGFloat) {
        guard let device = currentDevice else { return }

        sessionQueue.async { [weak self] in
            guard let self = self else { return }

            let zoomFactor = max(self.minZoomFactor, min(factor, self.maxZoomFactor))

            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = zoomFactor
                device.unlockForConfiguration()

                DispatchQueue.main.async {
                    self.currentZoomFactor = zoomFactor
                }
            } catch {
                print("Error setting zoom: \(error.localizedDescription)")
            }
        }
    }

    func capturePhoto() {
        // Check if we should use torch for flash
        let shouldUseTorch = (flashMode == .on || flashMode == .auto) && isBackCamera

        if shouldUseTorch {
            // Turn on torch before capture
            enableTorch(true)
        }

        DispatchQueue.main.async {
            self.showFlash = true
        }
        shouldCaptureNextFrame = true
    }

    private func enableTorch(_ enable: Bool) {
        guard let device = currentDevice, device.hasTorch else { return }

        sessionQueue.async {
            do {
                try device.lockForConfiguration()
                if enable {
                    try device.setTorchModeOn(level: 1.0)
                } else {
                    device.torchMode = .off
                }
                device.unlockForConfiguration()
            } catch {
                print("Error setting torch: \(error.localizedDescription)")
            }
        }
    }

    func focus(at point: CGPoint, in viewSize: CGSize) {
        guard let device = currentDevice else { return }

        // Convert point to device coordinates (0-1 range)
        let focusX = point.y / viewSize.height
        let focusY = 1.0 - point.x / viewSize.width
        let focusPoint = CGPoint(x: focusX, y: focusY)

        sessionQueue.async { [weak self] in
            guard let self = self else { return }

            do {
                try device.lockForConfiguration()

                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = focusPoint
                    device.focusMode = .autoFocus
                }

                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = focusPoint
                    device.exposureMode = .autoExpose
                }

                device.unlockForConfiguration()

                DispatchQueue.main.async {
                    self.focusPoint = point
                    self.isFocusing = true

                    // Hide focus indicator after delay
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                        self.isFocusing = false
                    }
                }
            } catch {
                print("Error focusing: \(error.localizedDescription)")
            }
        }
    }

    func startRecording() {
        guard !isRecording else { return }

        sessionQueue.async { [weak self] in
            guard let self = self else { return }

            let outputURL = self.getVideoOutputURL()

            if let movieConnection = self.movieOutput.connection(with: .video) {
                if movieConnection.isVideoRotationAngleSupported(90) {
                    movieConnection.videoRotationAngle = 90
                }
            }

            self.movieOutput.startRecording(to: outputURL, recordingDelegate: self)

            DispatchQueue.main.async {
                self.isRecording = true
            }
        }
    }

    func stopRecording() {
        guard isRecording else { return }

        sessionQueue.async { [weak self] in
            self?.movieOutput.stopRecording()
        }
    }

    private func getVideoOutputURL() -> URL {
        let tempDir = FileManager.default.temporaryDirectory
        let fileName = "video_\(Date().timeIntervalSince1970).mov"
        return tempDir.appendingPathComponent(fileName)
    }

    func switchCamera() {
        sessionQueue.async { [weak self] in
            guard let self = self,
                  let currentInput = self.captureSession.inputs.compactMap({ $0 as? AVCaptureDeviceInput }).first(where: { $0.device.hasMediaType(.video) }) else { return }

            self.captureSession.beginConfiguration()
            self.captureSession.removeInput(currentInput)

            let newPosition: AVCaptureDevice.Position = currentInput.device.position == .back ? .front : .back

            // Use best camera device for back, simple wide angle for front
            let newDevice: AVCaptureDevice?
            if newPosition == .back {
                newDevice = self.getBestBackCameraDevice()
            } else {
                newDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            }

            guard let newDevice = newDevice else {
                self.captureSession.addInput(currentInput)
                self.captureSession.commitConfiguration()
                return
            }

            do {
                let newInput = try AVCaptureDeviceInput(device: newDevice)

                if self.captureSession.canAddInput(newInput) {
                    self.captureSession.addInput(newInput)
                    self.currentDevice = newDevice
                    self.isBackCamera = (newPosition == .back)

                    if let connection = self.videoOutput.connection(with: .video) {
                        if connection.isVideoRotationAngleSupported(90) {
                            connection.videoRotationAngle = 90
                        }
                        if newPosition == .front && connection.isVideoMirroringSupported {
                            connection.isVideoMirrored = self.settings.mirrorFrontCamera
                        }
                    }

                    if let movieConnection = self.movieOutput.connection(with: .video) {
                        if movieConnection.isVideoRotationAngleSupported(90) {
                            movieConnection.videoRotationAngle = 90
                        }
                        if newPosition == .front && movieConnection.isVideoMirroringSupported {
                            movieConnection.isVideoMirrored = self.settings.mirrorFrontCamera
                        }
                    }

                    // Update zoom range for new device
                    self.updateZoomRange(for: newDevice)

                    // Update zoom options based on camera
                    if newPosition == .back {
                        self.detectAvailableCameras()
                    } else {
                        // Front camera: only 1x available
                        DispatchQueue.main.async {
                            self.availableZoomOptions = [ZoomOption(label: "1x", factor: 1.0)]
                            self.setZoom(1.0)
                        }
                    }
                } else {
                    self.captureSession.addInput(currentInput)
                }

                self.captureSession.commitConfiguration()
            } catch {
                print("Error switching camera: \(error.localizedDescription)")
                self.captureSession.addInput(currentInput)
                self.captureSession.commitConfiguration()
            }
        }
    }

    func stopSession() {
        sessionQueue.async { [weak self] in
            if self?.captureSession.isRunning == true {
                self?.captureSession.stopRunning()
            }
        }
    }

    func startSession() {
        sessionQueue.async { [weak self] in
            if self?.captureSession.isRunning == false {
                self?.captureSession.startRunning()
            }
        }
    }

    func openPhotosApp() {
        if let url = URL(string: "photos-redirect://") {
            UIApplication.shared.open(url)
        }
    }

    func fetchLastPhotoFromLibrary() {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)

        switch status {
        case .authorized, .limited:
            loadLastAsset()
        case .notDetermined:
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] newStatus in
                if newStatus == .authorized || newStatus == .limited {
                    self?.loadLastAsset()
                }
            }
        default:
            break
        }
    }

    private func loadLastAsset() {
        let fetchOptions = PHFetchOptions()
        fetchOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        fetchOptions.fetchLimit = 1

        // Fetch both images and videos
        let fetchResult = PHAsset.fetchAssets(with: fetchOptions)

        guard let lastAsset = fetchResult.firstObject else { return }

        let imageManager = PHImageManager.default()
        let targetSize = CGSize(width: 100, height: 100)
        let options = PHImageRequestOptions()
        options.isSynchronous = false
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact

        imageManager.requestImage(for: lastAsset, targetSize: targetSize, contentMode: .aspectFill, options: options) { [weak self] image, _ in
            DispatchQueue.main.async {
                self?.lastPhotoThumbnail = image
            }
        }
    }

    private func imageFromSampleBuffer(_ sampleBuffer: CMSampleBuffer) -> UIImage? {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return nil }

        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let context = CIContext()

        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else { return nil }

        return UIImage(cgImage: cgImage)
    }

    private func saveImageToPhotoLibrary(_ image: UIImage) {
        // 即座にサムネイルを更新
        let thumbnail = createThumbnail(from: image, size: CGSize(width: 100, height: 100))
        DispatchQueue.main.async { [weak self] in
            self?.lastPhotoThumbnail = thumbnail
        }

        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.creationRequestForAsset(from: image)
        }) { [weak self] success, error in
            if success {
                // 保存完了後、ライブラリから正式なサムネイルを取得
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    self?.fetchLastPhotoFromLibrary()
                }
            } else if let error = error {
                print("Error saving image: \(error.localizedDescription)")
            }
        }
    }

    private func saveVideoToPhotoLibrary(_ url: URL) {
        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }) { [weak self] success, error in
            // Clean up temp file
            try? FileManager.default.removeItem(at: url)

            if success {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    self?.fetchLastPhotoFromLibrary()
                }
            } else if let error = error {
                print("Error saving video: \(error.localizedDescription)")
            }
        }
    }

    private func createThumbnail(from image: UIImage, size: CGSize) -> UIImage? {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard shouldCaptureNextFrame else { return }
        shouldCaptureNextFrame = false

        // Turn off torch after capture
        enableTorch(false)

        guard let image = imageFromSampleBuffer(sampleBuffer) else { return }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.showFlash = false
        }

        saveImageToPhotoLibrary(image)
    }
}

extension CameraManager: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {
        DispatchQueue.main.async { [weak self] in
            self?.isRecording = true
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        DispatchQueue.main.async { [weak self] in
            self?.isRecording = false
        }

        if let error = error {
            print("Video recording error: \(error.localizedDescription)")
            try? FileManager.default.removeItem(at: outputFileURL)
            return
        }

        saveVideoToPhotoLibrary(outputFileURL)
    }
}
