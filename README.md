# Playit

Playit is a local-first Flutter desktop media player and FFmpeg converter. It uses `media_kit`/libmpv for playback, Riverpod for state, and SQLite for the media library, playlists, favorites, history, and resume positions.

## Features

- Video and audio playback with queue, seek, speed, volume, shuffle, repeat, subtitles, and resume
- Recursive folder scanning with FFprobe metadata and generated video thumbnails
- Library sections for videos, music, playlists, favorites, and history
- Search, file/folder picker, network streams, and desktop drag-and-drop
- Full player and persistent now-playing controls
- FFmpeg conversion queue with format/codec selection, progress, and cancellation
- Dark, light, and AMOLED themes with persistent settings

## Prerequisites

- Flutter stable 3.24 or newer with desktop support enabled
- FFmpeg and FFprobe on `PATH`, or their containing directory selected in Playit Settings
- Platform build tools for Windows, macOS, or Linux

## First local setup

The source was authored in an environment without the Flutter SDK, so generate only the standard native runner files before the first build:

```bash
flutter create --platforms=windows,macos,linux --project-name playit .
flutter pub get
```

This preserves the existing `lib/` application source while adding the normal platform runner directories.

## Run

```bash
flutter run -d windows
# or: flutter run -d macos
# or: flutter run -d linux
```

## Validate and package

```bash
flutter analyze
flutter test
flutter build windows
```

Use the equivalent `flutter build macos` or `flutter build linux` command for other desktop platforms. For redistribution, bundle FFmpeg according to its license or document it as an external prerequisite.

## Architecture

- `lib/core/database`: SQLite schema and repository
- `lib/core/services`: scanner, settings, FFmpeg/FFprobe integration
- `lib/core/state`: Riverpod providers and controllers
- `lib/features`: home, library, player, playlists, history, converter, settings, and shell
- `lib/shared`: reusable models and widgets


## Mobile companion pairing
- Open **Connect phone** in Windows and scan its QR code from Playit Mobile on the same trusted Wi-Fi.
- The QR contains a cryptographically random 256-bit secret; the secret is not sent as plaintext over the LAN.
- Pairing, remote commands, and playback status use AES-256-GCM application-layer encryption.
- Requests use fresh nonces and the desktop rejects recently replayed request nonces. The paired token is revocable; stopping the server revokes access.
- The local IP address and traffic timing remain visible. The local HTTP endpoint is not server-authenticated, so use a trusted private network and do not forward the port to the internet.
- Build and test both Windows and Android apps before relying on this feature.

## Mobile remote controls and conversion

The optional Windows companion exposes authenticated encrypted commands for play/pause, previous/next, stop, seek, and volume. The companion also accepts a media file from the paired Android app, runs it through the existing FFmpeg service, reports job progress, and returns the converted result over the encrypted channel.

The initial mobile transfer limit is 36 MB for input and 48 MB for output. Files are staged in the operating system temporary directory and removed after result retrieval, cancellation, revocation, or server shutdown. This is a LAN prototype: payloads use AES-256-GCM, but HTTP does not authenticate the desktop endpoint. Use trusted private Wi-Fi only; never port-forward the companion service. Build and validate both platforms before production use.
