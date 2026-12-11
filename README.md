# Tubed

**A small, native Mac app for saving YouTube videos and audio.**

Paste a link, pick a format and quality, and press Download. Tubed is a lightweight SwiftUI
front end for [yt-dlp](https://github.com/yt-dlp/yt-dlp). It sets up the tools it needs,
keeps them up to date, and keeps itself up to date too, so there is nothing to install from
the command line.

- Native SwiftUI, with no third-party Swift dependencies
- Universal: Apple Silicon and Intel, macOS 15 Sequoia or later
- Light on resources: a few MB to download, and close to idle when nothing is downloading
- Everything runs on your Mac, with no accounts, analytics or tracking

**[Download the latest release →](https://github.com/naveed-mahmoudian/tubed/releases/latest)**

---

## Features

**Video or audio**
- **Video:** MP4, MKV or WebM, in Best, 4K, 1440p, 1080p, 720p, 480p or 360p. Tubed only
  offers the resolutions a video actually has.
- **Audio only:** MP3, M4A (AAC), Opus, FLAC, WAV, or Original (no re-encoding), from
  128 kbps up to the best VBR quality.
- **Apple-compatible MP4** (H.264/AAC) by default, so files play in QuickTime, Photos and
  on iPhone.

**Downloading**
- Paste or drag in a link to see the title, channel, length and thumbnail before you
  download.
- Choose the folder; the default is Downloads.
- Name the file anything you like in plain words, with no template syntax needed.
- A download queue with progress, speed and time remaining. You can cancel, retry, open the
  file, or show it in Finder. The list is kept until you clear it.
- Optional notification when a download finishes.

**Extras**
- Embedded cover art, title, channel, date and chapters.
- Subtitles, including auto-generated captions if you want them, embedded in the video or
  saved as `.srt`.
- File naming presets (Title, Title [Video ID], Channel - Title, Upload Date - Title, a
  folder per channel), or your own yt-dlp output template.
- Browser cookies (Safari, Chrome, Firefox, Brave, Edge, Vivaldi, Opera, Chromium) for
  age-restricted or members-only videos.

**Always up to date**
- Tubed checks for new versions of itself and its tools each time it opens. It can install
  them automatically or ask you first. See [Updates](#updates).

## Install

1. Download **Tubed-…-AppleSilicon.zip** (M1 or newer) or **Tubed-…-Intel.zip** from the
   [latest release](https://github.com/naveed-mahmoudian/tubed/releases/latest). Not
   sure which Mac you have? Open Apple menu → About This Mac: "Chip: Apple M…" means
   Apple Silicon, and "Processor: Intel…" means Intel.
2. Unzip it and drag **Tubed.app** into your **Applications** folder.
3. Open Tubed. It isn't notarized by Apple, so macOS blocks it the first time. Go to
   **System Settings → Privacy & Security** and click **Open Anyway**. You only need to do
   this once; later updates install from inside the app.
4. On first launch, Tubed downloads its tools (about 330 MB on disk). This takes a minute,
   and then you're ready to go.

Requires macOS 15 Sequoia or later.

## How it works

Tubed doesn't download videos itself. It drives these open-source tools, which it downloads
from their official sources into `~/Library/Application Support/Tubed`:

| Tool | Used for | Source | Check before install |
|---|---|---|---|
| [yt-dlp](https://github.com/yt-dlp/yt-dlp) | Downloading | GitHub releases | SHA-256 from the release's checksum file |
| [Deno](https://deno.com) | Solving YouTube's JavaScript challenge (required by yt-dlp) | GitHub releases | SHA-256 from the release's checksum file |
| [FFmpeg](https://ffmpeg.org) | Merging video and audio, converting, embedding artwork and subtitles | Apple Silicon: [martin-riedl.de](https://ffmpeg.martin-riedl.de); Intel: [evermeet.cx](https://evermeet.cx/ffmpeg/) | SHA-256 (Apple Silicon) or file size (Intel) |

Already have these from Homebrew? Point Tubed at your own copies in Settings → Components.
Tubed never updates copies you manage yourself.

## Updates

Each time Tubed opens, it checks for a newer version of **Tubed** and of its **components**
(yt-dlp, Deno and FFmpeg). Settings → Updates has a switch for each:

- **On** (the default): updates install straight away. For Tubed, that means it downloads
  the new version, replaces itself and relaunches.
- **Off:** Tubed asks first, with three choices: **Update Now**, **Remind Me Next Time**
  or **Skip This Version**. A version you skipped can still be installed later from
  Settings → Updates → Check for Updates.

Your settings, tools and download list are kept across updates.

Before installing an update of itself, Tubed checks all of the following, and refuses the
update if any check fails:
- it was downloaded over HTTPS from this repository's own releases;
- it matches the SHA-256 digest GitHub publishes for the file;
- the app inside has Tubed's bundle identifier, the expected version number, and a valid
  code signature;
- it contains code for your Mac's processor.

Tubed replaces the copy you opened, so it needs permission to write to that folder. In
`/Applications` that works for administrator accounts. If Tubed can't update itself, it says
so and links to the Releases page.

## Privacy

Tubed has no accounts, analytics, telemetry or servers of its own. It only connects to:
- **YouTube**, to fetch the videos you ask for;
- **GitHub, martin-riedl.de and evermeet.cx**, to download and update its tools;
- **GitHub**, to check for new versions of Tubed.

If you turn on browser cookies, Tubed reads them on your Mac and passes them to yt-dlp. They
are only sent to YouTube. Settings are stored in Tubed's preferences, and the download list
in `~/Library/Application Support/Tubed`.

## Troubleshooting

**"Sign in to confirm you're not a bot," or the video is age-restricted**
In Settings → Cookies, choose a browser where you're signed in to YouTube. For Safari, give
Tubed Full Disk Access in System Settings → Privacy & Security. For Chrome-based browsers,
choose **Always Allow** when macOS asks about the Keychain.

**Downloads suddenly fail**
YouTube changes often. Go to Settings → Updates → Check for Updates, or try the yt-dlp
**Nightly** channel, where fixes arrive sooner.

**A 4K MP4 won't play in QuickTime**
YouTube only offers H.264 up to 1080p, and higher resolutions use VP9 or AV1. Choose 1080p,
or play the file in a player like [IINA](https://iina.io) or [VLC](https://www.videolan.org).

**Something else is wrong with the tools**
Go to Settings → Components → Reinstall All.

## Limitations

- One video per link: playlists aren't supported.
- Built and tested for YouTube.
- Builds are ad-hoc signed, not notarized, which is why the first launch needs **Open
  Anyway**. After an update, macOS may ask again for Keychain or Full Disk Access if you
  use browser cookies.

## Building from source

You need Xcode 16 or later (or the Command Line Tools), with Swift 6.

```sh
git clone https://github.com/naveed-mahmoudian/tubed.git
cd tubed
./scripts/build-app.sh            # universal app → build/Tubed.app
./scripts/build-app.sh arm64      # Apple Silicon only → build/Tubed-<version>-AppleSilicon.zip
./scripts/build-app.sh intel      # Intel only → build/Tubed-<version>-Intel.zip
./scripts/build-app.sh all        # both release zips
swift test                        # unit tests
```

You can open `Package.swift` in Xcode to edit the code. Build the app with the script,
because notifications and self-updates only work from a real `.app` bundle.

### Project layout

```
Sources/TubedCore/   Pure logic: download options, yt-dlp arguments, output and error parsing,
                     file naming, release and version parsing (unit tested)
Sources/Tubed/       The SwiftUI app: tool installer, app updater, download queue and views
Tests/               Unit tests for TubedCore
scripts/             build-app.sh and the icon renderer
```

### Releasing

1. Bump `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`, then
   commit and push.
2. Build and publish:
   ```sh
   ./scripts/build-app.sh all
   V=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)
   gh release create "v$V" --target main --title "Tubed $V" --notes-file notes.md \
     "build/Tubed-$V-AppleSilicon.zip#Tubed for Apple Silicon Macs (M1 and newer)" \
     "build/Tubed-$V-Intel.zip#Tubed for Intel Macs"
   ```

The in-app updater relies on these conventions:
- the tag is the version (`v1.2`);
- the release isn't a draft or pre-release;
- the files end in `-AppleSilicon.zip` and `-Intel.zip`.

The update prompt shows the notes' **What's new** section, and leaves out sections about
installing, choosing a file, and checksums.

## Acknowledgements

Tubed is a front end. The real work is done by [yt-dlp](https://github.com/yt-dlp/yt-dlp),
[FFmpeg](https://ffmpeg.org) and [Deno](https://deno.com), with FFmpeg builds by
[Martin Riedl](https://ffmpeg.martin-riedl.de) and [evermeet.cx](https://evermeet.cx/ffmpeg/).
Tubed doesn't bundle these tools. It downloads them from their official sources, and
each is covered by its own license.

## License

Tubed is released under the [MIT License](LICENSE). The tools it downloads (yt-dlp, FFmpeg,
Deno) are separate projects under their own licenses.

## Disclaimer

Tubed is an independent project, not affiliated with or endorsed by YouTube or Google. Only
download content you have the right to download, and follow YouTube's Terms of Service and
the copyright laws where you live.
