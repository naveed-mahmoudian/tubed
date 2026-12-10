import Foundation

public enum MediaKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case video, audio
    public var id: String { rawValue }
    public var label: String { self == .video ? "Video" : "Audio Only" }
}

public enum VideoContainer: String, CaseIterable, Codable, Sendable, Identifiable {
    case mp4, mkv, webm
    public var id: String { rawValue }
    public var label: String { rawValue.uppercased() }
    public var detail: String {
        switch self {
        case .mp4: "Plays everywhere"
        case .mkv: "Any codec, best quality"
        case .webm: "VP9/AV1 + Opus"
        }
    }
    /// Containers that can carry embedded cover art via yt-dlp.
    public var supportsThumbnail: Bool { self != .webm }
}

public enum VideoQuality: Int, CaseIterable, Codable, Sendable, Identifiable {
    case best = 0
    case p2160 = 2160, p1440 = 1440, p1080 = 1080, p720 = 720, p480 = 480, p360 = 360

    public var id: Int { rawValue }
    public var height: Int? { self == .best ? nil : rawValue }
    public var label: String {
        switch self {
        case .best: "Best Available"
        case .p2160: "2160p (4K)"
        case .p1440: "1440p (2K)"
        default: "\(rawValue)p"
        }
    }
}

public enum AudioFormat: String, CaseIterable, Codable, Sendable, Identifiable {
    case mp3, m4a, opus, flac, wav, original
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .original: "Original"
        case .m4a: "M4A (AAC)"
        default: rawValue.uppercased()
        }
    }
    public var detail: String {
        switch self {
        case .mp3: "Most compatible"
        case .m4a: "Apple devices"
        case .opus: "Small, high quality"
        case .flac: "Lossless container"
        case .wav: "Uncompressed"
        case .original: "No re-encoding"
        }
    }
    /// Whether a bitrate choice makes sense for this format.
    public var isLossy: Bool { self == .mp3 || self == .m4a || self == .opus }
    public var supportsThumbnail: Bool { self != .wav }
}

public enum AudioQuality: String, CaseIterable, Codable, Sendable, Identifiable {
    case best, k320, k256, k192, k128
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .best: "Best (VBR)"
        case .k320: "320 kbps"
        case .k256: "256 kbps"
        case .k192: "192 kbps"
        case .k128: "128 kbps"
        }
    }
    /// Value for yt-dlp's `--audio-quality`.
    public var argument: String {
        switch self {
        case .best: "0"
        case .k320: "320K"
        case .k256: "256K"
        case .k192: "192K"
        case .k128: "128K"
        }
    }
}

public enum CookieBrowser: String, CaseIterable, Codable, Sendable, Identifiable {
    case none, safari, chrome, firefox, brave, edge, vivaldi, opera, chromium
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .none: "None"
        case .safari: "Safari"
        case .chrome: "Google Chrome"
        case .firefox: "Firefox"
        case .brave: "Brave"
        case .edge: "Microsoft Edge"
        case .vivaldi: "Vivaldi"
        case .opera: "Opera"
        case .chromium: "Chromium"
        }
    }
}

/// What the user picked in the main window for one download.
public struct DownloadOptions: Codable, Sendable, Hashable {
    public var kind: MediaKind
    public var container: VideoContainer
    public var videoQuality: VideoQuality
    public var audioFormat: AudioFormat
    public var audioQuality: AudioQuality

    public init(
        kind: MediaKind = .video,
        container: VideoContainer = .mp4,
        videoQuality: VideoQuality = .p1080,
        audioFormat: AudioFormat = .mp3,
        audioQuality: AudioQuality = .k320
    ) {
        self.kind = kind
        self.container = container
        self.videoQuality = videoQuality
        self.audioFormat = audioFormat
        self.audioQuality = audioQuality
    }

    /// Short human summary, e.g. "MP4 · 1080p" or "MP3 · 320 kbps".
    public var summary: String {
        switch kind {
        case .video:
            let q = videoQuality == .best ? "Best" : "\(videoQuality.rawValue)p"
            return "\(container.label) · \(q)"
        case .audio:
            return audioFormat.isLossy
                ? "\(audioFormat.label) · \(audioQuality.label)"
                : audioFormat.label
        }
    }
}

/// App-wide preferences that affect the yt-dlp command (from Settings).
public struct ExtraOptions: Sendable, Hashable {
    public var appleCompatible: Bool = true
    public var embedThumbnail: Bool = true
    public var embedMetadata: Bool = true
    public var embedChapters: Bool = true
    public var subtitles: Bool = false
    public var subtitleLanguages: String = "en"
    public var autoSubtitles: Bool = false
    public var embedSubtitles: Bool = true
    public var cookies: CookieBrowser = .none
    public var filenameTemplate: String = ExtraOptions.defaultTemplate
    public var keepUploadDate: Bool = false

    public static let defaultTemplate = "%(title)s [%(id)s].%(ext)s"

    public init() {}
}

/// Where the helper binaries live.
public struct ToolPaths: Sendable, Hashable {
    public var ytdlp: URL
    public var ffmpeg: URL
    public var deno: URL

    public init(ytdlp: URL, ffmpeg: URL, deno: URL) {
        self.ytdlp = ytdlp
        self.ffmpeg = ffmpeg
        self.deno = deno
    }
}
