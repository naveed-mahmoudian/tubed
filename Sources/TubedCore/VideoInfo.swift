import Foundation

/// The small subset of yt-dlp's `-J` output that Tubed uses.
public struct VideoInfo: Decodable, Sendable, Hashable {
    public struct Format: Decodable, Sendable, Hashable {
        public var formatID: String
        public var ext: String?
        public var height: Int?
        public var vcodec: String?
        public var acodec: String?
        public var filesize: Int64?
        public var filesizeApprox: Int64?

        enum CodingKeys: String, CodingKey {
            case formatID = "format_id", ext, height, vcodec, acodec
            case filesize, filesizeApprox = "filesize_approx"
        }

        public var hasVideo: Bool { (vcodec ?? "none") != "none" && height != nil }
        public var hasAudio: Bool { (acodec ?? "none") != "none" }
    }

    public var id: String
    public var title: String
    public var type: String?
    public var uploader: String?
    public var channel: String?
    public var duration: Double?
    public var thumbnail: URL?
    public var webpageURL: URL?
    public var formats: [Format]
    public var isLive: Bool?

    enum CodingKeys: String, CodingKey {
        case id, title, type = "_type", uploader, channel, duration, thumbnail
        case webpageURL = "webpage_url", formats, isLive = "is_live"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Untitled"
        type = try c.decodeIfPresent(String.self, forKey: .type)
        uploader = try c.decodeIfPresent(String.self, forKey: .uploader)
        channel = try c.decodeIfPresent(String.self, forKey: .channel)
        duration = try c.decodeIfPresent(Double.self, forKey: .duration)
        thumbnail = try? c.decodeIfPresent(URL.self, forKey: .thumbnail)
        webpageURL = try? c.decodeIfPresent(URL.self, forKey: .webpageURL)
        formats = (try? c.decodeIfPresent([Format].self, forKey: .formats)) ?? []
        isLive = try c.decodeIfPresent(Bool.self, forKey: .isLive)
    }

    public static func decode(_ data: Data) throws -> VideoInfo {
        try JSONDecoder().decode(VideoInfo.self, from: data)
    }

    public var isPlaylist: Bool { type == "playlist" || type == "multi_video" }

    public var author: String? { channel ?? uploader }

    /// Distinct video heights offered, highest first.
    public var availableHeights: [Int] {
        Array(Set(formats.filter(\.hasVideo).compactMap(\.height))).sorted(by: >)
    }

    public var maxHeight: Int? { availableHeights.first }

    /// The quality presets that make sense for this video: "Best" plus every
    /// preset at or below the highest available resolution.
    public var supportedQualities: [VideoQuality] {
        guard let maxHeight else { return VideoQuality.allCases }
        return VideoQuality.allCases.filter { q in
            guard let h = q.height else { return true }
            // Allow a little slack for odd sizes such as 1920x1036.
            return h <= Int(Double(maxHeight) * 1.1)
        }
    }

    /// Whether an H.264 stream exists at or above the given height.
    public func hasH264(atLeast height: Int) -> Bool {
        formats.contains { ($0.vcodec ?? "").hasPrefix("avc1") && ($0.height ?? 0) >= height }
    }

    public var formattedDuration: String? {
        guard let duration, duration > 0 else { return nil }
        return Format.duration(duration)
    }
}

extension VideoInfo.Format {
    static func duration(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0
            ? String(format: "%d:%02d:%02d", h, m, sec)
            : String(format: "%d:%02d", m, sec)
    }
}
