import SwiftUI
import TubedCore

/// Lets the user name the downloaded file in plain words. Pre-filled with the
/// name the Settings template produces; no yt-dlp syntax needed.
struct FileNameRow: View {
    @Environment(Composer.self) private var composer
    /// Extension the finished file will have (".mp4"), when known up front.
    let `extension`: String?

    var body: some View {
        @Bindable var composer = composer
        let hasVideo = composer.defaultFileName != nil

        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "character.cursor.ibeam")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)

            VStack(alignment: .leading, spacing: 3) {
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    TextField(
                        "File name",
                        text: $composer.fileName,
                        prompt: Text(hasVideo ? (composer.defaultFileName ?? "") : "Paste a link to name the file")
                    )
                    .textFieldStyle(.roundedBorder)
                    .disabled(!hasVideo)
                    .accessibilityLabel("File name")

                    if hasVideo, let ext = `extension` {
                        Text(".\(ext)")
                            .foregroundStyle(.secondary)
                            .monospaced()
                            .fixedSize()
                    }
                }
                if let clean = composer.sanitizedFileNameIfChanged {
                    Text("Will be saved as “\(clean)”")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .help("Characters such as / and : aren't allowed in file names.")
                }
            }

            if composer.isFileNameEdited {
                Button {
                    composer.resetFileName()
                } label: {
                    Image(systemName: "arrow.uturn.backward.circle")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help("Use the default name")
                .accessibilityLabel("Use the default name")
            }
        }
        .animation(.easeOut(duration: 0.15), value: composer.isFileNameEdited)
    }

    private var caption: String {
        if let folder = composer.fileFolder, !folder.isEmpty {
            return "File name (in the “\(folder)” folder)"
        }
        return "File name"
    }
}
