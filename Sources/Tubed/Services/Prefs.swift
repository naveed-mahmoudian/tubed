import Foundation
import TubedCore

/// UserDefaults keys (used with @AppStorage in views and read directly elsewhere).
enum Prefs {
    static let destinationPath = "destinationPath"
    static let mediaKind = "mediaKind"
    static let videoContainer = "videoContainer"
    static let videoQuality = "videoQuality"
    static let audioFormat = "audioFormat"
    static let audioQuality = "audioQuality"

    static let filenameTemplate = "filenameTemplate"
    static let maxConcurrent = "maxConcurrent"
    static let appleCompatible = "appleCompatible"
    static let notifyWhenDone = "notifyWhenDone"
    static let revealWhenDone = "revealWhenDone"
    static let keepUploadDate = "keepUploadDate"

    static let embedThumbnail = "embedThumbnail"
    static let embedMetadata = "embedMetadata"
    static let embedChapters = "embedChapters"
    static let subtitles = "subtitles"
    static let subtitleLanguages = "subtitleLanguages"
    static let autoSubtitles = "autoSubtitles"
    static let embedSubtitles = "embedSubtitles"

    static let cookieBrowser = "cookieBrowser"

    /// Pre-1.1 setting (yt-dlp only); seeds `autoUpdateComponents`.
    static let autoUpdateYtdlp = "autoUpdateYtdlp"
    static let autoUpdateComponents = "autoUpdateComponents"
    static let autoUpdateApp = "autoUpdateApp"
    static let skippedAppVersion = "skippedAppVersion"
    static let skippedToolVersions = "skippedToolVersions"
    static let lastAppUpdateCheck = "lastAppUpdateCheck"
    static let ytdlpChannel = "ytdlpChannel"
    static let customYtdlpPath = "customYtdlpPath"
    static let customFfmpegPath = "customFfmpegPath"
    static let customDenoPath = "customDenoPath"

    static let toolVersions = "toolVersions"
    static let lastUpdateCheck = "lastUpdateCheck"

    static func registerDefaults() {
        let d = UserDefaults.standard
        d.register(defaults: [
            destinationPath: defaultDownloads.path,
            mediaKind: MediaKind.video.rawValue,
            videoContainer: VideoContainer.mp4.rawValue,
            videoQuality: VideoQuality.p1080.rawValue,
            audioFormat: AudioFormat.mp3.rawValue,
            audioQuality: AudioQuality.k320.rawValue,
            filenameTemplate: ExtraOptions.defaultTemplate,
            maxConcurrent: 2,
            appleCompatible: true,
            notifyWhenDone: true,
            revealWhenDone: false,
            keepUploadDate: false,
            embedThumbnail: true,
            embedMetadata: true,
            embedChapters: true,
            subtitles: false,
            subtitleLanguages: "en",
            autoSubtitles: false,
            embedSubtitles: true,
            cookieBrowser: CookieBrowser.none.rawValue,
            autoUpdateApp: true,
            // Someone who turned off yt-dlp auto-updates before 1.1 keeps them off.
            autoUpdateComponents: d.object(forKey: autoUpdateYtdlp) as? Bool ?? true,
            ytdlpChannel: "stable",
        ])
    }

    static var defaultDownloads: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appending(path: "Downloads")
    }

    /// Current Settings values as yt-dlp command options.
    static func extraOptions() -> ExtraOptions {
        let d = UserDefaults.standard
        var e = ExtraOptions()
        e.appleCompatible = d.bool(forKey: appleCompatible)
        e.embedThumbnail = d.bool(forKey: embedThumbnail)
        e.embedMetadata = d.bool(forKey: embedMetadata)
        e.embedChapters = d.bool(forKey: embedChapters)
        e.subtitles = d.bool(forKey: subtitles)
        e.subtitleLanguages = d.string(forKey: subtitleLanguages) ?? "en"
        e.autoSubtitles = d.bool(forKey: autoSubtitles)
        e.embedSubtitles = d.bool(forKey: embedSubtitles)
        e.cookies = CookieBrowser(rawValue: d.string(forKey: cookieBrowser) ?? "") ?? .none
        e.filenameTemplate = d.string(forKey: filenameTemplate) ?? ExtraOptions.defaultTemplate
        e.keepUploadDate = d.bool(forKey: keepUploadDate)
        return e
    }
}
