# SnapReplay - Instant Replay Screen Recorder (Test App)

**SnapReplay** is a high-performance Android screen recording application built with Flutter and Kotlin. It features a unique "Instant Replay" capability that allows users to save the last 15 to 120 seconds of their screen activity with a single tap, backed by an intelligent OCR-based search system.

---

## 🚀 Key Features

- **Background Buffering**: Records screen activity in a rolling buffer without filling up storage.
- **Instant Replay**: Save specific clips ($15s$, $30s$, $60s$, $120s$) after something important happens.
- **OCR Search (AI Powered)**: Uses Google ML Kit to recognize text in every recorded frame. Search for clips by typing text that appeared on your screen.
- **Floating Overlay**: A convenient floating button lets you save clips or control recording while using other applications.
- **Smart Gallery**: View, play, share, or delete your saved clips with high-quality thumbnails.
- **Customizable Settings**: Adjust buffer duration, storage location, and recording quality.

---

## 🛠️ Technology Stack

- **Frontend**: [Flutter](https://flutter.dev/) (Dart)
- **Background Service**: Android Foreground Service (Kotlin)
- **Native Logic**: [MediaProjection](https://developer.android.com/reference/android/media/projection/MediaProjection) API, [MediaCodec](https://developer.android.com/reference/android/media/MediaCodec) for circular buffering.
- **Database**: [SQLite](https://www.sqlite.org/) (via `sqflite`) for clip metadata and OCR indexing.
- **AI/ML**: [Google ML Kit Text Recognition](https://developers.google.com/ml-kit/vision/text-recognition) (v2).

---

## 📦 Key Packages

| Package | Purpose |
|---------|---------|
| `google_mlkit_text_recognition` | Real-time and post-processing OCR on recorded frames. |
| `flutter_overlay_window` | Implementation of the floating "Save" button. |
| `video_player` / `video_thumbnail` | High-quality playback and preview generation. |
| `sqflite` | Local database for searchable OCR entries and clip history. |
| `permission_handler` | Comprehensive permission management (Screen capture, Storage, Notifications). |
| `share_plus` | Seamless sharing of saved clips to other apps. |
| `intl` | Internationalization and date formatting. |

---

## 📱 Pages & Navigation

1.  **Home Screen**: The main dashboard to start/stop the background service and select buffer duration.
2.  **Global Search**: Powerful search interface to find clips by keywords recognized via OCR.
3.  **Saved Clips Gallery**: A chronological list of all saved replays with playback and management options.
4.  **Clip Player**: A dedicated full-screen video player with optimized controls.
5.  **Settings**: Configuration for storage paths, buffer limits, and service transparency.
6.  **Overlay Widget**: A minimal, interactive floating control for quick actions.

---

## 🛡️ User Capabilities (Admin & Control)

In SnapReplay, **every user is an Admin** of their own recording environment:
- **Service Management**: Full control over when the background capture starts and stops.
- **Data Governance**: Manually save only what you need; delete recordings and OCR indices at any time.
- **Privacy First**: All OCR processing and video storage happen **locally** on the device.
- **System Configuration**: Fine-tune recording parameters (duration, sensitivity) to match device performance.

---

## ⚙️ How to Run

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (latest stable)
- Android Studio / VS Code
- A physical Android device (API 21+ required; API 33+ recommended for best performance)

### Installation
1.  **Clone the project**:
    ```bash
    git clone [repository-url]
    cd flutter_test_app
    ```
2.  **Install dependencies**:
    ```bash
    flutter pub get
    ```
3.  **Run the application**:
    ```bash
    flutter run
    ```

---

## 📁 Project Structure

- `lib/screens/`: UI components and screen layouts.
- `lib/services/`: Business logic for OCR, Database, and Recording bridge.
- `lib/models/`: Data structures for search entries and clips.
- `android/app/src/main/kotlin/.../`: Native Kotlin implementation for circular recording buffer and foreground service.
