import SwiftUI
import TubedCore

struct UpdatesSettingsView: View {
    @Environment(AppUpdater.self) private var app
    @Environment(ToolManager.self) private var tools
    @Environment(DownloadQueue.self) private var queue
    @AppStorage(Prefs.autoUpdateApp) private var autoUpdateApp = true
    @AppStorage(Prefs.autoUpdateComponents) private var autoUpdateComponents = true
    @AppStorage(Prefs.ytdlpChannel) private var channel = "stable"

    var body: some View {
        Form {
            Section {
                LabeledContent("Installed version") {
                    Text(app.currentVersionText).monospacedDigit()
                }
                appStatus
                Toggle(isOn: $autoUpdateApp) {
                    Text("Update Tubed automatically")
                    Text("When Tubed opens and a new version is out, it installs the update and relaunches. When this is off, Tubed asks first.")
                }
            } header: {
                Text("Tubed")
            }

            Section {
                componentsStatus
                Toggle(isOn: $autoUpdateComponents) {
                    Text("Update components automatically")
                    Text("yt-dlp, Deno and FFmpeg are checked each time Tubed opens. YouTube changes often, so this keeps downloads working. When this is off, Tubed asks first.")
                }
                Picker("yt-dlp release channel", selection: $channel) {
                    Text("Stable").tag("stable")
                    Text("Nightly (fixes arrive sooner)").tag("nightly")
                }
            } header: {
                Text("Components")
            }
        }
        .formStyle(.grouped)
    }

    /// "Checked …" row with the Check button, plus an "available" row when there is one.
    @ViewBuilder
    private var appStatus: some View {
        LabeledContent {
            Button("Check for Updates") {
                app.dismissError()
                Task { await app.check() }
            }
            .disabled(app.phase.isWorking)
        } label: {
            switch app.phase {
            case .checking:
                Text("Checking…")
            case .downloading, .installing, .relaunching:
                Text("Installing update…")
            case .failed(let message):
                Text(message).foregroundStyle(.red)
            case .idle:
                if let error = app.checkError {
                    Text(error).foregroundStyle(.red)
                } else if app.available == nil, let checked = app.lastChecked {
                    Text("Up to date")
                    Text("Checked \(checked.formatted(.relative(presentation: .named)))")
                } else if let checked = app.lastChecked {
                    Text("Last checked \(checked.formatted(.relative(presentation: .named)))")
                } else {
                    Text("Not checked yet")
                }
            }
        }
        if let release = app.available {
            LabeledContent {
                if case .downloading(let f) = app.phase {
                    ProgressView(value: f).frame(width: 120)
                } else if app.phase.isWorking {
                    ProgressView().controlSize(.small)
                } else {
                    Button("Update Now") { Task { await app.install(release) } }
                        .disabled(queue.hasActive)
                        .help(queue.hasActive ? "Finish or cancel your downloads first." : "Download, install and relaunch")
                }
            } label: {
                Text("Tubed \(app.versionText(release)) is available").foregroundStyle(.blue)
                Link("What's new", destination: release.pageURL)
            }
        }
    }

    @ViewBuilder
    private var componentsStatus: some View {
        LabeledContent {
            Button("Check for Updates") { Task { await tools.checkForUpdates() } }
                .disabled(tools.busy || !tools.isReady)
        } label: {
            if tools.busy {
                Text(tools.statusText)
            } else if let error = tools.lastError {
                Text(error).foregroundStyle(.red)
            } else if tools.availableUpdates.isEmpty, let checked = tools.lastChecked {
                Text("Up to date")
                Text("Checked \(checked.formatted(.relative(presentation: .named)))")
            } else if let checked = tools.lastChecked {
                Text("Last checked \(checked.formatted(.relative(presentation: .named)))")
            } else {
                Text("Not checked yet")
            }
        }
        if !tools.availableUpdates.isEmpty {
            LabeledContent {
                if tools.busy {
                    ProgressView(value: tools.progress).frame(width: 120)
                } else {
                    Button("Update Now") { Task { await tools.update(Array(tools.availableUpdates.keys)) } }
                        .disabled(queue.hasActive || !tools.isReady)
                }
            } label: {
                Text(Tool.allCases.compactMap { t in tools.availableUpdates[t].map { "\(t.name) \($0)" } }
                    .joined(separator: ", ") + " available")
                    .foregroundStyle(.blue)
            }
        }
    }
}
