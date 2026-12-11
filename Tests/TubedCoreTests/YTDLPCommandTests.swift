import Foundation
import Testing
@testable import TubedCore

private let tools = ToolPaths(
    ytdlp: URL(fileURLWithPath: "/T/bin/yt-dlp/yt-dlp_macos"),
    ffmpeg: URL(fileURLWithPath: "/T/bin/ffmpeg"),
    deno: URL(fileURLWithPath: "/T/bin/deno")
)
private let dest = URL(fileURLWithPath: "/Users/me/Downloads", isDirectory: true)
private let json = URL(fileURLWithPath: "/T/tmp/info.json")

private func args(_ o: DownloadOptions, _ e: ExtraOptions = ExtraOptions()) -> [String] {
    YTDLPCommand.downloadArguments(source: .infoJSON(json), destination: dest, options: o, extras: e, tools: tools)
}

/// Value following `flag`, if present.
private func value(_ flag: String, in a: [String]) -> String? {
    guard let i = a.firstIndex(of: flag), i + 1 < a.count else { return nil }
    return a[i + 1]
}

@Suite struct YTDLPCommandTests {
    @Test func commonArgumentsPointAtManagedTools() {
        let a = args(DownloadOptions())
        #expect(a.contains("--ignore-config"))
        #expect(a.contains("--no-playlist"))
        #expect(value("--js-runtimes", in: a) == "deno:/T/bin/deno")
        #expect(value("--ffmpeg-location", in: a) == "/T/bin")
        #expect(value("--paths", in: a) == "/Users/me/Downloads")
        #expect(value("--load-info-json", in: a) == "/T/tmp/info.json")
        #expect(value("--output", in: a) == ExtraOptions.defaultTemplate)
        #expect(a.contains("--no-mtime"))
        #expect(!a.contains("--cookies-from-browser"))
    }

    @Test func mp4AppleCompatiblePrefersH264() {
        let a = args(DownloadOptions(kind: .video, container: .mp4, videoQuality: .p1080))
        #expect(value("--format", in: a) == "bv*+ba/b")
        #expect(value("--format-sort", in: a) == "res:1080,vcodec:h264,acodec:aac")
        #expect(value("--merge-output-format", in: a) == "mp4")
        #expect(value("--remux-video", in: a) == "mp4")
        #expect(!a.contains("--extract-audio"))
    }

    @Test func mp4WithoutCompatibilityOnlySortsByResolution() {
        var e = ExtraOptions()
        e.appleCompatible = false
        let a = args(DownloadOptions(kind: .video, container: .mp4, videoQuality: .p2160), e)
        #expect(value("--format-sort", in: a) == "res:2160,acodec:aac")
    }

    @Test func bestMKVHasNoSort() {
        let a = args(DownloadOptions(kind: .video, container: .mkv, videoQuality: .best))
        #expect(!a.contains("--format-sort"))
        #expect(value("--merge-output-format", in: a) == "mkv")
    }

    @Test func webmPrefersWebmStreamsAndSkipsThumbnail() {
        let a = args(DownloadOptions(kind: .video, container: .webm, videoQuality: .p720))
        #expect(value("--format", in: a) == "bv*[ext=webm]+ba[ext=webm]/bv*+ba/b")
        #expect(value("--format-sort", in: a) == "res:720,vcodec:vp9,acodec:opus")
        #expect(!a.contains("--remux-video"))
        #expect(!a.contains("--embed-thumbnail"))
    }

    @Test func mp3Audio() {
        let a = args(DownloadOptions(kind: .audio, audioFormat: .mp3, audioQuality: .k192))
        #expect(value("--format", in: a) == "ba/b")
        #expect(a.contains("--extract-audio"))
        #expect(value("--audio-format", in: a) == "mp3")
        #expect(value("--audio-quality", in: a) == "192K")
        #expect(a.contains("--embed-thumbnail"))
        #expect(!a.contains("--merge-output-format"))
    }

    @Test func originalAudioIsNotReencoded() {
        let a = args(DownloadOptions(kind: .audio, audioFormat: .original))
        #expect(a.contains("--extract-audio"))
        #expect(!a.contains("--audio-format"))
        #expect(!a.contains("--audio-quality"))
    }

    @Test func losslessAudioHasNoBitrate() {
        let a = args(DownloadOptions(kind: .audio, audioFormat: .flac, audioQuality: .k128))
        #expect(value("--audio-format", in: a) == "flac")
        #expect(!a.contains("--audio-quality"))
    }

    @Test func wavSkipsThumbnail() {
        let a = args(DownloadOptions(kind: .audio, audioFormat: .wav))
        #expect(!a.contains("--embed-thumbnail"))
        #expect(a.contains("--embed-metadata"))
    }

    @Test func m4aPrefersM4AStream() {
        let a = args(DownloadOptions(kind: .audio, audioFormat: .m4a))
        #expect(value("--format", in: a) == "ba[ext=m4a]/ba/b")
    }

    @Test func extrasCanBeTurnedOff() {
        var e = ExtraOptions()
        e.embedThumbnail = false
        e.embedMetadata = false
        e.embedChapters = false
        e.keepUploadDate = true
        let a = args(DownloadOptions(), e)
        #expect(!a.contains("--embed-thumbnail"))
        #expect(!a.contains("--embed-metadata"))
        #expect(!a.contains("--embed-chapters"))
        #expect(!a.contains("--no-mtime"))
    }

    @Test func embeddedSubtitles() {
        var e = ExtraOptions()
        e.subtitles = true
        e.subtitleLanguages = "en, es  fr"
        e.autoSubtitles = true
        let a = args(DownloadOptions(kind: .video), e)
        #expect(a.contains("--write-subs"))
        #expect(a.contains("--write-auto-subs"))
        #expect(value("--sub-langs", in: a) == "en,es,fr")
        #expect(a.contains("--embed-subs"))
        #expect(!a.contains("--convert-subs"))
    }

    @Test func separateSubtitlesAsSRT() {
        var e = ExtraOptions()
        e.subtitles = true
        e.subtitleLanguages = ""
        e.embedSubtitles = false
        let a = args(DownloadOptions(kind: .video), e)
        #expect(value("--sub-langs", in: a) == "en")
        #expect(value("--convert-subs", in: a) == "srt")
        #expect(!a.contains("--embed-subs"))
    }

    @Test func subtitlesIgnoredForAudio() {
        var e = ExtraOptions()
        e.subtitles = true
        let a = args(DownloadOptions(kind: .audio), e)
        #expect(!a.contains("--write-subs"))
    }

    @Test func cookies() {
        var e = ExtraOptions()
        e.cookies = .firefox
        let a = args(DownloadOptions(), e)
        #expect(value("--cookies-from-browser", in: a) == "firefox")
        let info = YTDLPCommand.infoArguments(url: "https://youtu.be/x", tools: tools, extras: e)
        #expect(value("--cookies-from-browser", in: info) == "firefox")
    }

    @Test func infoArgumentsPrintFilenameThenJSON() {
        var e = ExtraOptions()
        e.filenameTemplate = "%(channel,uploader)s - %(title)s.%(ext)s"
        let a = YTDLPCommand.infoArguments(url: "https://youtu.be/abc", tools: tools, extras: e)
        #expect(value("--output", in: a) == "%(channel,uploader)s - %(title)s.%(ext)s")
        let prints = a.indices.filter { a[$0] == "--print" }.map { a[$0 + 1] }
        #expect(prints == ["TUBEDFILENAME|%(filename)s", "%()j"])
    }

    @Test func outputTemplateOverride() {
        let a = YTDLPCommand.downloadArguments(
            source: .infoJSON(json), destination: dest, options: DownloadOptions(),
            extras: ExtraOptions(), tools: tools, outputTemplate: "My name.%(ext)s"
        )
        #expect(value("--output", in: a) == "My name.%(ext)s")
    }

    @Test func infoArgumentsEndWithURLAfterSeparator() {
        let a = YTDLPCommand.infoArguments(url: "https://youtu.be/abc", tools: tools, extras: ExtraOptions())
        #expect(Array(a.suffix(2)) == ["--", "https://youtu.be/abc"])
    }

    @Test func urlSourceUsesSeparator() {
        let a = YTDLPCommand.downloadArguments(
            source: .url("https://youtu.be/abc"), destination: dest,
            options: DownloadOptions(), extras: ExtraOptions(), tools: tools
        )
        #expect(Array(a.suffix(2)) == ["--", "https://youtu.be/abc"])
        #expect(!a.contains("--load-info-json"))
    }

    @Test func emptyTemplateFallsBackToDefault() {
        var e = ExtraOptions()
        e.filenameTemplate = ""
        #expect(value("--output", in: args(DownloadOptions(), e)) == ExtraOptions.defaultTemplate)
    }
}
