//
//  ContentView.swift
//  MuonCamera
//
//  Created by 高橋直希 on 2025/12/17.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = CameraViewModel()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSettings = false
    @ObservedObject private var settings = SettingsManager.shared

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.edgesIgnoringSafeArea(.all)

                if viewModel.cameraManager.isCameraAuthorized {
                    let safeAreaTop = max(geometry.safeAreaInsets.top, 59)
                    let safeAreaBottom = max(geometry.safeAreaInsets.bottom, 34)

                    VStack(spacing: 0) {
                        // Top safe area spacer (including Dynamic Island)
                        Color.black.frame(height: safeAreaTop)

                        // Top bar with controls
                        topBar

                        Spacer(minLength: 0)

                        // Camera preview
                        let previewSize = CGSize(width: geometry.size.width, height: geometry.size.width * 4 / 3)
                        ZStack {
                            CameraPreviewView(session: viewModel.cameraManager.captureSession)
                                .gesture(
                                    MagnificationGesture()
                                        .onChanged { value in
                                            if !viewModel.cameraManager.isPinching {
                                                viewModel.cameraManager.isPinching = true
                                            }
                                            let delta = value / viewModel.lastScale
                                            viewModel.lastScale = value
                                            let newZoom = viewModel.cameraManager.currentZoomFactor * delta
                                            viewModel.cameraManager.setZoom(newZoom)
                                        }
                                        .onEnded { _ in
                                            viewModel.lastScale = 1.0
                                            viewModel.cameraManager.isPinching = false
                                        }
                                )
                                .onTapGesture { location in
                                    viewModel.cameraManager.focus(at: location, in: previewSize)
                                }

                            // Grid overlay
                            if settings.showGrid {
                                GridOverlay()
                            }

                            // Focus indicator
                            if viewModel.cameraManager.isFocusing {
                                FocusIndicator()
                                    .position(viewModel.cameraManager.focusPoint)
                            }

                            // Flash overlay
                            if viewModel.cameraManager.showFlash {
                                Color.white
                                    .transition(.opacity)
                            }

                            // Timer countdown
                            if viewModel.timerCountdown > 0 {
                                Text("\(viewModel.timerCountdown)")
                                    .font(.system(size: 120, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                                    .shadow(color: .black.opacity(0.5), radius: 10)
                            }

                            // Zoom selector at bottom of preview
                            VStack {
                                Spacer()
                                zoomButtons
                                    .padding(.bottom, 12)
                            }
                        }
                        .frame(width: previewSize.width, height: previewSize.height)

                        Spacer(minLength: 0)

                        // Bottom area with shutter and controls
                        VStack(spacing: 0) {
                            // Shutter button
                            shutterButton
                                .padding(.vertical, 20)

                            // Bottom controls
                            bottomControls

                            // Bottom safe area
                            Color.black.frame(height: safeAreaBottom)
                        }
                        .background(Color.black)
                    }
                } else {
                    permissionDeniedView
                }
            }
        }
        .edgesIgnoringSafeArea(.all)
        .onAppear {
            viewModel.cameraManager.checkCameraPermission()
        }
        .onDisappear {
            viewModel.cameraManager.stopSession()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                viewModel.cameraManager.checkCameraPermission()
                viewModel.cameraManager.fetchLastPhotoFromLibrary()
            }
        }
        .statusBar(hidden: true)
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
    }

    // MARK: - Top Bar
    private var topBar: some View {
        ZStack {
            // Recording time in center
            if viewModel.cameraManager.isRecording {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 8, height: 8)
                    Text(viewModel.recordingTimeString)
                        .font(.system(size: 17, weight: .medium, design: .monospaced))
                        .foregroundColor(.white)
                }
            }

            HStack {
                Spacer()

                // Flash and Settings buttons
                HStack(spacing: 0) {
                    // Flash button
                    Button(action: {
                        viewModel.cameraManager.toggleFlashMode()
                    }) {
                        Image(systemName: viewModel.cameraManager.flashModeIcon)
                            .font(.system(size: 16))
                            .foregroundColor(viewModel.cameraManager.flashMode == .on ? .yellow : .white)
                            .frame(width: 44, height: 36)
                    }

                    // Divider
                    Rectangle()
                        .fill(Color.white.opacity(0.3))
                        .frame(width: 1, height: 20)

                    // Settings button
                    Button(action: {
                        showSettings = true
                    }) {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 16))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 36)
                    }
                }
                .background(Color.gray.opacity(0.4))
                .clipShape(Capsule())
                .padding(.trailing, 16)
            }
        }
        .frame(height: 50)
        .background(Color.black)
    }

    // MARK: - Zoom Buttons
    private var zoomButtons: some View {
        HStack(spacing: 6) {
            // Show current zoom during pinch
            if viewModel.cameraManager.isPinching {
                Text(viewModel.zoomDisplayString)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.yellow)
                    .frame(width: 50, height: 40)
                    .background(
                        Circle()
                            .fill(Color.black.opacity(0.6))
                    )
            } else {
                ForEach(viewModel.zoomOptions, id: \.label) { option in
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            viewModel.setZoom(option.factor)
                        }
                    }) {
                        Text(option.label)
                            .font(.system(size: 13, weight: viewModel.isZoomSelected(option.factor) ? .bold : .medium))
                            .foregroundColor(viewModel.isZoomSelected(option.factor) ? .yellow : .white)
                            .frame(width: 40, height: 40)
                            .background(
                                Circle()
                                    .fill(Color.black.opacity(viewModel.isZoomSelected(option.factor) ? 0.6 : 0.4))
                            )
                    }
                }
            }
        }
        .animation(.easeInOut(duration: 0.15), value: viewModel.cameraManager.isPinching)
    }

    // MARK: - Shutter Button
    private var shutterButton: some View {
        Button(action: {
            if viewModel.cameraManager.captureMode == .photo {
                viewModel.capturePhoto()
            } else {
                viewModel.toggleRecording()
            }
        }) {
            ZStack {
                // Outer ring
                Circle()
                    .stroke(Color.white, lineWidth: 5)
                    .frame(width: 68, height: 68)

                // Inner content
                if viewModel.cameraManager.captureMode == .photo {
                    // Photo mode: white circle
                    Circle()
                        .fill(Color.white)
                        .frame(width: 54, height: 54)
                } else {
                    // Video mode
                    if viewModel.cameraManager.isRecording {
                        // Recording: red rounded square
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.red)
                            .frame(width: 28, height: 28)
                    } else {
                        // Not recording: red circle
                        Circle()
                            .fill(Color.red)
                            .frame(width: 54, height: 54)
                    }
                }
            }
        }
    }

    // MARK: - Bottom Controls
    private var bottomControls: some View {
        HStack(alignment: .center) {
            // Thumbnail
            thumbnailButton
                .frame(width: 60)

            Spacer()

            // Mode selector
            modeSelector

            Spacer()

            // Camera switch button
            cameraSwitchButton
                .frame(width: 60)
        }
        .padding(.horizontal, 24)
        .frame(height: 60)
    }

    // MARK: - Thumbnail Button
    private var thumbnailButton: some View {
        Button(action: {
            viewModel.openPhotosApp()
        }) {
            if let thumbnail = viewModel.cameraManager.lastPhotoThumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 46, height: 46)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.4), lineWidth: 2)
                    )
            } else {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 46, height: 46)
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.4), lineWidth: 2)
                    )
            }
        }
    }

    // MARK: - Mode Selector
    private var modeSelector: some View {
        HStack(spacing: 20) {
            Button(action: {
                guard !viewModel.cameraManager.isRecording else { return }
                withAnimation(.easeInOut(duration: 0.15)) {
                    viewModel.cameraManager.captureMode = .video
                }
            }) {
                Text("ビデオ")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(viewModel.cameraManager.captureMode == .video ? .yellow : .white.opacity(0.5))
            }
            .disabled(viewModel.cameraManager.isRecording)

            Button(action: {
                guard !viewModel.cameraManager.isRecording else { return }
                withAnimation(.easeInOut(duration: 0.15)) {
                    viewModel.cameraManager.captureMode = .photo
                }
            }) {
                Text("写真")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(viewModel.cameraManager.captureMode == .photo ? .yellow : .white.opacity(0.5))
            }
            .disabled(viewModel.cameraManager.isRecording)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(Color.gray.opacity(0.3))
        )
    }

    // MARK: - Camera Switch Button
    private var cameraSwitchButton: some View {
        Button(action: {
            viewModel.switchCamera()
        }) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 22, weight: .medium))
                .foregroundColor(.white)
                .frame(width: 42, height: 42)
                .background(
                    Circle()
                        .fill(Color.gray.opacity(0.3))
                )
        }
        .disabled(viewModel.cameraManager.isRecording)
        .opacity(viewModel.cameraManager.isRecording ? 0.4 : 1.0)
    }

    // MARK: - Permission Denied View
    private var permissionDeniedView: some View {
        VStack(spacing: 20) {
            Image(systemName: "camera.fill")
                .font(.system(size: 60))
                .foregroundColor(.gray)

            Text("カメラへのアクセスが必要です")
                .font(.headline)
                .foregroundColor(.white)

            Text("設定アプリでカメラのアクセスを許可してください")
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            if viewModel.cameraManager.permissionDenied {
                Button(action: {
                    viewModel.cameraManager.openSettings()
                }) {
                    Text("設定を開く")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(Color.blue)
                        .cornerRadius(8)
                }
                .padding(.top, 10)
            }
        }
    }
}

// MARK: - Focus Indicator
struct FocusIndicator: View {
    @State private var scale: CGFloat = 1.5
    @State private var opacity: Double = 1.0

    var body: some View {
        Rectangle()
            .stroke(Color.yellow, lineWidth: 1.5)
            .frame(width: 70, height: 70)
            .scaleEffect(scale)
            .opacity(opacity)
            .onAppear {
                withAnimation(.easeOut(duration: 0.2)) {
                    scale = 1.0
                }
                withAnimation(.easeInOut(duration: 0.3).delay(0.5)) {
                    opacity = 0.5
                }
            }
    }
}

// MARK: - Grid Overlay
struct GridOverlay: View {
    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height

            Path { path in
                // Vertical lines
                path.move(to: CGPoint(x: width / 3, y: 0))
                path.addLine(to: CGPoint(x: width / 3, y: height))
                path.move(to: CGPoint(x: width * 2 / 3, y: 0))
                path.addLine(to: CGPoint(x: width * 2 / 3, y: height))

                // Horizontal lines
                path.move(to: CGPoint(x: 0, y: height / 3))
                path.addLine(to: CGPoint(x: width, y: height / 3))
                path.move(to: CGPoint(x: 0, y: height * 2 / 3))
                path.addLine(to: CGPoint(x: width, y: height * 2 / 3))
            }
            .stroke(Color.white.opacity(0.5), lineWidth: 0.5)
        }
    }
}

// MARK: - Settings View
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var settings = SettingsManager.shared

    var body: some View {
        NavigationView {
            List {
                // カメラ設定
                Section(header: Text("カメラ")) {
                    // グリッド表示
                    Toggle(isOn: $settings.showGrid) {
                        HStack {
                            Image(systemName: "grid")
                                .foregroundColor(.blue)
                                .frame(width: 24)
                            Text("グリッド表示")
                        }
                    }

                    // 解像度
                    NavigationLink {
                        ResolutionPickerView(selection: $settings.resolution)
                    } label: {
                        HStack {
                            Image(systemName: "camera")
                                .foregroundColor(.blue)
                                .frame(width: 24)
                            Text("解像度")
                            Spacer()
                            Text(settings.resolution.displayName)
                                .foregroundColor(.gray)
                        }
                    }

                    // セルフタイマー
                    NavigationLink {
                        TimerPickerView(selection: $settings.timerDuration)
                    } label: {
                        HStack {
                            Image(systemName: "timer")
                                .foregroundColor(.blue)
                                .frame(width: 24)
                            Text("セルフタイマー")
                            Spacer()
                            Text(settings.timerDuration.displayName)
                                .foregroundColor(.gray)
                        }
                    }

                    // フロントカメラの反転
                    Toggle(isOn: $settings.mirrorFrontCamera) {
                        HStack {
                            Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                                .foregroundColor(.blue)
                                .frame(width: 24)
                            Text("フロントカメラ左右反転")
                        }
                    }
                }

                // 撮影設定
                Section(header: Text("撮影")) {
                    // 位置情報
                    Toggle(isOn: $settings.saveLocation) {
                        HStack {
                            Image(systemName: "location")
                                .foregroundColor(.blue)
                                .frame(width: 24)
                            Text("位置情報を保存")
                        }
                    }

                    // 触覚フィードバック
                    Toggle(isOn: $settings.hapticFeedback) {
                        HStack {
                            Image(systemName: "hand.tap")
                                .foregroundColor(.blue)
                                .frame(width: 24)
                            Text("撮影時の振動")
                        }
                    }
                }

                // 一般設定
                Section(header: Text("一般")) {
                    // 画面の自動ロック防止
                    Toggle(isOn: $settings.keepScreenOn) {
                        HStack {
                            Image(systemName: "sun.max")
                                .foregroundColor(.blue)
                                .frame(width: 24)
                            Text("画面を常にオン")
                        }
                    }
                }

                // 情報
                Section(header: Text("情報")) {
                    // 利用規約
                    Link(destination: URL(string: "https://takahashinaoki.github.io/MuonCamera/terms.html")!) {
                        HStack {
                            Image(systemName: "doc.text")
                                .foregroundColor(.blue)
                                .frame(width: 24)
                            Text("利用規約")
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                    }
                    .foregroundColor(.primary)

                    // プライバシーポリシー
                    Link(destination: URL(string: "https://takahashinaoki.github.io/MuonCamera/privacy.html")!) {
                        HStack {
                            Image(systemName: "hand.raised")
                                .foregroundColor(.blue)
                                .frame(width: 24)
                            Text("プライバシーポリシー")
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                    }
                    .foregroundColor(.primary)

                    // バージョン
                    HStack {
                        Image(systemName: "info.circle")
                            .foregroundColor(.blue)
                            .frame(width: 24)
                        Text("バージョン")
                        Spacer()
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0")
                            .foregroundColor(.gray)
                    }
                }

                // リセット
                Section {
                    Button(action: {
                        settings.resetToDefaults()
                    }) {
                        HStack {
                            Spacer()
                            Text("設定をリセット")
                                .foregroundColor(.red)
                            Spacer()
                        }
                    }
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完了") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Resolution Picker View
struct ResolutionPickerView: View {
    @Binding var selection: PhotoResolution
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            ForEach(PhotoResolution.allCases, id: \.self) { resolution in
                Button(action: {
                    selection = resolution
                    dismiss()
                }) {
                    HStack {
                        Text(resolution.displayName)
                            .foregroundColor(.primary)
                        Spacer()
                        if selection == resolution {
                            Image(systemName: "checkmark")
                                .foregroundColor(.blue)
                        }
                    }
                }
            }
        }
        .navigationTitle("解像度")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Timer Picker View
struct TimerPickerView: View {
    @Binding var selection: TimerDuration
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            ForEach(TimerDuration.allCases, id: \.self) { duration in
                Button(action: {
                    selection = duration
                    dismiss()
                }) {
                    HStack {
                        Text(duration.displayName)
                            .foregroundColor(.primary)
                        Spacer()
                        if selection == duration {
                            Image(systemName: "checkmark")
                                .foregroundColor(.blue)
                        }
                    }
                }
            }
        }
        .navigationTitle("セルフタイマー")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    ContentView()
}
