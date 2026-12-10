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
            Section {
                TextField("Template", text: $template)
                    .labelsHidden()
                    .font(.system(.body, design: .monospaced))
            } header: {
                Text("File names")
            } footer: {
                HStack(spacing: 8) {
                    Text("Uses yt-dlp's output template fields.")
                    Link("Help", destination: URL(string: "https://github.com/yt-dlp/yt-dlp#output-template")!)
                    Spacer()
                    Button("Reset to Default") { template = ExtraOptions.defaultTemplate }
                        .buttonStyle(.link)
                        .disabled(template == ExtraOptions.defaultTemplate)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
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
