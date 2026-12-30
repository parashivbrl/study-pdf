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
- Optional **Avoid notch** preference keeps pages inside the top and side safe
  areas in either orientation, without showing the status bar
- Single-page or two-page reading, fit-to-width or fit-page, with vertical scrolling
- Free, direction-locked, or automatically axis-aligned dragging while reading
- Recents library with restored page, scroll position, and zoom
- Library search, sorting, renaming, sharing, and reading percentage
- Bookmarks and per-document page rotation
- Table of contents, thumbnails, search with previous/next matches, and jump to page
- On-demand text selection with a visible on/off indicator
- Continuous selection highlighting across words on the same line
- Tappable page links, and web or email links that ask before opening
- **Open in Study PDF** from Files, Mail, and other apps' share sheets
- System, light, and dark appearance plus theme presets
- **Distraction-free reading** setup guide for an iPhone Focus activated by
  opening Study PDF; notification silencing is controlled by iOS, not the app

Bookmarks and rotation are saved for each PDF. Rotation changes the reading
view, not the original PDF. Use **PDF options** in the library to rename,
share, or remove a document.
Use the corner **+** button to open a PDF.

## Device checks

Before distributing a build, check sharing, password-protected PDFs, VoiceOver,
larger text, and reading performance with large and scanned PDFs on an iPhone.
Windows and widget tests do not replace these device checks.
