# Tubed

A small, native macOS app for downloading YouTube videos or audio, built on
[yt-dlp](https://github.com/yt-dlp/yt-dlp). Written in SwiftUI with no third-party Swift
dependencies. It runs on macOS 15 Sequoia and later, on both Apple Silicon and Intel.

## Features
- Paste or drop a link to see the title, thumbnail, length and the resolutions it offers.
- Download **video** (MP4, MKV or WebM; Best, 4K down to 360p) or **audio only** (MP3, M4A,
  Opus, FLAC, WAV, or Original with no re-encoding; Best VBR down to 128 kbps).
- Choose where files are saved. The default is `~/Downloads`.
- Downloads run in a queue with progress, speed and time remaining. You can cancel, retry,
  open a finished file or show it in Finder.
- **Settings:** file name template, how many downloads run at once, Apple-compatible
  (H.264/AAC) video, notifications, embedded cover art, metadata and chapters, subtitles
  (embedded or `.srt`), and browser cookies for age-restricted or members-only videos.
- Everything happens on your Mac. Tubed only goes online to talk to YouTube and to
  download or update its tools.

## How the tools are managed
The first time Tubed opens, it downloads three free tools (about 130 MB) into
`~/Library/Application Support/Tubed/bin`:

| Tool | Source | Why |
|---|---|---|
| yt-dlp | GitHub releases (`yt-dlp_macos.zip`, universal), checked against SHA2-256SUMS | Does the downloading |
| Deno | GitHub releases, checked against its `.sha256sum` | Solves YouTube's JavaScript challenge (required since yt-dlp 2025.11) |
| ffmpeg + ffprobe | Apple Silicon: ffmpeg.martin-riedl.de (`.sha256`). Intel: evermeet.cx (size-checked) | Merges video and audio, converts audio, embeds artwork and subtitles |

yt-dlp updates itself quietly at most once a day when Tubed opens. You can turn this off
under Settings → Components, where you can also update Deno and ffmpeg, switch yt-dlp to
the nightly channel, or point Tubed at copies you installed yourself (for example from
Homebrew).

## Build
You need Xcode (or the Command Line Tools) with Swift 6.

```sh
./scripts/build-app.sh      # → build/Tubed.app and build/Tubed.zip (universal, ad-hoc signed)
swift test                  # unit tests for the yt-dlp command builder and output parsers
```

You can also open `Package.swift` in Xcode to edit the code. Build the `.app` with the
script, because notifications only work from a real app bundle.

## Install on another Mac
1. Copy `build/Tubed.zip` to the other Mac (AirDrop works) and unzip it into `/Applications`.
2. The app isn't notarized, so macOS blocks it the first time you open it. Open it once,
   then go to **System Settings → Privacy & Security** and click **Open Anyway**.
   Alternatively, run this in Terminal:
   ```sh
   xattr -dr com.apple.quarantine /Applications/Tubed.app
   ```

## Tips
- **"Sign in to confirm you're not a bot"** or age-restricted videos: in Settings →
  Cookies, pick the browser where you're signed in to YouTube. Safari needs Tubed to have
  Full Disk Access.
- **QuickTime won't play a 4K MP4:** YouTube only offers H.264 up to 1080p. Higher
  resolutions are VP9 or AV1. Choose 1080p, or play the file in IINA or VLC.
- **Downloads suddenly failing:** Settings → Components → Check for Updates. YouTube
  changes often, and a newer yt-dlp usually fixes it.

## Project layout
```
Sources/TubedCore/   Pure logic: options, yt-dlp argument builder, progress and error parsing (unit tested)
Sources/Tubed/       SwiftUI app: services (tool installer, process runner, queue) and views
scripts/             build-app.sh and the icon renderer
```
