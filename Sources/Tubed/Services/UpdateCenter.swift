import Foundation
import Observation
import TubedCore

/// What the update sheet in the main window is asking about.
enum UpdatePrompt: Identifiable, Equatable {
    case app(AppRelease)
    case tools([Tool: String])

    var id: String {
        switch self {
        case .app(let r): "app-\(r.tag)"
        case .tools(let t): "tools-" + t.keys.map(\.rawValue).sorted().joined(separator: ",")
        }
    }
}

/// Runs the update checks when Tubed opens and decides whether to install
/// automatically or ask, following the Settings → Updates choices.
@Observable @MainActor
final class UpdateCenter {
    let app: AppUpdater
    let tools: ToolManager
    var prompt: UpdatePrompt?

    private var queuedPrompt: UpdatePrompt?
    private var didLaunchCheck = false

    init(app: AppUpdater, tools: ToolManager) {
        self.app = app
        self.tools = tools
    }

    func launchCheck() async {
        guard !didLaunchCheck else { return }
        didLaunchCheck = true
        let d = UserDefaults.standard

        // 1. Tubed itself. Installing relaunches the app, so nothing else is needed.
        if let release = await app.check() {
            if d.bool(forKey: Prefs.autoUpdateApp) {
                await app.install(release)
                if app.phase == .relaunching { return }
            } else if !app.isSkipped(release) {
                show(.app(release))
            }
        }

        // 2. Components (yt-dlp, Deno, FFmpeg).
        guard tools.isReady else { return }
        await tools.checkForUpdates()
        let found = tools.availableUpdates
        guard !found.isEmpty else { return }
        if d.bool(forKey: Prefs.autoUpdateComponents) {
            await tools.update(Array(found.keys))
        } else {
            let unskipped = found.filter { !tools.isSkipped($0.key, version: $0.value) }
            if !unskipped.isEmpty { show(.tools(unskipped)) }
        }
    }

    private func show(_ p: UpdatePrompt) {
        if prompt == nil { prompt = p } else { queuedPrompt = p }
    }

    // MARK: Prompt answers

    func updateNow(_ p: UpdatePrompt) {
        prompt = nil
        switch p {
        case .app(let release):
            // The tools prompt would only be interrupted by the relaunch.
            queuedPrompt = nil
            Task { await app.install(release) }
        case .tools(let updates):
            Task { await tools.update(Array(updates.keys)) }
        }
    }

    func remindLater(_ p: UpdatePrompt) {
        prompt = nil
    }

    func skip(_ p: UpdatePrompt) {
        prompt = nil
        switch p {
        case .app(let release): app.skip(release)
        case .tools(let updates): tools.skip(updates)
        }
    }

    /// Called when the sheet has gone away, to show the next one (if any).
    func promptDismissed() {
        guard prompt == nil, let next = queuedPrompt else { return }
        queuedPrompt = nil
        Task {
            // Let the previous sheet finish animating out.
            try? await Task.sleep(for: .milliseconds(350))
            prompt = next
        }
    }
}
