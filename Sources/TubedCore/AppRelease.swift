import Foundation

/// A dotted numeric version such as "1.0.1" or "v1.1". Missing parts count as 0,
/// so "1.1" == "1.1.0".
public struct AppVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    public let parts: [Int]

    public init?(_ string: String) {
        var s = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") { s.removeFirst() }
        // Ignore any pre-release/build suffix ("1.2-beta", "1.2+5").
        if let cut = s.firstIndex(where: { $0 == "-" || $0 == "+" || $0 == " " }) { s = String(s[..<cut]) }
        let pieces = s.split(separator: ".", omittingEmptySubsequences: false)
        guard !pieces.isEmpty, pieces.count <= 4 else { return nil }
        var parts: [Int] = []
        for piece in pieces {
            guard !piece.isEmpty, piece.allSatisfy(\.isASCII), let n = Int(piece), n >= 0 else { return nil }
            parts.append(n)
        }
        while parts.count > 1, parts.last == 0 { parts.removeLast() }
        self.parts = parts
    }

    public static func < (a: AppVersion, b: AppVersion) -> Bool {
        for i in 0..<max(a.parts.count, b.parts.count) {
            let x = i < a.parts.count ? a.parts[i] : 0
            let y = i < b.parts.count ? b.parts[i] : 0
            if x != y { return x < y }
        }
        return false
    }

    /// "1.0", "1.0.1", "1.1": always at least major.minor.
    public var description: String {
        (parts.count < 2 ? parts + [0] : parts).map(String.init).joined(separator: ".")
    }
}

/// The subset of GitHub's "latest release" API response Tubed needs.
public struct AppRelease: Decodable, Sendable, Equatable {
    public struct Asset: Decodable, Sendable, Equatable {
        public var name: String
        public var size: Int64
        public var downloadURL: URL
        /// GitHub's "sha256:<hex>" digest of the uploaded file.
        public var digest: String?

        enum CodingKeys: String, CodingKey {
            case name, size, digest
            case downloadURL = "browser_download_url"
        }

        public init(name: String, size: Int64, downloadURL: URL, digest: String?) {
            self.name = name
            self.size = size
            self.downloadURL = downloadURL
            self.digest = digest
        }

        /// The lowercase hex SHA-256 from `digest`, if it is a well-formed one.
        public var sha256: String? {
            guard let digest, digest.lowercased().hasPrefix("sha256:") else { return nil }
            let hex = digest.dropFirst("sha256:".count).lowercased()
            guard hex.count == 64, hex.allSatisfy(\.isHexDigit) else { return nil }
            return String(hex)
        }
    }

    public var tag: String
    public var name: String?
    public var notes: String?
    public var pageURL: URL
    public var isDraft: Bool
    public var isPrerelease: Bool
    public var assets: [Asset]

    enum CodingKeys: String, CodingKey {
        case tag = "tag_name"
        case name
        case notes = "body"
        case pageURL = "html_url"
        case isDraft = "draft"
        case isPrerelease = "prerelease"
        case assets
    }

    public init(tag: String, name: String?, notes: String?, pageURL: URL, isDraft: Bool = false, isPrerelease: Bool = false, assets: [Asset]) {
        self.tag = tag
        self.name = name
        self.notes = notes
        self.pageURL = pageURL
        self.isDraft = isDraft
        self.isPrerelease = isPrerelease
        self.assets = assets
    }

    public var version: AppVersion? { AppVersion(tag) }

    /// The zip built for this Mac: "Tubed-<v>-AppleSilicon.zip" or "Tubed-<v>-Intel.zip",
    /// falling back to a universal build if one is published.
    public func asset(appleSilicon: Bool) -> Asset? {
        let suffix = appleSilicon ? "-applesilicon.zip" : "-intel.zip"
        if let a = assets.first(where: { $0.name.lowercased().hasSuffix(suffix) }) { return a }
        return assets.first { a in
            let n = a.name.lowercased()
            return n == "tubed.zip" || n.hasSuffix("-universal.zip")
        }
    }

    /// The release notes without the checksum block and install boilerplate, for
    /// showing in the update prompt.
    public var displayNotes: String {
        guard let notes else { return "" }
        var out: [Substring] = []
        var skipping = false
        for line in notes.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#") {
                let heading = trimmed.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces).lowercased()
                skipping = ["checksum", "sha-256", "sha256", "which file", "install", "updating from", "update from"]
                    .contains { heading.contains($0) }
                if skipping { continue }
            }
            if !skipping { out.append(line) }
        }
        return out.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
