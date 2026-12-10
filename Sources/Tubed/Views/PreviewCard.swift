import SwiftUI
import TubedCore

struct PreviewCard: View {
    let phase: Composer.Phase

    var body: some View {
        HStack(spacing: 12) {
            thumbnail
                .frame(width: 128, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                switch phase {
                case .empty:
                    Text("No video yet")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    Text("Paste or drop a link above to see its details.")
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                case .invalid:
                    Text("That doesn't look like a link")
                        .font(.headline)
                    Text("Links look like youtube.com/watch?v=… or youtu.be/…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                case .loading:
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Getting video info…")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }
                    RoundedRectangle(cornerRadius: 3).fill(.quaternary).frame(width: 180, height: 10)
                case .loaded(let f):
                    Text(f.info.title)
                        .font(.headline)
                        .lineLimit(2)
                        .help(f.info.title)
                    HStack(spacing: 6) {
                        if let author = f.info.author { Text(author).lineLimit(1) }
                        if let d = f.info.formattedDuration { Text("·"); Text(d).monospacedDigit() }
                        if let h = f.info.maxHeight { Text("·"); Text("up to \(String(h))p") }
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                case .failed(let error):
                    Label("Couldn't load this video", systemImage: "exclamationmark.triangle.fill")
                        .font(.headline)
                        .foregroundStyle(.orange)
                    Text(error.message)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if error.suggestion == .useCookies {
                        SettingsLink { Text("Open Settings…") }
                            .controlSize(.small)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 72)
        .card()
        .animation(.easeOut(duration: 0.2), value: phase)
    }

    @ViewBuilder
    private var thumbnail: some View {
        if case .loaded(let f) = phase, let url = f.info.thumbnail {
            AsyncImage(url: url) { image in
                image.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                placeholder
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            Image(systemName: phase == .loading ? "hourglass" : "play.rectangle")
                .font(.title2)
                .foregroundStyle(.tertiary)
        }
    }
}
