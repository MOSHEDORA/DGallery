# DGallery

**DGallery** is an AI-powered photo gallery built with **Flutter** (Android & iOS) alongside a self-contained **web prototype**. It organizes photos by **faces, places, time, seasons, scenes, objects, colors, moods, media types, quality flags, and EXIF metadata**, and includes a built-in conversational **DGallery Agent** that answers questions, filters your library, and executes undoable edits.

## Features

- **Photos Timeline**: Chronological grouped grid, live search (natural commands route directly to the Agent), sort/density toggles, multi-select bulk actions, and removable filter chips.
- **People & Faces**: Centered face-crop avatar clusters, unnamed-face badges, inline renaming, and *Appears Together* co-appearance filters.
- **Places & Map**: Stylized interactive world map (`CustomPainter`) with clickable city pins and destination cards.
- **Explore (Time & AI Categories)**: Filter by **Time of Day**, **Seasons**, **Color Palettes**, **Categories**, **Scenes**, **Moods**, **Detected Objects**, and **Cameras/EXIF**.
- **Albums & Library**: Custom albums, Favorites, Archive, Trash (restore / empty), and Reset Demo Library.
- **Interactive Lightbox Inspector**: Swipeable full-screen viewer with pinch-to-zoom, toggleable **face bounding-box overlays**, editable titles/tags/albums, hex color palette swatches, quality score bar, EXIF details, and **Ask Agent**.
- **DGallery Agent**: Bottom-sheet conversational assistant supporting Q&A analytics, multi-turn filtering, and undoable edits:
  - *"Summarize my gallery"* / *"Who appears most?"* / *"Where have I been?"*
  - *"Show Maya at sunset"* / *"Show Maya and Arjun together"* / *"Golden hour photos"*
  - *"Rename Unknown Person 1 to Kenji"*
  - *"Favorite all Japan photos"*
  - *"Create album Summer Vibes with beach & mountain"* → *"Tag them vacation"*
  - *"Move receipts to trash"* → *"Undo"*
- **Device Import & Persistence**: Import from camera or photo library via `image_picker` with local metadata tagging and persistent storage via `shared_preferences`.

## Project Structure

```text
DGallery/
├── lib/
│   ├── main.dart                     # App entry point & Material 3 Light/Dark themes
│   ├── data/seed_data.dart           # Bundled sample metadata, palettes, EXIF & albums
│   ├── models/gallery_models.dart    # Strongly typed Dart models
│   ├── screens/gallery_home.dart     # 5-tab mobile UI (Photos, People, Places, Explore, Albums)
│   ├── services/
│   │   ├── gallery_store.dart        # ChangeNotifier store, undo stack, persistence & import
│   │   └── ai_agent_service.dart     # Natural-language DGallery Agent engine
│   └── widgets/
│       ├── agent_sheet.dart          # Conversational bottom sheet with receipts & previews
│       ├── photo_detail_screen.dart  # Swipeable lightbox & face bounding-box inspector
│       ├── photo_image.dart          # Asset / local file image renderer
│       └── world_map_card.dart       # Interactive CustomPainter world map
├── assets/
│   ├── photos/                       # 12 bundled sample photographs
│   └── avatars/                      # 4 centered face-crop avatars
├── test/widget_test.dart             # UI shell & AI Agent tests
└── web_prototype/index.html          # Standalone interactive HTML prototype
```

## Getting Started

### Mobile App (Flutter)

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Build an Android release APK:

```bash
flutter build apk --release
```

### Web Prototype

Open `web_prototype/index.html` directly in any browser — no server or build step required.
