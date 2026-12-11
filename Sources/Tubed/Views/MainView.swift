import SwiftUI
import TubedCore

struct MainView: View {
    @Environment(ToolManager.self) private var tools
    @Environment(DownloadQueue.self) private var queue
    @Environment(Composer.self) private var composer
    @Environment(UpdateCenter.self) private var updates

    @AppStorage(Prefs.mediaKind) private var kind: MediaKind = .video
    @AppStorage(Prefs.videoContainer) private var container: VideoContainer = .mp4
    @AppStorage(Prefs.videoQuality) private var videoQuality: VideoQuality = .p1080
    @AppStorage(Prefs.audioFormat) private var audioFormat: AudioFormat = .mp3
    @AppStorage(Prefs.audioQuality) private var audioQuality: AudioQuality = .k320
    @AppStorage(Prefs.destinationPath) private var destinationPath = Prefs.defaultDownloads.path

    var body: some View {
        @Bindable var updates = updates
        Group {
            if tools.isReady {
                content
            } else {
                SetupView()
            }
        }
        .overlay(alignment: .bottom) {
            UpdateBanner()
        }
        .animation(.default, value: updates.app.phase)
        .frame(minWidth: 500, minHeight: 600)
        .sheet(item: $updates.prompt, onDismiss: { updates.promptDismissed() }) { prompt in
            UpdatePromptView(prompt: prompt)
                .interactiveDismissDisabled()
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                SettingsLink {
                    Label("Settings", systemImage: "gearshape")
                }
                .help("Settings")
            }
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                URLBar()
                PreviewCard(phase: composer.phase)
                FormatPicker(
                    kind: $kind,
                    container: $container,
                    videoQuality: $videoQuality,
                    audioFormat: $audioFormat,
                    audioQuality: $audioQuality,
                    info: composer.fetched?.info
                )
                VStack(spacing: 10) {
                    DestinationRow(path: $destinationPath, carded: false)
                    Divider()
                    FileNameRow(extension: FileNaming.finalExtension(for: currentOptions))
                }
                .card()
                downloadButton
            }
            .padding(20)

            Divider()

            QueueList()
        }
        .dropDestination(for: String.self) { strings, _ in
            guard let s = strings.first(where: { Composer.normalize($0) != nil }) else { return false }
            composer.urlText = s
            return true
        }
    }

    private var downloadButton: some View {
        Button(action: startDownload) {
            Label(kind == .video ? "Download Video" : "Download Audio", systemImage: "arrow.down.circle.fill")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 2)
        }
        .prominentStyle()
        .controlSize(.large)
        .keyboardShortcut(.return, modifiers: .command)
        .disabled(!composer.canDownload)
    }

    private func startDownload() {
        guard let (url, fetched, fileName) = composer.takeForDownload() else { return }
        let options = DownloadOptions(
            kind: kind,
            container: container,
            videoQuality: effectiveQuality(fetched?.info),
            audioFormat: audioFormat,
            audioQuality: audioQuality
        )
        queue.add(url: url, fetched: fetched, options: options, destination: destinationURL, fileName: fileName)
    }

    private var currentOptions: DownloadOptions {
        DownloadOptions(kind: kind, container: container, videoQuality: videoQuality, audioFormat: audioFormat, audioQuality: audioQuality)
    }

    private func effectiveQuality(_ info: VideoInfo?) -> VideoQuality {
        guard let info, !info.supportedQualities.contains(videoQuality) else { return videoQuality }
        return info.supportedQualities.first { ($0.height ?? 0) <= (videoQuality.height ?? .max) && $0 != .best } ?? .best
    }

    private var destinationURL: URL {
        let path = (destinationPath as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return Prefs.defaultDownloads
    }
}

extension View {
    /// Liquid Glass prominent button on macOS 26+, classic prominent button on macOS 15.
    @ViewBuilder
    func prominentStyle() -> some View {
        if #available(macOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
    }

    /// Rounded card background used throughout the main window.
    func card(fill: Bool = true) -> some View {
        self
            .frame(maxWidth: fill ? .infinity : nil, alignment: .leading)
            .padding(12)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.separator.opacity(0.5)))
    }
}
