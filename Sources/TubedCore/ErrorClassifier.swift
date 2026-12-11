import Foundation

/// Turns yt-dlp error text into something a person can act on.
public struct FriendlyError: Equatable, Sendable, Codable {
    public enum Suggestion: String, Equatable, Sendable, Codable {
        case useCookies
        case updateYTDLP
        case reinstallComponents
        case none
    }

    public var message: String
    public var suggestion: Suggestion

    public init(message: String, suggestion: Suggestion) {
        self.message = message
        self.suggestion = suggestion
    }
}

public enum ErrorClassifier {
    public static func classify(_ errorText: String) -> FriendlyError {
        let t = errorText.lowercased()

        func has(_ needles: String...) -> Bool { needles.contains { t.contains($0) } }

        if has("sign in to confirm you", "not a bot") {
            return .init(message: "YouTube wants to confirm you're not a bot. Turn on browser cookies in Settings → Cookies and try again.", suggestion: .useCookies)
        }
        if has("sign in to confirm your age", "age-restricted", "inappropriate for some users") {
            return .init(message: "This video is age-restricted. Sign in to YouTube in your browser and enable cookies in Settings → Cookies.", suggestion: .useCookies)
        }
        if has("members-only", "join this channel", "available to this channel's members") {
            return .init(message: "This video is for channel members only. Enable cookies from a browser signed in to an account with access.", suggestion: .useCookies)
        }
        if has("private video") {
            return .init(message: "This video is private.", suggestion: .none)
        }
        if has("video unavailable", "page is currently unavailable", "this video has been removed", "is not available", "has been terminated") {
            return .init(message: "This video is unavailable. It may have been removed or blocked in your region.", suggestion: .none)
        }
        if has("is not a valid url", "unsupported url", "no video formats found", "unable to extract") && !has("javascript") {
            if has("unsupported url", "is not a valid url") {
                return .init(message: "That doesn't look like a supported video link.", suggestion: .none)
            }
            return .init(message: "yt-dlp couldn't read this page. YouTube may have changed. Try updating yt-dlp.", suggestion: .updateYTDLP)
        }
        if has("no supported javascript runtime", "js runtime", "challenge solving failed", "n challenge", "signature solving failed") {
            return .init(message: "The YouTube challenge solver failed. Try updating yt-dlp, or reinstall components in Settings.", suggestion: .reinstallComponents)
        }
        if has("ffmpeg not found", "ffprobe not found", "ffmpeg is not installed") {
            return .init(message: "ffmpeg is missing. Reinstall components in Settings → Components.", suggestion: .reinstallComponents)
        }
        if has("could not copy", "cookie", "keychain", "operation not permitted") && has("cookie", "safari", "keychain") {
            return .init(message: "Couldn't read browser cookies. For Safari, give Tubed Full Disk Access in System Settings → Privacy & Security; for Chrome-based browsers, allow the Keychain prompt.", suggestion: .none)
        }
        if has("http error 403", "forbidden") {
            return .init(message: "YouTube refused the download (HTTP 403). Updating yt-dlp usually fixes this.", suggestion: .updateYTDLP)
        }
        if has("http error 429", "too many requests") {
            return .init(message: "YouTube is rate-limiting you. Wait a bit, or enable browser cookies.", suggestion: .useCookies)
        }
        if has("no space left") {
            return .init(message: "There's no space left on the destination disk.", suggestion: .none)
        }
        if has("permission denied") {
            return .init(message: "Tubed can't write to the chosen folder. Pick a different download location.", suggestion: .none)
        }
        if has("getaddrinfo", "nodename nor servname", "network is unreachable", "timed out", "connection reset", "internet connection") {
            return .init(message: "Network problem. Check your internet connection and try again.", suggestion: .none)
        }
        if has("live event will begin", "premieres in", "this live event") {
            return .init(message: "This stream hasn't started yet.", suggestion: .none)
        }

        // Unknown: pass yt-dlp's text through, minus its "[extractor] id: " prefix.
        var trimmed = errorText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = trimmed.range(of: #"^\[[^\]]+\]\s*[^:\s]+:\s*"#, options: .regularExpression) {
            trimmed.removeSubrange(r)
        }
        return .init(message: trimmed.isEmpty ? "The download failed." : trimmed, suggestion: .none)
    }
}
