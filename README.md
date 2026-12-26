# Study PDF

A minimal iPhone PDF reader for study. The app is built with Flutter, previewed on Windows, then cloud-built and sideloaded.

## Preview on Windows

```powershell
flutter pub get
flutter run -d windows
```

## iPhone install

Follow [windows-to-ios-sideloading-requirements.md](windows-to-ios-sideloading-requirements.md).

Keep the bundle ID `com.parashivbrl.studypdf` unchanged so reading progress survives weekly refreshes.

## Features

- Immersive reading with the status bar hidden and a lockable controls overlay
- Single-page or two-page reading, fit-to-width or fit-page, with vertical scrolling
- Free, direction-locked, or automatically axis-aligned dragging while reading
- Recents library with restored page, scroll position, and zoom
- Table of contents, thumbnails, search, and jump to page
- On-demand text selection with a visible on/off indicator
- System, light, and dark appearance plus theme presets
