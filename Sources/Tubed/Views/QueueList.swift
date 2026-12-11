import AppKit
import SwiftUI
import TubedCore

struct QueueList: View {
    @Environment(DownloadQueue.self) private var queue

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Downloads")
                    .font(.headline)
                Spacer()
                if queue.hasFinished {
                    Button("Clear Finished") { queue.clearFinished() }
                        .buttonStyle(.borderless)
                        .font(.callout)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)

            if queue.items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "tray")
                        .font(.title)
                        .foregroundStyle(.tertiary)
                    Text("Your downloads will appear here")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, 20)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(queue.items) { item in
                            QueueRow(item: item)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                }
            }
        }
        .frame(minHeight: 160)
    }
}

struct QueueRow: View {
    let item: DownloadItem
    @Environment(DownloadQueue.self) private var queue
    @Environment(ToolManager.self) private var tools
    @State private var showLog = false

    var body: some View {
        HStack(spacing: 12) {
            thumbnail
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(item.outputFile.map { "Saved as \($0.lastPathComponent)" } ?? item.title)
                    Spacer(minLength: 4)
                    Text(item.options.summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(.quaternary, in: Capsule())
                }
                if item.state.isActive {
                    if let f = item.fraction, item.state == .downloading {
                        ProgressView(value: f).controlSize(.small)
                    } else {
                        ProgressView().progressViewStyle(.linear).controlSize(.small)
                    }
                }
                HStack(spacing: 6) {
                    statusIcon
                    Text(statusText)
                        .font(.caption)
                        .foregroundStyle(item.state == .failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                        .lineLimit(2)
                        .monospacedDigit()
                    suggestionButton
                }
            }
            actions
        }
        .padding(10)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contextMenu { contextMenu }
        .popover(isPresented: $showLog, arrowEdge: .leading) { LogView(lines: item.log) }
    }

    private var thumbnail: some View {
        AsyncImage(url: item.thumbnail) { image in
            image.resizable().aspectRatio(contentMode: .fill)
        } placeholder: {
            ZStack {
                Rectangle().fill(.quaternary)
                Image(systemName: item.options.kind == .video ? "film" : "waveform")
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: 64, height: 36)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }

    private var statusText: String {
        switch item.state {
        case .waiting: "Waiting…"
        case .fetching: item.detail.isEmpty ? "Getting video info…" : item.detail
        default: item.detail
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch item.state {
        case .finished: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.caption)
        case .failed: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red).font(.caption)
        case .cancelled: Image(systemName: "minus.circle").foregroundStyle(.secondary).font(.caption)
        default: EmptyView()
        }
    }

    @ViewBuilder
    private var suggestionButton: some View {
        if item.state == .failed, let suggestion = item.error?.suggestion {
            switch suggestion {
            case .useCookies:
                SettingsLink { Text("Settings…") }
                    .controlSize(.mini)
            case .updateYTDLP, .reinstallComponents:
                Button(suggestion == .updateYTDLP ? "Update yt-dlp" : "Update & Retry") {
                    Task {
                        await tools.update([.ytdlp])
                        if tools.lastError == nil { queue.retry(item) }
                    }
                }
                .controlSize(.mini)
                .disabled(tools.busy || queue.hasActive)
            case .none:
                EmptyView()
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        HStack(spacing: 2) {
            switch item.state {
            case .waiting, .fetching, .downloading, .processing:
                iconButton("xmark.circle.fill", help: "Cancel") { queue.cancel(item) }
            case .finished:
                if let file = item.outputFile {
                    iconButton("play.circle", help: "Open") { NSWorkspace.shared.open(file) }
                    iconButton("magnifyingglass.circle", help: "Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([file])
                    }
                }
            case .failed, .cancelled:
                if item.state == .failed && !item.log.isEmpty {
                    iconButton("doc.text.magnifyingglass", help: "Show Log") { showLog = true }
                }
                iconButton("arrow.clockwise.circle", help: "Retry") { queue.retry(item) }
            }
        }
    }

    private func iconButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(help)
        .accessibilityLabel(help)
    }

    @ViewBuilder
    private var contextMenu: some View {
        if let file = item.outputFile, item.state == .finished {
            Button("Open") { NSWorkspace.shared.open(file) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
            Divider()
        }
        Button("Copy Link") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(item.url, forType: .string)
        }
        if !item.log.isEmpty {
            Button("Show Log") { showLog = true }
        }
        Divider()
        if item.state.isActive || item.state == .waiting {
            Button("Cancel") { queue.cancel(item) }
        }
        Button("Remove from List") { queue.remove(item) }
    }
}

struct LogView: View {
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("yt-dlp output").font(.headline)
                Spacer()
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
                }
            }
            ScrollView {
                Text(lines.joined(separator: "\n"))
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .frame(width: 460, height: 260)
    }
}
