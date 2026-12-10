import Foundation

/// One line of yt-dlp output, interpreted.
public enum OutputEvent: Equatable, Sendable {
    case progress(DownloadProgress)
    case finalPath(String)
    case error(String)
    case other(String)
}

public struct DownloadProgress: Equatable, Sendable {
    public enum Stream: Sendable { case video, audio }

    public var status: String
    public var downloadedBytes: Int64?
    public var totalBytes: Int64?
    public var speed: Double?   // bytes per second
    public var eta: Int?        // seconds
    public var stream: Stream

    public var fraction: Double? {
        guard let total = totalBytes, total > 0, let done = downloadedBytes else { return nil }
        return min(1, max(0, Double(done) / Double(total)))
    }

    public var isFinished: Bool { status == "finished" }
}

public enum ProgressParser {
    public static func parse(_ rawLine: String) -> OutputEvent {
        let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)

        if line.hasPrefix(YTDLPCommand.pathMarker) {
            return .finalPath(String(line.dropFirst(YTDLPCommand.pathMarker.count)))
        }
        if line.hasPrefix(YTDLPCommand.progressMarker) {
            let fields = line.dropFirst(YTDLPCommand.progressMarker.count)
                .split(separator: "|", omittingEmptySubsequences: false)
                .map(String.init)
            guard fields.count >= 7 else { return .other(line) }
            let total = int64(fields[2]) ?? int64(fields[3])
            let vcodec = fields[6]
            let stream: DownloadProgress.Stream = (vcodec == "none" || vcodec == "NA" || vcodec.isEmpty) ? .audio : .video
            return .progress(DownloadProgress(
                status: fields[0],
                downloadedBytes: int64(fields[1]),
                totalBytes: total,
                speed: double(fields[4]),
                eta: int(fields[5]),
                stream: stream
            ))
        }
        if line.hasPrefix("ERROR:") {
            return .error(String(line.dropFirst("ERROR:".count)).trimmingCharacters(in: .whitespaces))
        }
        return .other(line)
    }

    private static func int64(_ s: String) -> Int64? {
        if let i = Int64(s) { return i }
        if let d = Double(s), d.isFinite { return Int64(d) }
        return nil
    }

    private static func int(_ s: String) -> Int? {
        if let i = Int(s) { return i }
        if let d = Double(s), d.isFinite { return Int(d) }
        return nil
    }

    private static func double(_ s: String) -> Double? {
        guard let d = Double(s), d.isFinite else { return nil }
        return d
    }
}

public enum Formatting {
    public static func bytes(_ n: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
    }

    public static func speed(_ bps: Double) -> String {
        bytes(Int64(bps)) + "/s"
    }

    public static func eta(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds)s left" }
        let m = seconds / 60, s = seconds % 60
        if m < 60 { return String(format: "%d:%02d left", m, s) }
        return String(format: "%d:%02d:%02d left", m / 60, m % 60, s)
    }
}
