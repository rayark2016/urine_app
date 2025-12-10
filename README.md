# Flutter Urination Recording APP

透過藍牙 BLE 控制 ESP32 排尿錄音系統的手機應用程式。

## 功能特色

- 🔍 藍牙裝置掃描與連接
- 🎙️ 錄音控制（開始/停止）
- 📋 排尿狀態選擇（9種狀態）
- 📊 系統狀態即時顯示
- 📁 錄音檔名通知

## 系統需求

- Flutter SDK 3.0 或以上
- iOS 12.0+ / Android 5.0+
- 支援 BLE 的手機

## 安裝步驟

### 1. 安裝 Flutter
```bash
# 前往 https://flutter.dev/docs/get-started/install
# 依照您的作業系統安裝 Flutter SDK
```

### 2. 創建專案並安裝依賴
```bash
cd mobile_app
flutter pub get
```

### 3. iOS 設定（如需要）
編輯 `ios/Runner/Info.plist`，已包含藍牙權限設定。

### 4. Android 設定（如需要）
編輯 `android/app/src/main/AndroidManifest.xml`，已包含藍牙權限設定。

## 執行

```bash
# 連接手機或啟動模擬器
flutter devices

# 執行 APP
flutter run
```

## 編譯 Release 版本

### Android APK
```bash
flutter build apk --release
# 輸出：build/app/outputs/flutter-apk/app-release.apk
```

### iOS IPA
```bash
flutter build ios --release
# 需要 Xcode 和 Apple Developer 帳號
```

## 使用方法

1. 開啟 APP
2. 點擊「掃描藍牙裝置」
3. 選擇 "ESP32_Urination_Recorder" 連接
4. 從下拉選單選擇排尿狀態
5. 點擊「開始錄音」按鈕
6. 完成後點擊「停止錄音」
7. APP 會顯示儲存的檔案名稱

## 藍牙通訊協定

### Service UUID
```
4fafc201-1fb5-459e-8fcc-c5c9c331914b
```

### Characteristics
- 錄音控制: `beb5483e-36e1-4688-b7f5-ea07361b26a8` (Write)
- 排尿狀態: `beb5483e-36e1-4688-b7f5-ea07361b26a9` (Write)
- 系統狀態: `beb5483e-36e1-4688-b7f5-ea07361b26aa` (Notify)
- 錄音檔名: `beb5483e-36e1-4688-b7f5-ea07361b26ab` (Notify)

## 專案結構

```
mobile_app/
├── lib/
│   ├── main.dart              # APP 入口
│   ├── ble_service.dart       # 藍牙服務管理
│   └── home_screen.dart       # 主畫面 UI
├── android/                   # Android 配置
├── ios/                       # iOS 配置
├── pubspec.yaml              # 依賴配置
└── README.md                 # 本文件
```

## 故障排除

### 藍牙掃描失敗
- 確認手機藍牙已開啟
- 檢查 APP 權限設定
- Android: 需要位置權限
- iOS: 需要藍牙權限

### 無法連接
- 確認 ESP32 已開機並廣播
- 重新啟動 ESP32
- 檢查距離（建議 5 公尺內）

### APP 閃退
- 檢查 Flutter 版本
- 執行 `flutter clean` 後重新編譯
- 查看錯誤訊息：`flutter logs`

## 授權
MIT License
