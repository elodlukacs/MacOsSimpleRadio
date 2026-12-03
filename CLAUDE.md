# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

MagyarRádió is a macOS menu bar app for streaming Hungarian radio stations and podcasts. It runs as an `LSUIElement` (no dock icon) — the entire UI lives in a `MenuBarExtra` popover window (320×480).

## Workflow

**Always rebuild and install the app after each task:**
```bash
./build-app.sh && cp -R dist/MagyarRadio.app /Applications/
```

## Build & Run

```bash
# Debug build (Swift Package Manager)
swift build

# Release build + .app bundle creation
./build-app.sh

# Run the built app
open dist/MagyarRadio.app

# Install to Applications
cp -R dist/MagyarRadio.app /Applications/
```

The project uses **Swift Package Manager** (not Xcode build system) via `Package.swift`. The Xcode project exists but the primary build path is SPM. Minimum deployment target: **macOS 13**.

Frameworks linked: `AVFoundation`, `MediaPlayer`.

## Architecture

**App entry point:** `MagyarRadioApp.swift` — `@main` struct using `MenuBarExtra` scene with `.window` style.

**Three core state objects** are created at the app level and passed down:
- `RadioPlayer` — AVPlayer-based live radio streaming with metadata extraction, fallback URL support, and MediaPlayer Now Playing integration
- `PodcastPlayer` — AVPlayer-based on-demand podcast playback with seek/time tracking
- `SleepTimer` — countdown timer that pauses the radio player when it expires

**Data layer:**
- `RadioStation` — static list of hardcoded radio stations with stream URLs and optional fallback URLs
- `PodcastEpisode` / `PodcastShow` — podcast models; shows have RSS feed URLs
- `PodcastService` — fetches and paginates episodes from RSS feeds, filters to last 30 days
- `RSSParser` — `XMLParserDelegate`-based RSS feed parser with HTML stripping

**Views (all in `Views/`):**
- `MenuBarView` — root view with tab switcher (Rádió / Podcast)
- `StationPickerView`, `NowPlayingView`, `SleepTimerView` — radio tab components
- `PodcastView` — podcast tab with episode list and playback controls

## Key Patterns

- All player/service classes use `ObservableObject` with `@Published` properties
- `PodcastPlayer` and `PodcastService` are `@MainActor`-isolated
- `RadioPlayer` uses KVO observation for `AVPlayerItem.status` and `AVPlayer.timeControlStatus`
- Last played station is persisted via `UserDefaults` key `"lastStationId"`
- The app uses ad-hoc code signing (`codesign --force --sign -`)
