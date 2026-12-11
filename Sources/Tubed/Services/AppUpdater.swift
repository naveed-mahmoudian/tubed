import AppKit
import Foundation
import Observation
import TubedCore

/// Keeps Tubed itself up to date from the project's GitHub releases.
///
/// An update is only installed when the downloaded zip matches the SHA-256 digest
/// GitHub publishes for it, and the app inside has Tubed's bundle identifier, the
/// expected version, a valid code signature and code for this Mac's processor.
@Observable @MainActor
final class AppUpdater {
    static let repository = "naveed-mahmoudian/tubed"
    static var releasesPage: URL { URL(string: "https://github.com/\(repository)/releases/latest")! }

    enum Phase: Equatable {
        case idle
        case checking
        case downloading(Double)
        case installing
        case relaunching
        case failed(String)

        var isWorking: Bool {
            switch self {
            case .checking, .downloading, .installing, .relaunching: true
            default: false
            }
        }
    }

    let currentVersion: AppVersion
    /// The version exactly as written in Info.plist, for display.
    let currentVersionText: String
    private(set) var phase: Phase = .idle
    /// The newest release, when it is newer than this copy of Tubed.
    private(set) var available: AppRelease?
    private(set) var lastChecked: Date?
    private(set) var checkError: String?

    /// Asked before replacing the app; true while downloads are running.
    var downloadsActive: () -> Bool = { false }
    /// True while component updates are being installed.
    var toolsBusy: () -> Bool = { false }

    private let tempDirectory: URL

    init(tempDirectory: URL) {
        self.tempDirectory = tempDirectory
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        currentVersion = short.flatMap(AppVersion.init) ?? AppVersion("0")!
        currentVersionText = short ?? "?"
        lastChecked = UserDefaults.standard.object(forKey: Prefs.lastAppUpdateCheck) as? Date
    }

    func versionText(_ release: AppRelease) -> String {
        release.version?.description ?? release.tag
    }

    // MARK: Checking

    /// Looks for a newer release. Returns it (and remembers it in `available`) if there is one.
    @discardableResult
    func check() async -> AppRelease? {
        guard !phase.isWorking else { return available }
        phase = .checking
        checkError = nil
        defer { if phase == .checking { phase = .idle } }
        do {
            // Reading the tag from the /releases/latest redirect avoids the API's rate
            // limit; the API is only asked for details when there is something new.
            let page = try await Installer.resolveRedirect(Self.releasesPage)
            let tag = page.lastPathComponent
            lastChecked = .now
            UserDefaults.standard.set(lastChecked, forKey: Prefs.lastAppUpdateCheck)
            guard let latest = AppVersion(tag), currentVersion < latest else {
                available = nil
                return nil
            }
            let api = URL(string: "https://api.github.com/repos/\(Self.repository)/releases/latest")!
            let (json, _) = try await Installer.text(api)
            let release = try JSONDecoder().decode(AppRelease.self, from: Data(json.utf8))
            guard !release.isDraft, !release.isPrerelease,
                  let version = release.version, currentVersion < version
            else {
                available = nil
                return nil
            }
            available = release
            return release
        } catch {
            checkError = "Couldn't check for updates: \(error.localizedDescription)"
            return nil
        }
    }

    // MARK: Skipping

    func skip(_ release: AppRelease) {
        UserDefaults.standard.set(release.tag, forKey: Prefs.skippedAppVersion)
    }

    func isSkipped(_ release: AppRelease) -> Bool {
        guard let skipped = UserDefaults.standard.string(forKey: Prefs.skippedAppVersion) else { return false }
        return AppVersion(skipped) == release.version
    }

    // MARK: Installing

    func dismissError() {
        if case .failed = phase { phase = .idle }
    }

    /// Downloads, verifies and installs `release`, then relaunches Tubed.
    func install(_ release: AppRelease) async {
        guard !phase.isWorking else { return }
        if downloadsActive() {
            phase = .failed("Finish or cancel your downloads, then update Tubed.")
            return
        }
        // Don't swap the app out from under a component update.
        while toolsBusy() { try? await Task.sleep(for: .milliseconds(300)) }

        let staging = tempDirectory.appending(path: "app-update-\(UUID().uuidString)", directoryHint: .isDirectory)
        do {
            let appURL = try installLocation()
            guard let asset = release.asset(appleSilicon: CPUArch.isAppleSilicon) else {
                throw UpdateError.message("This release has no download for \(CPUArch.isAppleSilicon ? "Apple Silicon" : "Intel") Macs.")
            }
            // Only ever download from this repository's own release files, over HTTPS.
            let url = asset.downloadURL
            guard url.scheme == "https", url.host() == "github.com",
                  url.path.hasPrefix("/\(Self.repository)/releases/download/")
            else {
                throw UpdateError.message("The update's download link doesn't point to Tubed's GitHub releases, so it wasn't installed.")
            }
            guard let expected = asset.sha256 else {
                throw UpdateError.message("GitHub didn't publish a checksum for \(asset.name), so Tubed won't install it.")
            }

            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
            phase = .downloading(0)
            let zip = staging.appending(path: "update.zip")
            try await Installer.download(asset.downloadURL, to: zip) { [weak self] f in
                Task { @MainActor in
                    if case .downloading = self?.phase { self?.phase = .downloading(f) }
                }
            }

            phase = .installing
            try await Installer.verify(zip, expected: expected, name: asset.name)
            let unpacked = staging.appending(path: "unpacked", directoryHint: .isDirectory)
            try await Installer.unzip(zip, into: unpacked)
            let newApp = try findApp(in: unpacked)
            try await validate(newApp, expecting: release)

            let old = try await swap(appURL, with: newApp)
            try? FileManager.default.removeItem(at: staging)
            phase = .relaunching
            relaunch(appURL, removing: old)
        } catch {
            try? FileManager.default.removeItem(at: staging)
            phase = .failed((error as? UpdateError)?.message ?? "Update failed: \(error.localizedDescription)")
        }
    }

    /// The running app bundle, if Tubed is able to replace it.
    private func installLocation() throws -> URL {
        let app = Bundle.main.bundleURL.standardizedFileURL
        guard app.pathExtension == "app" else {
            throw UpdateError.message("Tubed isn't running from an app bundle, so it can't update itself.")
        }
        if app.path.contains("/AppTranslocation/") {
            throw UpdateError.message("Move Tubed to your Applications folder, open it from there, then update.")
        }
        let parent = app.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: parent.path) else {
            throw UpdateError.message("Tubed doesn't have permission to replace itself in \(parent.path). Download the update from GitHub instead.")
        }
        return app
    }

    private func findApp(in folder: URL) throws -> URL {
        let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        guard let app = items.first(where: { $0.pathExtension == "app" }) else {
            throw UpdateError.message("The update didn't contain Tubed.app.")
        }
        return app
    }

    /// Refuses anything that isn't a valid, signed build of this app at the expected version.
    private func validate(_ app: URL, expecting release: AppRelease) async throws {
        guard let info = NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist")) as? [String: Any],
              let identifier = info["CFBundleIdentifier"] as? String,
              let short = info["CFBundleShortVersionString"] as? String,
              let executable = info["CFBundleExecutable"] as? String
        else { throw UpdateError.message("The downloaded update is damaged (no Info.plist).") }

        guard identifier == Bundle.main.bundleIdentifier else {
            throw UpdateError.message("The downloaded app isn't Tubed (\(identifier)), so it wasn't installed.")
        }
        guard let version = AppVersion(short), version == release.version, currentVersion < version else {
            throw UpdateError.message("The downloaded app's version (\(short)) doesn't match release \(release.tag).")
        }
        let binary = app.appending(path: "Contents/MacOS/\(executable)")
        let lipo = try await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/lipo"), ["-archs", binary.path])
        guard lipo.succeeded, lipo.stdout.split(separator: " ").map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }).contains(CPUArch.current) else {
            throw UpdateError.message("The downloaded update doesn't run on this Mac's processor.")
        }
        let sig = try await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/codesign"), ["--verify", "--deep", "--strict", app.path])
        guard sig.succeeded else {
            throw UpdateError.message("The downloaded update's code signature is invalid, so it wasn't installed.")
        }
        _ = try? await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/xattr"), ["-dr", "com.apple.quarantine", app.path])
    }

    /// Puts `newApp` where `appURL` is, keeping the old copy aside until relaunch.
    /// Returns the old copy's location.
    private func swap(_ appURL: URL, with newApp: URL) async throws -> URL {
        let fm = FileManager.default
        let parent = appURL.deletingLastPathComponent()
        let id = UUID().uuidString.prefix(8)
        let incoming = parent.appending(path: ".Tubed-update-\(id).app", directoryHint: .isDirectory)
        let old = parent.appending(path: ".Tubed-old-\(id).app", directoryHint: .isDirectory)

        // Copy next to the app first (possibly across volumes) so the swap is two renames.
        let copy = try await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/ditto"), [newApp.path, incoming.path])
        guard copy.succeeded else {
            try? fm.removeItem(at: incoming)
            throw UpdateError.message("Couldn't copy the update into place: \(copy.stderr)")
        }
        do {
            try fm.moveItem(at: appURL, to: old)
        } catch {
            try? fm.removeItem(at: incoming)
            throw UpdateError.message("Couldn't replace Tubed: \(error.localizedDescription)")
        }
        do {
            try fm.moveItem(at: incoming, to: appURL)
        } catch {
            try? fm.moveItem(at: old, to: appURL)
            try? fm.removeItem(at: incoming)
            throw UpdateError.message("Couldn't replace Tubed: \(error.localizedDescription)")
        }
        return old
    }

    /// Quits, then (from a small helper shell) waits for this process to exit,
    /// deletes the old copy and opens the new one.
    private func relaunch(_ appURL: URL, removing old: URL) {
        let script = """
        while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 0.2; done
        case "$2" in */.Tubed-old-*.app) /bin/rm -rf "$2" ;; esac
        /usr/bin/open "$3"
        """
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", script, "tubed-relaunch", String(ProcessInfo.processInfo.processIdentifier), old.path, appURL.path]
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
        } catch {
            phase = .failed("Tubed was updated. Quit and open it again to finish.")
            return
        }
        NSApp.terminate(nil)
    }
}

private enum UpdateError: Error {
    case message(String)
    var message: String { switch self { case .message(let m): m } }
}
