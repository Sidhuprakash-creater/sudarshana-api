# 📱 Sudarshana Mobile App

The mobile component of the Sudarshana AI suite, built with Flutter.

## ✨ Features
- **Floating AI Bot**: Overlay assistant for system-wide misinformation detection.
- **Screen Scanning**: Native integration for OCR and claim extraction.
- **Security Shield**: Mobile security auditor for APK files.
- **Multilingual UI**: Native support for Odia, Hindi, and Bengali.

## 🛠️ Architecture
- **Framework**: Flutter 3.x
- **State Management**: Provider / Stateful Widgets
- **API**: REST integration with FastAPI
- **Native Services**: Android Accessibility Service, Overlay Window API

## 🚀 Running the App
1. Ensure you have the Flutter SDK installed.
2. Run `flutter pub get`.
3. Connect your Android device.
4. Run:
   ```bash
   flutter run
   ```

## 📂 Directory Structure
- `lib/`: Core Dart code.
  - `services/`: API and third-party integrations.
  - `main.dart`: Entry point and UI logic.
- `android/`: Native Android configuration.
