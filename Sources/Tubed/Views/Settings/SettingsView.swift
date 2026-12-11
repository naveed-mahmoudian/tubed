import SwiftUI
import TubedCore

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("General", systemImage: "gearshape") }
            ExtrasSettingsView()
                .tabItem { Label("Extras", systemImage: "text.below.photo") }
            CookiesSettingsView()
                .tabItem { Label("Cookies", systemImage: "person.badge.key") }
            ComponentsSettingsView()
                .tabItem { Label("Components", systemImage: "shippingbox") }
            UpdatesSettingsView()
                .tabItem { Label("Updates", systemImage: "arrow.triangle.2.circlepath") }
        }
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct GeneralSettingsView: View {
    @AppStorage(Prefs.destinationPath) private var destinationPath = Prefs.defaultDownloads.path
    @AppStorage(Prefs.filenameTemplate) private var template = ExtraOptions.defaultTemplate
    @AppStorage(Prefs.maxConcurrent) private var maxConcurrent = 2
    @AppStorage(Prefs.appleCompatible) private var appleCompatible = true
    @AppStorage(Prefs.notifyWhenDone) private var notify = true
    @AppStorage(Prefs.revealWhenDone) private var reveal = false
    @AppStorage(Prefs.keepUploadDate) private var keepUploadDate = false

    var body: some View {
        Form {
            Section("Default location") {
                DestinationRow(path: $destinationPath, carded: false)
            }
            FileNamingSection(template: $template)
            Section("Downloads") {
                Stepper("Simultaneous downloads: \(maxConcurrent)", value: $maxConcurrent, in: 1...4)
                Toggle(isOn: $appleCompatible) {
                    Text("Prefer Apple-compatible video (H.264/AAC)")
                    Text("MP4 files play in QuickTime, Photos and on iPhone. Up to 1080p.")
                }
                Toggle("Keep YouTube's upload date as file date", isOn: $keepUploadDate)
            }
            Section("When a download finishes") {
                Toggle("Show a notification (when Tubed is in the background)", isOn: $notify)
                Toggle("Reveal the file in Finder", isOn: $reveal)
            }
        }
        .formStyle(.grouped)
    }
}

/// Settings → General → File names: pick a recommended pattern, or write a
/// custom yt-dlp output template.
struct FileNamingSection: View {
    @Binding var template: String
    @State private var isCustom = false

    private static let customTag = "__custom__"

    var body: some View {
        Section {
            Picker("Name files as", selection: selection) {
                ForEach(FileNaming.presets) { preset in
                    Text(preset.label).tag(preset.template)
                }
                Divider()
                Text("Custom…").tag(Self.customTag)
            }

            if isCustom {
                VStack(alignment: .leading, spacing: 6) {
                    TextField("Template", text: $template, prompt: Text(ExtraOptions.defaultTemplate))
                        .labelsHidden()
                        .font(.system(.body, design: .monospaced))
                        .autocorrectionDisabled()
                    ForEach(FileNaming.problems(in: template), id: \.self) { problem in
                        Label(problem, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    HStack(spacing: 4) {
                        Text("Use yt-dlp fields like %(title)s, %(channel)s or %(id)s.")
                        Link("All fields", destination: URL(string: "https://github.com/yt-dlp/yt-dlp#output-template")!)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            LabeledContent("Example") {
                Text(example)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.trailing)
                    .textSelection(.enabled)
            }
        } header: {
            Text("File names")
        } footer: {
            Text("You can also type a name for any single download in the main window.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .onAppear { isCustom = FileNaming.preset(for: template) == nil }
    }

    private var selection: Binding<String> {
        Binding {
            isCustom ? Self.customTag : template
        } set: { newValue in
            if newValue == Self.customTag {
                isCustom = true   // keep the current template as a starting point
            } else {
                isCustom = false
                template = newValue
            }
        }
    }

    private var example: String {
        let t = template.trimmingCharacters(in: .whitespaces)
        return FileNaming.render(t.isEmpty ? ExtraOptions.defaultTemplate : t)
    }
}

struct ExtrasSettingsView: View {
    @AppStorage(Prefs.embedThumbnail) private var embedThumbnail = true
    @AppStorage(Prefs.embedMetadata) private var embedMetadata = true
    @AppStorage(Prefs.embedChapters) private var embedChapters = true
    @AppStorage(Prefs.subtitles) private var subtitles = false
    @AppStorage(Prefs.subtitleLanguages) private var languages = "en"
    @AppStorage(Prefs.autoSubtitles) private var autoSubtitles = false
    @AppStorage(Prefs.embedSubtitles) private var embedSubtitles = true

    var body: some View {
        Form {
            Section("Metadata") {
                Toggle(isOn: $embedThumbnail) {
                    Text("Embed thumbnail as cover art")
                    Text("Not supported for WebM video or WAV audio.")
                }
                Toggle(isOn: $embedMetadata) {
                    Text("Embed title, channel and date")
                    Text("Shows up in Music, Finder and media players.")
                }
                Toggle("Embed chapters", isOn: $embedChapters)
            }
            Section("Subtitles (video only)") {
                Toggle("Download subtitles", isOn: $subtitles)
                Group {
                    LabeledContent("Languages") {
                        TextField("en, es, fr", text: $languages)
                            .labelsHidden()
                            .frame(width: 160)
                    }
                    Toggle(isOn: $autoSubtitles) {
                        Text("Include auto-generated captions")
                        Text("Used when no human-made subtitles exist.")
                    }
                    Picker("Save as", selection: $embedSubtitles) {
                        Text("Embedded in the video").tag(true)
                        Text("Separate .srt file").tag(false)
                    }
                }
                .disabled(!subtitles)
            }
        }
        .formStyle(.grouped)
    }
}

struct CookiesSettingsView: View {
    @AppStorage(Prefs.cookieBrowser) private var browser: CookieBrowser = .none

    var body: some View {
        Form {
            Section {
                Picker("Use cookies from", selection: $browser) {
                    ForEach(CookieBrowser.allCases) { b in
                        Text(b.label).tag(b)
                    }
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Only needed for age-restricted or members-only videos, or when YouTube asks to confirm you're not a bot. Tubed reads the cookies locally and passes them to yt-dlp; they never leave your Mac except in requests to YouTube.")
                    switch browser {
                    case .safari:
                        Text("Safari: give Tubed Full Disk Access in System Settings → Privacy & Security.")
                            .foregroundStyle(.orange)
                        Button("Open Privacy Settings") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
                        }
                    case .chrome, .brave, .edge, .vivaldi, .opera, .chromium:
                        Text("macOS will ask to let Tubed use the browser's Keychain item. Choose Always Allow.")
                            .foregroundStyle(.orange)
                    default:
                        EmptyView()
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
