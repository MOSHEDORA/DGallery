# DGallery

**DGallery** is an AI-powered photo & video gallery built with **Flutter** (Android & iOS) that reads your phone's **real internal images and videos** — with zero dummy data bundled.

## Features

- **Real Device Images & Videos**: Automatically scans internal storage via `photo_manager` (Android 12, 13, 14+ partial access, and iOS Photos) with fast cached thumbnails and pull-to-refresh rescanning.
- **Native Video Playback**: Plays internal videos inside the viewer using `video_player` with play/pause, scrub bar, duration readout, and mute toggle.
- **Smart Organization**:
  - **Library**: Chronological timeline with quick **All / Photos / Videos** chips, live search, sort options (including *Longest videos*), density toggle, and multi-select bulk actions.
  - **People**: Create and assign real family/friend labels across photos and videos (no dummy faces).
  - **Places & Map**: Plots GPS-tagged media on the stylized world map and lists on-device folders.
  - **Explore**: Filter by **Category** (*Camera*, *Video*, *Screenshot*, *WhatsApp*, *Download*, *Recording*, *Document*), **Time of Day**, **Seasons**, **Years**, **Orientation**, and **Custom Tags**.
  - **Albums & Safe Trash**: Browse real on-device folders alongside custom albums. Virtual Trash keeps original files untouched until you explicitly choose *Delete from Device*.
- **DGallery Agent**: Natural-language assistant supporting summaries, filtering, organization, and one-tap **Undo**:
  - *"Summarize my gallery"* / *"How many videos do I have?"* / *"Total video duration"*
  - *"Show videos"* / *"Show screenshots"* / *"Show camera photos"* / *"Show GPS photos"*
  - *"Favorite them"* / *"Tag them trip"* / *"Create album Vacation with 2026"*
  - *"Move screenshots to trash"* → *"Undo"* / *"Rescan device"*
- **Camera & Picker Import**: Add or capture new photos & videos directly using `image_picker`.
- **Persistent User Overlays**: Favorites, custom titles, tags, people labels, albums, and archive/trash state persist locally via `shared_preferences`.

## Permissions

- **Android (`AndroidManifest.xml`)**: `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO`, `READ_MEDIA_VISUAL_USER_SELECTED`, `READ_EXTERNAL_STORAGE` (API ≤ 32), `ACCESS_MEDIA_LOCATION`
- **iOS (`Info.plist`)**: `NSPhotoLibraryUsageDescription`, `NSCameraUsageDescription`, `NSMicrophoneUsageDescription`

## Build & Run

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```

## Standalone Web Prototype

`web_prototype/index.html` contains the earlier standalone browser demo prototype (open directly in a browser).
