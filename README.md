# MuonCamera

シンプルな無音カメラiOSアプリ

## 概要

MuonCameraは、無音で写真撮影ができるシンプルなiOSカメラアプリです。SwiftUIとAVFoundationを使用して実装されています。

## 機能

- 無音撮影
- フロント/バックカメラの切り替え
- 撮影した写真をフォトライブラリに自動保存
- 撮影後のプレビュー表示
- シンプルで直感的なUI

## 技術スタック

- SwiftUI: UIフレームワーク
- AVFoundation: カメラ制御
- UIKit: 画像処理とフォトライブラリ連携

## アーキテクチャ

```
MuonCamera/
├── MuonCameraApp.swift          # アプリのエントリーポイント
├── ContentView.swift            # メインのカメラUI
├── CameraViewModel.swift        # カメラの状態管理とロジック
├── CameraManager.swift          # AVFoundationのラッパー
└── CameraPreviewView.swift      # カメラプレビュー表示
```

## セットアップ

### 1. 権限の設定

Xcodeでプロジェクトを開き、以下の権限をInfo.plistに追加してください：

1. プロジェクトナビゲータでプロジェクトを選択
2. TARGETSでMuonCameraを選択
3. Infoタブを開く
4. Custom iOS Target Propertiesに以下を追加：

```
Key: Privacy - Camera Usage Description
Value: 写真を撮影するためにカメラを使用します
Type: String

Key: Privacy - Photo Library Additions Usage Description
Value: 撮影した写真を保存するためにフォトライブラリへのアクセスが必要です
Type: String
```

### 2. ビルドと実行

1. 実機またはシミュレータを選択
2. Command + R でビルド・実行
3. 初回起動時にカメラとフォトライブラリへのアクセスを許可

## 実装の詳細

### CameraManager

AVFoundationを使用したカメラ制御の中核クラス：

- `setupCamera()`: カメラセッションの初期化
- `capturePhoto()`: 無音での写真撮影
- `switchCamera()`: フロント/バックカメラの切り替え
- `AVCapturePhotoCaptureDelegate`: 撮影完了時のコールバック処理

### CameraViewModel

SwiftUIのViewとCameraManagerを繋ぐViewModel：

- カメラの状態管理
- 撮影後のUI制御
- カメラ切り替えのインターフェース

### CameraPreviewView

`UIViewRepresentable`を使用したカメラプレビュー：

- AVCaptureVideoPreviewLayerのSwiftUIラッパー
- リアルタイムカメラプレビューの表示

### ContentView

メインのカメラUI：

- カメラプレビュー表示
- シャッターボタン
- カメラ切り替えボタン
- 撮影後のプレビュー画面
- 権限未許可時のメッセージ表示

## 無音撮影の仕組み

iOS標準のカメラアプリと異なり、AVFoundationを使用してプログラム的に撮影することで、シャッター音を鳴らさずに撮影できます。

```swift
let settings = AVCapturePhotoSettings()
settings.isAutoStillImageStabilizationEnabled = true
photoOutput.capturePhoto(with: settings, delegate: self)
```

## 今後の拡張案

- タイマー撮影
- フラッシュ制御
- ズーム機能
- グリッド表示
- 撮影画質の設定
- 写真のフィルター加工
- バースト撮影

## ライセンス

MIT License

## 作者

高橋直希
