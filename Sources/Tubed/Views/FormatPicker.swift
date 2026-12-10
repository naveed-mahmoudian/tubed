import SwiftUI
import TubedCore

struct FormatPicker: View {
    @Binding var kind: MediaKind
    @Binding var container: VideoContainer
    @Binding var videoQuality: VideoQuality
    @Binding var audioFormat: AudioFormat
    @Binding var audioQuality: AudioQuality
    let info: VideoInfo?

    @AppStorage(Prefs.appleCompatible) private var appleCompatible = true
    @AppStorage(Prefs.embedThumbnail) private var embedThumbnail = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Download", selection: $kind) {
                Label("Video", systemImage: "film").tag(MediaKind.video)
                Label("Audio Only", systemImage: "waveform").tag(MediaKind.audio)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                if kind == .video {
                    GridRow {
                        label("Format")
                        Picker("Format", selection: $container) {
                            ForEach(VideoContainer.allCases) { c in
                                Text("\(c.label) — \(c.detail)").tag(c)
                            }
                        }
                        .labelsHidden()
                    }
                    GridRow {
                        label("Quality")
                        Picker("Quality", selection: qualityBinding) {
                            ForEach(qualities) { q in
                                Text(q.label).tag(q)
                            }
                        }
                        .labelsHidden()
                    }
                } else {
                    GridRow {
                        label("Format")
                        Picker("Format", selection: $audioFormat) {
                            ForEach(AudioFormat.allCases) { f in
                                Text("\(f.label) — \(f.detail)").tag(f)
                            }
                        }
                        .labelsHidden()
                    }
                    GridRow {
                        label("Quality")
                        Picker("Quality", selection: $audioQuality) {
                            ForEach(AudioQuality.allCases) { q in
                                Text(q.label).tag(q)
                            }
                        }
                        .labelsHidden()
                        .disabled(!audioFormat.isLossy)
                    }
                }
            }

            if let note {
                Label(note, systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(.secondary)
            .frame(width: 60, alignment: .trailing)
    }

    private var qualities: [VideoQuality] {
        info?.supportedQualities ?? VideoQuality.allCases
    }

    /// Shows the closest available quality when the saved preference is higher
    /// than this video offers, without overwriting the saved preference.
    private var qualityBinding: Binding<VideoQuality> {
        Binding {
            if qualities.contains(videoQuality) { return videoQuality }
            return qualities.first { $0 != .best && ($0.height ?? 0) <= (videoQuality.height ?? .max) } ?? .best
        } set: {
            videoQuality = $0
        }
    }

    private var note: String? {
        switch kind {
        case .video:
            let target = qualityBinding.wrappedValue.height ?? info?.maxHeight ?? 2160
            if container == .mp4 && appleCompatible && target > 1080 {
                return "Above 1080p, YouTube only offers VP9/AV1. QuickTime may not play VP9; choose 1080p for maximum compatibility."
            }
            if container == .webm && embedThumbnail {
                return "WebM can't hold cover art, so the thumbnail won't be embedded."
            }
            return nil
        case .audio:
            if audioFormat == .wav && embedThumbnail { return "WAV can't hold cover art; metadata only." }
            if !audioFormat.isLossy { return audioFormat == .original ? "Keeps YouTube's original audio (usually Opus or AAC) with no quality loss." : "Lossless output from YouTube's best audio stream." }
            return nil
        }
    }
}
