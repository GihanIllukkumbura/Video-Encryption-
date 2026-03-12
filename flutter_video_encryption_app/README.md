# Video Encryption Research App

A Flutter mobile application implementing custom video encryption mechanisms for research purposes.

## Features

- 📹 **Video Upload**: Select videos from device storage
- ▶️ **Video Playback**: Play videos using native video player
- 🔒 **Custom Encryption**: Encrypt videos with AES-256-GCM using custom implementation
- 🔓 **Decryption**: Decrypt videos with user-provided key
- 📊 **Performance Metrics**: Monitor encryption/decryption performance

## Architecture

### Custom Encryption Implementation

- **Algorithm**: AES-256-GCM (Galois/Counter Mode)
- **Key Size**: 256 bits
- **IV Size**: 12 bytes (96 bits) - unique per video
- **Chunk Size**: 1MB for streaming support
- **Authentication**: Built-in with GCM mode

### No External Encryption Libraries

This implementation uses only basic cryptographic primitives from `dart:crypto` and `pointycastle`, building the video encryption mechanism from scratch.

## Project Structure

```
lib/
├── main.dart                          # App entry point
├── models/
│   ├── video_metadata.dart           # Video file metadata
│   └── encryption_result.dart        # Encryption operation results
├── services/
│   ├── video_encryption_service.dart # Core encryption logic
│   ├── key_manager.dart              # Key generation and storage
│   └── storage_service.dart          # File I/O operations
├── screens/
│   ├── home_screen.dart              # Main app screen
│   └── video_player_screen.dart      # Video playback screen
└── widgets/
    ├── video_controls.dart           # Playback controls
    └── encryption_controls.dart      # Encrypt/decrypt UI
```

## Setup Instructions

### Prerequisites

- Flutter SDK 3.0.0 or higher
- Android Studio / Xcode
- Android device/emulator (API 21+) or iOS device/simulator (iOS 11+)

### Installation

1. Navigate to the project directory:

```bash
cd flutter_video_encryption_app
```

2. Install dependencies:

```bash
flutter pub get
```

3. Run the app:

```bash
flutter run
```

### Permissions

**Android** (`android/app/src/main/AndroidManifest.xml`):

```xml
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE"/>
<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE"/>
<uses-permission android:name="android.permission.INTERNET"/>
```

**iOS** (`ios/Runner/Info.plist`):

```xml
<key>NSPhotoLibraryUsageDescription</key>
<string>We need access to your photo library to select videos</string>
<key>NSCameraUsageDescription</key>
<string>We need access to your camera to record videos</string>
```

## Usage

1. **Upload Video**: Tap the "Select Video" button and choose a video from your device
2. **Play Video**: The video will automatically load in the player
3. **Encrypt Video**: Tap "Encrypt" to encrypt the video with a generated key
4. **View Encrypted**: The player will show the encrypted (scrambled) video
5. **Decrypt Video**: Enter the encryption key and tap "Decrypt" to restore the video
6. **Monitor Performance**: View encryption time, throughput, and other metrics

## Research Documentation

See [Video-Encryption-Research-Paper.md](Video-Encryption-Research-Paper.md) for detailed documentation on the encryption mechanism, implementation details, and research findings.

## License

MIT License - For research and educational purposes
