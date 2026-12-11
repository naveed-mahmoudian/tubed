import Foundation
import Observation
import TubedCore

enum Tool: String, CaseIterable, Identifiable, Sendable {
    case ytdlp, deno, ffmpeg
    var id: String { rawValue }
    var name: String {
        switch self {
        case .ytdlp: "yt-dlp"
        case .deno: "Deno"
        case .ffmpeg: "FFmpeg"
        }
    }
    var role: String {
        switch self {
        case .ytdlp: "Downloader"
        case .deno: "YouTube challenge solver"
        case .ffmpeg: "Merging & conversion"
        }
    }
}

enum CPUArch {
    #if arch(arm64)
    static let current = "arm64"
    #else
    static let current = "x86_64"
    #endif
    static var isAppleSilicon: Bool { current == "arm64" }
}

/// Owns the helper binaries (yt-dlp, Deno, ffmpeg/ffprobe): installs, locates and updates them.
@Observable @MainActor
final class ToolManager {
    // MARK: Locations

    let supportDirectory: URL
    var binDirectory: URL { supportDirectory.appending(path: "bin", directoryHint: .isDirectory) }
    var tempDirectory: URL { supportDirectory.appending(path: "tmp", directoryHint: .isDirectory) }

    private var managedPaths: ToolPaths {
        ToolPaths(
            ytdlp: binDirectory.appending(path: "yt-dlp/yt-dlp_macos"),
            ffmpeg: binDirectory.appending(path: "ffmpeg"),
            deno: binDirectory.appending(path: "deno")
        )
    }

    /// Effective paths, honoring any custom overrides from Settings.
    var paths: ToolPaths {
        let d = UserDefaults.standard
        func custom(_ key: String) -> URL? {
            guard let s = d.string(forKey: key)?.trimmingCharacters(in: .whitespaces), !s.isEmpty,
                  FileManager.default.isExecutableFile(atPath: (s as NSString).expandingTildeInPath)
            else { return nil }
            return URL(fileURLWithPath: (s as NSString).expandingTildeInPath)
        }
        let m = managedPaths
        return ToolPaths(
            ytdlp: custom(Prefs.customYtdlpPath) ?? m.ytdlp,
            ffmpeg: custom(Prefs.customFfmpegPath) ?? m.ffmpeg,
            deno: custom(Prefs.customDenoPath) ?? m.deno
        )
    }

    func path(for tool: Tool) -> URL {
        switch tool {
        case .ytdlp: paths.ytdlp
        case .deno: paths.deno
        case .ffmpeg: paths.ffmpeg
        }
    }

    /// Bumped whenever binaries change on disk, so views re-evaluate `isInstalled`
    /// (SwiftUI can't observe the file system directly).
    private(set) var installGeneration = 0

    func recheck() { installGeneration += 1 }

    func isInstalled(_ tool: Tool) -> Bool {
        _ = installGeneration
        let fm = FileManager.default
        switch tool {
        case .ffmpeg:
            let ffprobe = paths.ffmpeg.deletingLastPathComponent().appending(path: "ffprobe")
            return fm.isExecutableFile(atPath: paths.ffmpeg.path) && fm.isExecutableFile(atPath: ffprobe.path)
        default:
            return fm.isExecutableFile(atPath: path(for: tool).path)
        }
    }

    var missingTools: [Tool] { Tool.allCases.filter { !isInstalled($0) } }
    var isReady: Bool { missingTools.isEmpty }

    // MARK: State

    private(set) var versions: [Tool: String] = [:]
    private(set) var availableUpdates: [Tool: String] = [:]
    private(set) var busy = false
    private(set) var statusText = ""
    private(set) var progress: Double = 0
    private(set) var lastError: String?
    private(set) var lastChecked: Date?

    /// Called when the manager becomes idle, so the download queue can resume.
    var onIdle: (() -> Void)?
    /// Asked before replacing binaries; returns true if downloads are running.
    var downloadsActive: () -> Bool = { false }

    init() {
        if let override = ProcessInfo.processInfo.environment["TUBED_SUPPORT_DIR"], !override.isEmpty {
            supportDirectory = URL(fileURLWithPath: override, isDirectory: true)
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            supportDirectory = base.appending(path: "Tubed", directoryHint: .isDirectory)
        }
        try? FileManager.default.createDirectory(at: binDirectory, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
        cleanTemp()

        let stored = UserDefaults.standard.dictionary(forKey: Prefs.toolVersions) as? [String: String] ?? [:]
        for (k, v) in stored { if let t = Tool(rawValue: k) { versions[t] = v } }
        lastChecked = UserDefaults.standard.object(forKey: Prefs.lastUpdateCheck) as? Date
    }

    private func cleanTemp() {
        let fm = FileManager.default
        for item in (try? fm.contentsOfDirectory(at: tempDirectory, includingPropertiesForKeys: nil)) ?? [] {
            try? fm.removeItem(at: item)
        }
    }

    // MARK: Install

    /// First-run setup: installs whatever is missing.
    func installMissing() async {
        await perform(missingTools, verb: "Downloading")
    }

    func reinstallAll() async {
        await perform(Tool.allCases, verb: "Reinstalling")
    }

    func update(_ tools: [Tool]) async {
        await perform(tools, verb: "Updating")
        availableUpdates = availableUpdates.filter { !tools.contains($0.key) }
    }

    private func perform(_ tools: [Tool], verb: String) async {
        guard !busy, !tools.isEmpty else { return }
        if downloadsActive() {
            lastError = "Finish or cancel active downloads before updating components."
            return
        }
        busy = true
        lastError = nil
        progress = 0
        defer {
            busy = false
            statusText = ""
            onIdle?()
        }
        for (i, tool) in tools.enumerated() {
            statusText = "\(verb) \(tool.name)…"
            let base = Double(i) / Double(tools.count)
            let span = 1.0 / Double(tools.count)
            do {
                try await install(tool) { [weak self] f in
                    Task { @MainActor in self?.progress = base + f * span }
                }
                recheck()
                await refreshVersion(tool)
            } catch {
                if Task.isCancelled { return }
                lastError = "\(tool.name): \(error.localizedDescription)"
                return
            }
        }
        progress = 1
    }

    private func install(_ tool: Tool, progress: @escaping @Sendable (Double) -> Void) async throws {
        let staging = tempDirectory.appending(path: "install-\(tool.rawValue)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: staging) }

        switch tool {
        case .ytdlp: try await installYTDLP(staging: staging, progress: progress)
        case .deno: try await installDeno(staging: staging, progress: progress)
        case .ffmpeg: try await installFFmpeg(staging: staging, progress: progress)
        }
    }

    private var ytdlpRepo: String {
        UserDefaults.standard.string(forKey: Prefs.ytdlpChannel) == "nightly" ? "yt-dlp/yt-dlp-nightly-builds" : "yt-dlp/yt-dlp"
    }

    private func installYTDLP(staging: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        let base = "https://github.com/\(ytdlpRepo)/releases/latest/download/"
        let (sums, _) = try await Installer.text(URL(string: base + "SHA2-256SUMS")!)
        guard let expected = Installer.checksum(for: "yt-dlp_macos.zip", in: sums) else {
            throw InstallError.checksumMissing("yt-dlp_macos.zip")
        }
        let zip = staging.appending(path: "yt-dlp_macos.zip")
        try await Installer.download(URL(string: base + "yt-dlp_macos.zip")!, to: zip) { progress($0 * 0.85) }
        try await Installer.verify(zip, expected: expected, name: "yt-dlp")
        let unpacked = staging.appending(path: "yt-dlp", directoryHint: .isDirectory)
        try await Installer.unzip(zip, into: unpacked)
        let exe = unpacked.appending(path: "yt-dlp_macos")
        guard FileManager.default.fileExists(atPath: exe.path) else { throw InstallError.missingFile("yt-dlp_macos") }
        try await Installer.prepareExecutable(exe)
        progress(0.95)
        try Installer.replace(binDirectory.appending(path: "yt-dlp", directoryHint: .isDirectory), with: unpacked)
        progress(1)
    }

    private func installDeno(staging: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        let arch = CPUArch.isAppleSilicon ? "aarch64" : "x86_64"
        let name = "deno-\(arch)-apple-darwin.zip"
        let url = URL(string: "https://github.com/denoland/deno/releases/latest/download/\(name)")!
        let (sum, _) = try await Installer.text(URL(string: url.absoluteString + ".sha256sum")!)
        guard let expected = Installer.checksum(for: name, in: sum) else { throw InstallError.checksumMissing(name) }
        let zip = staging.appending(path: name)
        try await Installer.download(url, to: zip) { progress($0 * 0.9) }
        try await Installer.verify(zip, expected: expected, name: "Deno")
        let unpacked = staging.appending(path: "deno-unpacked", directoryHint: .isDirectory)
        try await Installer.unzip(zip, into: unpacked)
        guard let exe = Installer.findFile(named: "deno", in: unpacked) else { throw InstallError.missingFile("deno") }
        try await Installer.prepareExecutable(exe)
        try Installer.replace(binDirectory.appending(path: "deno"), with: exe)
        progress(1)
    }

    private func installFFmpeg(staging: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        for (i, name) in ["ffmpeg", "ffprobe"].enumerated() {
            let part = { @Sendable (f: Double) in progress((Double(i) + f) / 2) }
            let zip = staging.appending(path: "\(name).zip")
            if CPUArch.isAppleSilicon {
                // Martin Riedl's static arm64 builds; checksum sits next to the resolved file.
                let url = URL(string: "https://ffmpeg.martin-riedl.de/redirect/latest/macos/arm64/release/\(name).zip")!
                let finalURL = try await Installer.download(url, to: zip) { part($0 * 0.9) }
                let (sum, _) = try await Installer.text(URL(string: finalURL.absoluteString + ".sha256")!)
                guard let expected = Installer.checksum(for: "\(name).zip", in: sum) else {
                    throw InstallError.checksumMissing("\(name).zip")
                }
                try await Installer.verify(zip, expected: expected, name: name)
            } else {
                // evermeet.cx static x86_64 builds; verify the advertised size.
                let info = try await Self.evermeetInfo(name)
                try await Installer.download(info.url, to: zip) { part($0 * 0.9) }
                let size = (try? FileManager.default.attributesOfItem(atPath: zip.path)[.size] as? Int64) ?? nil
                if let expected = info.size, let size, size != expected {
                    throw InstallError.checksumMismatch(name)
                }
            }
            let unpacked = staging.appending(path: "\(name)-unpacked", directoryHint: .isDirectory)
            try await Installer.unzip(zip, into: unpacked)
            guard let exe = Installer.findFile(named: name, in: unpacked) else { throw InstallError.missingFile(name) }
            try await Installer.prepareExecutable(exe)
            try Installer.replace(binDirectory.appending(path: name), with: exe)
            part(1)
        }
    }

    private struct EvermeetInfo: Sendable { var url: URL; var size: Int64?; var version: String }

    private static func evermeetInfo(_ name: String) async throws -> EvermeetInfo {
        struct Payload: Decodable {
            struct Download: Decodable { struct File: Decodable { var url: URL; var size: Int64? }; var zip: File }
            var version: String
            var download: Download
        }
        let (text, _) = try await Installer.text(URL(string: "https://evermeet.cx/ffmpeg/info/\(name)/release")!)
        let p = try JSONDecoder().decode(Payload.self, from: Data(text.utf8))
        return EvermeetInfo(url: p.download.zip.url, size: p.download.zip.size, version: p.version)
    }

    // MARK: Versions

    func refreshVersions() async {
        for tool in Tool.allCases where isInstalled(tool) { await refreshVersion(tool) }
    }

    private func refreshVersion(_ tool: Tool) async {
        let exe = path(for: tool)
        let arg = tool == .ffmpeg ? "-version" : "--version"
        guard let r = try? await ProcessRunner.run(exe, [arg]), r.succeeded else { return }
        let first = r.stdout.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let words = first.split(separator: " ").map(String.init)
        let version: String? = switch tool {
        case .ytdlp: words.first
        case .deno: words.count > 1 ? words[1] : nil
        // Builds append a suffix such as "9.1-https://…"; keep the version number.
        case .ffmpeg: words.count > 2 ? words[2].split(separator: "-").first.map(String.init) : nil
        }
        guard let version else { return }
        versions[tool] = version
        UserDefaults.standard.set(
            Dictionary(uniqueKeysWithValues: versions.map { ($0.key.rawValue, $0.value) }),
            forKey: Prefs.toolVersions
        )
    }

    // MARK: Updates

    /// Looks up the newest published version of each tool.
    func checkForUpdates(_ tools: [Tool] = Tool.allCases) async {
        guard !busy else { return }
        busy = true
        statusText = "Checking for updates…"
        lastError = nil
        defer { busy = false; statusText = ""; onIdle?() }
        for tool in tools where isInstalled(tool) && path(for: tool).path.hasPrefix(binDirectory.path) {
            guard let latest = try? await latestVersion(of: tool),
                  latest.first?.isNumber == true
            else { continue }
            let installed = versions[tool] ?? ""
            let isCurrent = tool == .ffmpeg ? installed.hasPrefix(latest) : installed == latest
            if isCurrent { availableUpdates[tool] = nil } else { availableUpdates[tool] = latest }
        }
        lastChecked = .now
        UserDefaults.standard.set(lastChecked, forKey: Prefs.lastUpdateCheck)
    }

    private func latestVersion(of tool: Tool) async throws -> String {
        switch tool {
        case .ytdlp:
            return try await Installer.resolveRedirect(URL(string: "https://github.com/\(ytdlpRepo)/releases/latest")!).lastPathComponent
        case .deno:
            let tag = try await Installer.resolveRedirect(URL(string: "https://github.com/denoland/deno/releases/latest")!).lastPathComponent
            return tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        case .ffmpeg:
            if CPUArch.isAppleSilicon {
                // The redirect resolves to …/<timestamp>_<version>/ffmpeg.zip.
                let url = URL(string: "https://ffmpeg.martin-riedl.de/redirect/latest/macos/arm64/release/ffmpeg.zip")!
                let final = try await Installer.resolveRedirect(url, rangedGet: true)
                let folder = final.deletingLastPathComponent().lastPathComponent
                return folder.split(separator: "_", maxSplits: 1).last.map(String.init) ?? folder
            }
            return try await Self.evermeetInfo("ffmpeg").version
        }
    }

    // MARK: Skipped versions

    /// Versions the user chose to skip from the launch prompt (tool → version).
    private var skippedVersions: [String: String] {
        UserDefaults.standard.dictionary(forKey: Prefs.skippedToolVersions) as? [String: String] ?? [:]
    }

    func isSkipped(_ tool: Tool, version: String) -> Bool {
        skippedVersions[tool.rawValue] == version
    }

    func skip(_ updates: [Tool: String]) {
        var skipped = skippedVersions
        for (tool, version) in updates { skipped[tool.rawValue] = version }
        UserDefaults.standard.set(skipped, forKey: Prefs.skippedToolVersions)
    }
}
