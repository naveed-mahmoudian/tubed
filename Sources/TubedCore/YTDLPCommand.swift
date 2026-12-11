import Foundation

/// Builds yt-dlp argument lists. Pure: no file system or process access.
public enum YTDLPCommand {
    /// Marker that prefixes Tubed's machine-readable progress lines.
    public static let progressMarker = "TUBED|"
    /// Marker that prefixes the final file path line.
    public static let pathMarker = "TUBEDPATH|"
    /// Marker that prefixes the suggested file name printed during the info fetch.
    public static let filenameMarker = "TUBEDFILENAME|"

    /// Arguments shared by every invocation.
    static func common(tools: ToolPaths, extras: ExtraOptions) -> [String] {
        var args = [
            "--ignore-config",
            "--no-playlist",
            "--js-runtimes", "deno:\(tools.deno.path)",
            "--ffmpeg-location", tools.ffmpeg.deletingLastPathComponent().path,
        ]
        if extras.cookies != .none {
            args += ["--cookies-from-browser", extras.cookies.rawValue]
        }
        return args
    }

    /// Fetches metadata (title, thumbnail, formats) without downloading. Prints two
    /// lines: the file name the naming template produces (after `filenameMarker`),
    /// then the full info JSON (equivalent to `-J`).
    public static func infoArguments(url: String, tools: ToolPaths, extras: ExtraOptions) -> [String] {
        common(tools: tools, extras: extras) + [
            "--output", template(extras),
            "--print", "\(filenameMarker)%(filename)s",
            "--print", "%()j",
            "--no-warnings",
            "--", url,
        ]
    }

    static func template(_ extras: ExtraOptions) -> String {
        let t = extras.filenameTemplate.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? ExtraOptions.defaultTemplate : t
    }

    /// Arguments to download using a previously saved `-J` file, so yt-dlp skips
    /// the slow extraction step a second time.
    /// `outputTemplate` overrides the naming template from Settings (used when the
    /// user typed a name for this download).
    public static func downloadArguments(
        source: Source,
        destination: URL,
        options: DownloadOptions,
        extras: ExtraOptions,
        tools: ToolPaths,
        outputTemplate: String? = nil
    ) -> [String] {
        var args = common(tools: tools, extras: extras)

        args += [
            "--paths", destination.path,
            "--output", outputTemplate ?? template(extras),
            "--newline",
            "--progress",
            "--progress-template",
            "download:\(progressMarker)%(progress.status)s|%(progress.downloaded_bytes)s|%(progress.total_bytes)s|%(progress.total_bytes_estimate)s|%(progress.speed)s|%(progress.eta)s|%(info.vcodec)s",
            "--print", "after_move:\(pathMarker)%(filepath)s",
            "--no-overwrites",
        ]
        if !extras.keepUploadDate { args.append("--no-mtime") }

        switch options.kind {
        case .video: args += videoArguments(options, extras: extras)
        case .audio: args += audioArguments(options)
        }

        args += postprocessArguments(options, extras: extras)

        switch source {
        case .infoJSON(let file): args += ["--load-info-json", file.path]
        case .url(let url): args += ["--", url]
        }
        return args
    }

    public enum Source: Sendable, Hashable {
        case url(String)
        case infoJSON(URL)
    }

    static func videoArguments(_ o: DownloadOptions, extras: ExtraOptions) -> [String] {
        let res = o.videoQuality.height.map { "res:\($0)" }
        var sort: [String] = []
        let format: String
        switch o.container {
        case .mp4:
            format = "bv*+ba/b"
            sort = [res, extras.appleCompatible ? "vcodec:h264" : nil, "acodec:aac"].compactMap { $0 }
        case .mkv:
            format = "bv*+ba/b"
            sort = [res].compactMap { $0 }
        case .webm:
            format = "bv*[ext=webm]+ba[ext=webm]/bv*+ba/b"
            sort = [res, "vcodec:vp9", "acodec:opus"].compactMap { $0 }
        }
        var args = ["--format", format]
        if !sort.isEmpty { args += ["--format-sort", sort.joined(separator: ",")] }
        args += ["--merge-output-format", o.container.rawValue]
        if o.container != .webm {
            // If the pick is a single pre-merged file in another container, remux it.
            args += ["--remux-video", o.container.rawValue]
        }
        return args
    }

    static func audioArguments(_ o: DownloadOptions) -> [String] {
        var args: [String]
        switch o.audioFormat {
        case .m4a: args = ["--format", "ba[ext=m4a]/ba/b"]
        case .opus: args = ["--format", "ba[acodec=opus]/ba/b"]
        default: args = ["--format", "ba/b"]
        }
        args.append("--extract-audio")
        if o.audioFormat != .original {
            args += ["--audio-format", o.audioFormat.rawValue]
        }
        if o.audioFormat.isLossy {
            args += ["--audio-quality", o.audioQuality.argument]
        }
        return args
    }

    static func postprocessArguments(_ o: DownloadOptions, extras: ExtraOptions) -> [String] {
        var args: [String] = []
        let thumbOK = o.kind == .video ? o.container.supportsThumbnail : o.audioFormat.supportsThumbnail
        if extras.embedThumbnail && thumbOK {
            args += ["--embed-thumbnail", "--convert-thumbnails", "jpg"]
        }
        if extras.embedMetadata { args.append("--embed-metadata") }
        if extras.embedChapters { args.append("--embed-chapters") }

        if extras.subtitles && o.kind == .video {
            let langs = extras.subtitleLanguages
                .split(whereSeparator: { $0 == "," || $0 == " " })
                .map(String.init)
                .filter { !$0.isEmpty }
            args.append("--write-subs")
            if extras.autoSubtitles { args.append("--write-auto-subs") }
            args += ["--sub-langs", langs.isEmpty ? "en" : langs.joined(separator: ",")]
            if extras.embedSubtitles {
                args.append("--embed-subs")
            } else {
                args += ["--convert-subs", "srt"]
            }
        }
        return args
    }
}
