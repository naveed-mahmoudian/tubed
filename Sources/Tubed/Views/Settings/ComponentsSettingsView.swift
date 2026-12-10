import SwiftUI

struct ComponentsSettingsView: View {
    @Environment(ToolManager.self) private var tools
    @Environment(DownloadQueue.self) private var queue
    @AppStorage(Prefs.autoUpdateYtdlp) private var autoUpdate = true
    @AppStorage(Prefs.ytdlpChannel) private var channel = "stable"
    @AppStorage(Prefs.customYtdlpPath) private var customYtdlp = ""
    @AppStorage(Prefs.customFfmpegPath) private var customFfmpeg = ""
    @AppStorage(Prefs.customDenoPath) private var customDeno = ""
    @State private var showAdvanced = false

    var body: some View {
        Form {
            Section {
                ForEach(Tool.allCases) { tool in
                    LabeledContent {
                        HStack(spacing: 8) {
                            if let latest = tools.availableUpdates[tool] {
                                Text("\(latest) available")
                                    .font(.caption)
                                    .foregroundStyle(.blue)
                            }
                            Text(tools.isInstalled(tool) ? (tools.versions[tool] ?? "Installed") : "Not installed")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    } label: {
                        Text(tool.name)
                        Text(tool.role)
                    }
                }
            } header: {
                Text("Installed")
            } footer: {
                HStack {
                    if tools.busy {
                        ProgressView().controlSize(.small)
                        Text(tools.statusText).foregroundStyle(.secondary)
                    } else if let error = tools.lastError {
                        Text(error).foregroundStyle(.red)
                    } else if let checked = tools.lastChecked {
                        Text("Last checked \(checked.formatted(.relative(presentation: .named)))")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !tools.availableUpdates.isEmpty {
                        Button("Update") { Task { await tools.update(Array(tools.availableUpdates.keys)) } }
                            .disabled(tools.busy || queue.hasActive)
                    }
                    Button("Check for Updates") { Task { await tools.checkForUpdates() } }
                        .disabled(tools.busy)
                }
                .font(.callout)
            }

            Section("yt-dlp updates") {
                Toggle(isOn: $autoUpdate) {
                    Text("Update yt-dlp automatically")
                    Text("Checks once a day at launch. YouTube changes often, so this keeps downloads working.")
                }
                Picker("Release channel", selection: $channel) {
                    Text("Stable").tag("stable")
                    Text("Nightly (fixes arrive sooner)").tag("nightly")
                }
            }

            Section {
                HStack {
                    Button("Show in Finder") { NSWorkspace.shared.open(tools.binDirectory) }
                    Spacer()
                    Button("Reinstall All…") { Task { await tools.reinstallAll() } }
                        .disabled(tools.busy || queue.hasActive)
                }
                DisclosureGroup("Custom tool locations", isExpanded: $showAdvanced) {
                    pathField("yt-dlp", text: $customYtdlp, placeholder: "/opt/homebrew/bin/yt-dlp")
                    pathField("ffmpeg", text: $customFfmpeg, placeholder: "/opt/homebrew/bin/ffmpeg")
                    pathField("deno", text: $customDeno, placeholder: "/opt/homebrew/bin/deno")
                    Text("Leave empty to use the copies Tubed manages. ffprobe must sit next to ffmpeg.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .task { await tools.refreshVersions() }
        .onChange(of: [customYtdlp, customFfmpeg, customDeno]) {
            tools.recheck()
            Task { await tools.refreshVersions() }
        }
    }

    private func pathField(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        LabeledContent(label) {
            TextField(placeholder, text: text)
                .labelsHidden()
                .font(.system(.callout, design: .monospaced))
        }
    }
}
