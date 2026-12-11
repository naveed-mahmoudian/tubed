# Tubed

A small, native macOS app for downloading YouTube videos or audio, built on
[yt-dlp](https://github.com/yt-dlp/yt-dlp). Written in SwiftUI with no third-party Swift
dependencies. It runs on macOS 15 Sequoia and later, on both Apple Silicon and Intel.

## Features
- Paste or drop a link to see the title, thumbnail, length and the resolutions it offers.
- Download **video** (MP4, MKV or WebM; Best, 4K down to 360p) or **audio only** (MP3, M4A,
  Opus, FLAC, WAV, or Original with no re-encoding; Best VBR down to 128 kbps).
- Choose where files are saved (the default is `~/Downloads`) and, if you like, type a
  name for the file. Plain words are fine: no yt-dlp syntax needed.
- Downloads run in a queue with progress, speed and time remaining. You can cancel, retry,
  open a finished file or show it in Finder. The list is kept between launches (and across
  updates) until you clear it.
- **Updates itself** from this repo's GitHub releases, and keeps its tools up to date (see
  [Updates](#updates)).
- **Settings:** a file naming pattern (Title, Title [Video ID], Channel - Title, Upload
  Date - Title, a folder per channel, or your own yt-dlp template), how many downloads run at once, Apple-compatible
  (H.264/AAC) video, notifications, embedded cover art, metadata and chapters, subtitles
  (embedded or `.srt`), and browser cookies for age-restricted or members-only videos.
- Everything happens on your Mac. Tubed only goes online to talk to YouTube, to download
  or update its tools, and to check GitHub for new versions of itself.

## How the tools are managed
The first time Tubed opens, it downloads three free tools (about 130 MB) into
`~/Library/Application Support/Tubed/bin`:

| Tool | Source | Why |
|---|---|---|
| yt-dlp | GitHub releases (`yt-dlp_macos.zip`, universal), checked against SHA2-256SUMS | Does the downloading |
| Deno | GitHub releases, checked against its `.sha256sum` | Solves YouTube's JavaScript challenge (required since yt-dlp 2025.11) |
| ffmpeg + ffprobe | Apple Silicon: ffmpeg.martin-riedl.de (`.sha256`). Intel: evermeet.cx (size-checked) | Merges video and audio, converts audio, embeds artwork and subtitles |

Settings → Components shows their versions and lets you reinstall them or point Tubed at
copies you installed yourself (for example from Homebrew). Tools you point Tubed at are
never updated by it.

## Updates
Each time Tubed opens it checks for a newer version of **Tubed** and of its **components**
(yt-dlp, Deno, FFmpeg). Settings → Updates has a switch for each:

- **On** (the default): the update is installed straight away. For Tubed this means it
  downloads the new version, replaces itself and relaunches.
- **Off:** Tubed asks, with three choices: **Update Now**, **Remind Me Next Time** (ask
  again at the next launch), or **Skip This Version** (don't ask about this version again).
  A skipped version can still be installed from Settings → Updates → Check for Updates.

Settings, downloaded tools and the download list are kept across updates. Before
installing an update of itself, Tubed checks that:
- the zip matches the SHA-256 digest GitHub publishes for it;
- the app inside has Tubed's bundle identifier and the release's version number;
- it has a valid code signature and contains code for this Mac's processor.

Tubed replaces the copy it was opened from, so that folder must be writable (in
`/Applications` this works for admin accounts). If it can't update itself it says why and
links to the Releases page.

## Build
You need Xcode (or the Command Line Tools) with Swift 6.

```sh
./scripts/build-app.sh            # universal app → build/Tubed.app and build/Tubed.zip
./scripts/build-app.sh arm64      # Apple Silicon only → build/Tubed-<version>-AppleSilicon.zip
./scripts/build-app.sh intel      # Intel only → build/Tubed-<version>-Intel.zip
./scripts/build-app.sh all        # both single-architecture zips (what a release attaches)
swift test                        # unit tests for the yt-dlp command builder and output parsers
```

Every build is ad-hoc signed and requires macOS 15 or later. You can also open
`Package.swift` in Xcode to edit the code. Build the `.app` with the script, because
notifications only work from a real app bundle.

## Make a release
1. Bump `CFBundleShortVersionString` (and `CFBundleVersion`) in `Resources/Info.plist`,
   then commit and push.
2. Build the zips and publish them with the [GitHub CLI](https://cli.github.com):
   ```sh
   ./scripts/build-app.sh all
   V=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)
   gh release create "v$V" --target main --title "Tubed $V" --notes-file notes.md \
     "build/Tubed-$V-AppleSilicon.zip#Tubed for Apple Silicon Macs (M1 and newer)" \
     "build/Tubed-$V-Intel.zip#Tubed for Intel Macs"
   ```
   Keep the `-AppleSilicon.zip` and `-Intel.zip` names: the in-app updater picks the file
   for the Mac by that suffix. The tag must be the version (`v1.2`), and the release must
   not be a draft or pre-release. In-app update prompts show the notes' **What's new**
   section; sections about installing, which file to pick, and checksums are left out.

## Install on another Mac
1. Download the zip for that Mac from the repo's **Releases** page (or copy a zip you
   built, for example over AirDrop), unzip it, and move `Tubed.app` into `/Applications`.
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
- **Downloads suddenly failing:** Settings → Updates → Check for Updates. YouTube
  changes often, and a newer yt-dlp usually fixes it.

## Project layout
```
Sources/TubedCore/   Pure logic: options, yt-dlp argument builder, progress and error parsing,
                     release/version parsing (unit tested)
Sources/Tubed/       SwiftUI app: services (tool installer, app updater, process runner, queue) and views
scripts/             build-app.sh and the icon renderer
```
