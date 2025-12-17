//
//  CameraViewModel.swift
//  MuonCamera
//
//  Created by 高橋直希 on 2025/12/17.
//

import SwiftUI
import Combine
import UIKit

class CameraViewModel: ObservableObject {
    @Published var cameraManager = CameraManager()
    @Published var lastScale: CGFloat = 1.0
    @Published var recordingStartTime: Date?
    @Published var timerCountdown: Int = 0

    private var recordingTimer: Timer?
    private var countdownTimer: Timer?
    private var cancellables = Set<AnyCancellable>()
    @Published var recordingDuration: TimeInterval = 0

    private let settings = SettingsManager.shared
    private let hapticFeedback = UIImpactFeedbackGenerator(style: .medium)

    var zoomOptions: [ZoomOption] {
        cameraManager.availableZoomOptions
    }

    init() {
        // Forward CameraManager changes to trigger view updates
        cameraManager.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        // Prepare haptic feedback
        hapticFeedback.prepare()
    }

    var recordingTimeString: String {
        let minutes = Int(recordingDuration) / 60
        let seconds = Int(recordingDuration) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    var zoomDisplayString: String {
        let zoom = cameraManager.currentZoomFactor
        if zoom < 1.0 {
            return String(format: "%.1fx", zoom)
        } else if zoom == floor(zoom) {
            return String(format: "%.0fx", zoom)
        } else {
            return String(format: "%.1fx", zoom)
        }
    }

    func capturePhoto() {
        let timerDuration = settings.timerDuration.rawValue

        if timerDuration > 0 {
            // Start countdown
            timerCountdown = timerDuration
            countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
                guard let self = self else {
                    timer.invalidate()
                    return
                }

                DispatchQueue.main.async {
                    self.timerCountdown -= 1

                    if self.timerCountdown <= 0 {
                        timer.invalidate()
                        self.countdownTimer = nil
                        self.performCapture()
                    }
                }
            }
        } else {
            performCapture()
        }
    }

    private func performCapture() {
        // Haptic feedback
        if settings.hapticFeedback {
            hapticFeedback.impactOccurred()
        }

        cameraManager.capturePhoto()
    }

    func cancelTimer() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        timerCountdown = 0
    }

    func toggleRecording() {
        if cameraManager.isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    func startRecording() {
        cameraManager.startRecording()
        recordingStartTime = Date()
        recordingDuration = 0

        recordingTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self, let startTime = self.recordingStartTime else { return }
            DispatchQueue.main.async {
                self.recordingDuration = Date().timeIntervalSince(startTime)
            }
        }
    }

    func stopRecording() {
        cameraManager.stopRecording()
        recordingTimer?.invalidate()
        recordingTimer = nil
        recordingStartTime = nil
        recordingDuration = 0
    }

    func switchCamera() {
        cameraManager.switchCamera()
    }

    func openPhotosApp() {
        cameraManager.openPhotosApp()
    }

    func setZoom(_ factor: CGFloat) {
        cameraManager.setZoom(factor)
    }

    func isZoomSelected(_ factor: CGFloat) -> Bool {
        let current = cameraManager.currentZoomFactor
        let tolerance: CGFloat = 0.1
        return abs(current - factor) < tolerance
    }
}
