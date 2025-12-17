//
//  SettingsManager.swift
//  MuonCamera
//
//  Created by 高橋直希 on 2025/12/17.
//

import Foundation
import SwiftUI
import Combine

enum PhotoResolution: String, CaseIterable {
    case high = "high"
    case medium = "medium"

    var displayName: String {
        switch self {
        case .high: return "高画質"
        case .medium: return "標準"
        }
    }
}

enum TimerDuration: Int, CaseIterable {
    case off = 0
    case three = 3
    case ten = 10

    var displayName: String {
        switch self {
        case .off: return "オフ"
        case .three: return "3秒"
        case .ten: return "10秒"
        }
    }
}

class SettingsManager: ObservableObject {
    static let shared = SettingsManager()

    private let defaults = UserDefaults.standard

    // Keys
    private enum Keys {
        static let showGrid = "showGrid"
        static let resolution = "resolution"
        static let saveLocation = "saveLocation"
        static let hapticFeedback = "hapticFeedback"
        static let timerDuration = "timerDuration"
        static let keepScreenOn = "keepScreenOn"
        static let mirrorFrontCamera = "mirrorFrontCamera"
    }

    // MARK: - Published Properties

    @Published var showGrid: Bool {
        didSet { defaults.set(showGrid, forKey: Keys.showGrid) }
    }

    @Published var resolution: PhotoResolution {
        didSet { defaults.set(resolution.rawValue, forKey: Keys.resolution) }
    }

    @Published var saveLocation: Bool {
        didSet { defaults.set(saveLocation, forKey: Keys.saveLocation) }
    }

    @Published var hapticFeedback: Bool {
        didSet { defaults.set(hapticFeedback, forKey: Keys.hapticFeedback) }
    }

    @Published var timerDuration: TimerDuration {
        didSet { defaults.set(timerDuration.rawValue, forKey: Keys.timerDuration) }
    }

    @Published var keepScreenOn: Bool {
        didSet {
            defaults.set(keepScreenOn, forKey: Keys.keepScreenOn)
            UIApplication.shared.isIdleTimerDisabled = keepScreenOn
        }
    }

    @Published var mirrorFrontCamera: Bool {
        didSet { defaults.set(mirrorFrontCamera, forKey: Keys.mirrorFrontCamera) }
    }

    // MARK: - Initialization

    private init() {
        // Load saved values or use defaults
        self.showGrid = defaults.bool(forKey: Keys.showGrid)

        if let resolutionRaw = defaults.string(forKey: Keys.resolution),
           let resolution = PhotoResolution(rawValue: resolutionRaw) {
            self.resolution = resolution
        } else {
            self.resolution = .high
        }

        self.saveLocation = defaults.object(forKey: Keys.saveLocation) as? Bool ?? false
        self.hapticFeedback = defaults.object(forKey: Keys.hapticFeedback) as? Bool ?? true

        if let timerRaw = defaults.object(forKey: Keys.timerDuration) as? Int,
           let timer = TimerDuration(rawValue: timerRaw) {
            self.timerDuration = timer
        } else {
            self.timerDuration = .off
        }

        self.keepScreenOn = defaults.object(forKey: Keys.keepScreenOn) as? Bool ?? true
        self.mirrorFrontCamera = defaults.object(forKey: Keys.mirrorFrontCamera) as? Bool ?? true

        // Apply screen timeout setting
        UIApplication.shared.isIdleTimerDisabled = self.keepScreenOn
    }

    // MARK: - Reset

    func resetToDefaults() {
        showGrid = false
        resolution = .high
        saveLocation = false
        hapticFeedback = true
        timerDuration = .off
        keepScreenOn = true
        mirrorFrontCamera = true
    }
}
