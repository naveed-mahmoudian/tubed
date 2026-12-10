import Foundation
import Testing
@testable import TubedCore

@Suite struct ProgressParserTests {
    @Test func parsesVideoProgress() {
        let e = ProgressParser.parse("TUBED|downloading|1048576|10485760|NA|524288.5|17|avc1.640028")
        guard case .progress(let p) = e else { Issue.record("expected progress, got \(e)"); return }
        #expect(p.status == "downloading")
        #expect(p.downloadedBytes == 1_048_576)
        #expect(p.totalBytes == 10_485_760)
        #expect(p.speed == 524_288.5)
        #expect(p.eta == 17)
        #expect(p.stream == .video)
        #expect(p.fraction == 0.1)
    }

    @Test func fallsBackToEstimatedTotal() {
        guard case .progress(let p) = ProgressParser.parse("TUBED|downloading|50|NA|200.0|NA|NA|none") else {
            Issue.record("expected progress"); return
        }
        #expect(p.totalBytes == 200)
        #expect(p.speed == nil)
        #expect(p.eta == nil)
        #expect(p.stream == .audio)
        #expect(p.fraction == 0.25)
    }

    @Test func finishedStatus() {
        guard case .progress(let p) = ProgressParser.parse("TUBED|finished|100|100|NA|NA|NA|none") else {
            Issue.record("expected progress"); return
        }
        #expect(p.isFinished)
    }

    @Test func unknownTotalHasNoFraction() {
        guard case .progress(let p) = ProgressParser.parse("TUBED|downloading|50|NA|NA|NA|NA|vp9") else {
            Issue.record("expected progress"); return
        }
        #expect(p.fraction == nil)
    }

    @Test func finalPathKeepsPipes() {
        #expect(ProgressParser.parse("TUBEDPATH|/Users/me/Downloads/A | B [id].mp4\n") == .finalPath("/Users/me/Downloads/A | B [id].mp4"))
    }

    @Test func errorLines() {
        #expect(ProgressParser.parse("ERROR: [youtube] abc: Private video") == .error("[youtube] abc: Private video"))
        #expect(ProgressParser.parse("[download] something") == .other("[download] something"))
    }

    @Test func malformedProgressIsOther() {
        #expect(ProgressParser.parse("TUBED|downloading|1") == .other("TUBED|downloading|1"))
    }
}

@Suite struct ErrorClassifierTests {
    @Test(arguments: [
        ("[youtube] abc: Sign in to confirm you’re not a bot. Use --cookies-from-browser", FriendlyError.Suggestion.useCookies),
        ("[youtube] abc: Sign in to confirm your age. This video may be inappropriate for some users.", .useCookies),
        ("[youtube] abc: Private video. Sign in if you've been granted access", .none),
        ("[youtube] abc: Video unavailable", .none),
        ("Unsupported URL: https://example.com/", .none),
        ("[youtube] abc: Unable to extract initial player response", .updateYTDLP),
        ("unable to download video data: HTTP Error 403: Forbidden", .updateYTDLP),
        ("[youtube] abc: n challenge solving failed: No supported JavaScript runtime could be found", .reinstallComponents),
        ("Postprocessing: ffprobe and ffmpeg not found. Please install or provide the path", .reinstallComponents),
        ("HTTP Error 429: Too Many Requests", .useCookies),
    ])
    func classifies(text: String, suggestion: FriendlyError.Suggestion) {
        #expect(ErrorClassifier.classify(text).suggestion == suggestion)
    }

    @Test func privateVideoMessage() {
        #expect(ErrorClassifier.classify("[youtube] abc: Private video").message == "This video is private.")
    }

    @Test func stripsExtractorPrefixFromUnknownErrors() {
        #expect(ErrorClassifier.classify("[youtube] abc123: Something new broke").message == "Something new broke")
    }

    @Test func unavailablePage() {
        #expect(ErrorClassifier.classify("[youtube] x: This page is currently unavailable.").message.hasPrefix("This video is unavailable"))
    }

    @Test func unknownErrorPassesThrough() {
        let e = ErrorClassifier.classify("  something odd happened ")
        #expect(e.message == "something odd happened")
        #expect(e.suggestion == .none)
    }
}

@Suite struct VideoInfoTests {
    private func fixture() throws -> VideoInfo {
        let url = try #require(Bundle.module.url(forResource: "video", withExtension: "json", subdirectory: "Fixtures"))
        return try VideoInfo.decode(Data(contentsOf: url))
    }

    @Test func decodesFixture() throws {
        let info = try fixture()
        #expect(!info.id.isEmpty)
        #expect(!info.title.isEmpty)
        #expect(!info.isPlaylist)
        #expect(info.thumbnail != nil)
        #expect(!info.formats.isEmpty)
        #expect(info.formattedDuration != nil)
    }

    @Test func qualitiesAreLimitedToAvailableHeights() throws {
        let info = try fixture()
        let maxHeight = try #require(info.maxHeight)
        let qualities = info.supportedQualities
        #expect(qualities.first == .best)
        #expect(qualities.allSatisfy { ($0.height ?? 0) <= Int(Double(maxHeight) * 1.1) })
        #expect(info.availableHeights == info.availableHeights.sorted(by: >))
    }

    @Test func decodesMinimalPlaylist() throws {
        let data = Data(#"{"_type":"playlist","id":"PL1","title":"Mix","entries":[]}"#.utf8)
        let info = try VideoInfo.decode(data)
        #expect(info.isPlaylist)
        #expect(info.formats.isEmpty)
        #expect(info.supportedQualities == VideoQuality.allCases)
    }

    @Test func durationFormatting() throws {
        let data = Data(#"{"id":"x","title":"t","duration":3725}"#.utf8)
        #expect(try VideoInfo.decode(data).formattedDuration == "1:02:05")
        let short = Data(#"{"id":"x","title":"t","duration":65.4}"#.utf8)
        #expect(try VideoInfo.decode(short).formattedDuration == "1:05")
    }

    @Test func optionSummaries() {
        #expect(DownloadOptions(kind: .video, container: .mp4, videoQuality: .p1080).summary == "MP4 · 1080p")
        #expect(DownloadOptions(kind: .audio, audioFormat: .mp3, audioQuality: .k320).summary == "MP3 · 320 kbps")
        #expect(DownloadOptions(kind: .audio, audioFormat: .flac).summary == "FLAC")
    }
}

@Suite struct FormattingTests {
    @Test func eta() {
        #expect(Formatting.eta(42) == "42s left")
        #expect(Formatting.eta(125) == "2:05 left")
        #expect(Formatting.eta(3725) == "1:02:05 left")
    }
}
