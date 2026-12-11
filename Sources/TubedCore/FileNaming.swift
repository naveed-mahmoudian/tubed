import Foundation

/// A ready-made yt-dlp output template offered in Settings.
public struct FilenamePreset: Identifiable, Hashable, Sendable {
    public var id: String { template }
    public let label: String
    public let template: String
}

/// File naming: recommended templates, turning a plain name the user typed into a
/// safe yt-dlp template, and a small local renderer for previews.
public enum FileNaming {
    public static let presets: [FilenamePreset] = [
        .init(label: "Title", template: "%(title)s.%(ext)s"),
        .init(label: "Title [Video ID]", template: ExtraOptions.defaultTemplate),
        .init(label: "Channel - Title", template: "%(channel,uploader)s - %(title)s.%(ext)s"),
        .init(label: "Title - Channel", template: "%(title)s - %(channel,uploader)s.%(ext)s"),
        .init(label: "Upload Date - Title", template: "%(upload_date>%Y-%m-%d)s - %(title)s.%(ext)s"),
        .init(label: "Channel Folder / Title", template: "%(channel,uploader)s/%(title)s.%(ext)s"),
    ]

    public static func preset(for template: String) -> FilenamePreset? {
        presets.first { $0.template == template }
    }

    /// Longest name we allow, in UTF-8 bytes. macOS allows 255; leave room for
    /// the extension and yt-dlp's temporary suffixes (".f137.mp4.part").
    static let maxNameBytes = 200

    /// Cleans a name the user typed so it's a single, valid macOS file name.
    /// Returns nil if nothing usable is left (meaning "use the default name").
    public static func sanitize(_ raw: String) -> String? {
        var s = raw.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
            .map(String.init).joined()
        // "/" would create folders; ":" shows up as "/" in Finder.
        s = s.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        // A leading dot would hide the file.
        while s.hasPrefix(".") { s.removeFirst() }
        s = s.trimmingCharacters(in: .whitespaces)
        // Don't let the user's text end in a dot or space before the extension.
        while let last = s.last, last == "." || last == " " { s.removeLast() }
        while s.utf8.count > maxNameBytes { s.removeLast() }
        return s.isEmpty ? nil : s
    }

    /// Escapes literal text for use inside a yt-dlp output template.
    public static func escapeForTemplate(_ text: String) -> String {
        text.replacingOccurrences(of: "%", with: "%%")
    }

    /// A template that names the file exactly `name` (plus the real extension),
    /// optionally inside `folder` (a relative path such as "Channel Name").
    public static func literalTemplate(name: String, folder: String? = nil) -> String {
        let base = escapeForTemplate(name) + ".%(ext)s"
        guard let folder, !folder.isEmpty else { return base }
        return escapeForTemplate(folder) + "/" + base
    }

    /// Splits yt-dlp's suggested relative filename ("Folder/Name.webm") into
    /// its folder ("Folder", or nil) and the name without extension ("Name").
    public static func split(suggested filename: String) -> (folder: String?, name: String) {
        let url = URL(fileURLWithPath: filename, relativeTo: URL(fileURLWithPath: "/"))
        let name = url.deletingPathExtension().lastPathComponent
        let components = filename.split(separator: "/", omittingEmptySubsequences: true)
        let folder = components.count > 1 ? components.dropLast().joined(separator: "/") : nil
        return (folder, name)
    }

    /// The extension the finished file will have, when it's known up front.
    public static func finalExtension(for options: DownloadOptions) -> String? {
        switch options.kind {
        case .video: options.container.rawValue
        case .audio: options.audioFormat == .original ? nil : options.audioFormat.rawValue
        }
    }

    // MARK: - Preview renderer

    /// Example values used to preview templates in Settings.
    public static let sampleValues: [String: String] = [
        "title": "Me at the zoo",
        "id": "jNQXAC9IVRw",
        "channel": "jawed",
        "uploader": "jawed",
        "upload_date": "20050424",
        "ext": "mp4",
        "height": "1080",
        "width": "1920",
        "resolution": "1920x1080",
        "duration": "19",
        "duration_string": "0:19",
        "view_count": "350000000",
        "playlist_index": "NA",
    ]

    /// Renders a yt-dlp output template with `values`. Supports the common syntax:
    /// `%(field)s`, alternatives `%(a,b)s`, defaults `%(field|default)s`, date
    /// formatting `%(upload_date>%Y-%m-%d)s` and `%%`. It's for previews only:
    /// yt-dlp does the real naming.
    public static func render(_ template: String, values: [String: String] = sampleValues) -> String {
        var out = ""
        var i = template.startIndex
        while i < template.endIndex {
            let c = template[i]
            guard c == "%" else { out.append(c); i = template.index(after: i); continue }
            let next = template.index(after: i)
            if next < template.endIndex, template[next] == "%" {
                out.append("%")
                i = template.index(after: next)
                continue
            }
            guard next < template.endIndex, template[next] == "(",
                  let close = template[next...].firstIndex(of: ")")
            else { out.append(c); i = next; continue }
            let field = String(template[template.index(after: next)..<close])
            // Skip printf-style flags/width, then the conversion letter.
            var j = template.index(after: close)
            while j < template.endIndex, "0123456789.-+ #".contains(template[j]) { j = template.index(after: j) }
            if j < template.endIndex { j = template.index(after: j) }
            out += value(of: field, in: values)
            i = j
        }
        return out
    }

    private static func value(of expression: String, in values: [String: String]) -> String {
        var expr = Substring(expression)
        var fallback = "NA"
        if let bar = expr.firstIndex(of: "|") {
            fallback = String(expr[expr.index(after: bar)...])
            expr = expr[..<bar]
        }
        for alternative in expr.split(separator: ",") {
            var key = Substring(alternative)
            var format: String?
            if let gt = key.firstIndex(of: ">") {
                format = String(key[key.index(after: gt)...])
                key = key[..<gt]
            }
            guard let v = values[String(key).trimmingCharacters(in: .whitespaces)], v != "NA" else { continue }
            if let format { return formatDate(v, format) }
            // Field values can't contain "/" (yt-dlp substitutes a look-alike).
            return v.replacingOccurrences(of: "/", with: "⧸")
        }
        return fallback
    }

    /// Formats a yyyymmdd date with a strftime-like pattern (%Y %m %d %y).
    private static func formatDate(_ yyyymmdd: String, _ format: String) -> String {
        guard yyyymmdd.count == 8 else { return yyyymmdd }
        let y = String(yyyymmdd.prefix(4))
        let m = String(yyyymmdd.dropFirst(4).prefix(2))
        let d = String(yyyymmdd.suffix(2))
        return format
            .replacingOccurrences(of: "%Y", with: y)
            .replacingOccurrences(of: "%y", with: String(y.suffix(2)))
            .replacingOccurrences(of: "%m", with: m)
            .replacingOccurrences(of: "%d", with: d)
    }

    /// Simple checks on a custom template, phrased for people.
    public static func problems(in template: String) -> [String] {
        var issues: [String] = []
        let t = template.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return ["Enter a template, or pick one of the options above."] }
        if !t.contains("%(ext)s") { issues.append("Add .%(ext)s at the end so files get the right extension.") }
        if t.hasPrefix("/") { issues.append("Don't start with / — names are relative to the download folder.") }
        return issues
    }
}
