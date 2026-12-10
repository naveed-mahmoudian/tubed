import AppKit
import SwiftUI

struct DestinationRow: View {
    @Binding var path: String
    var carded = true

    var body: some View {
        if carded { row.card() } else { row }
    }

    private var row: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: expanded))
                .resizable()
                .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text("Save to")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(displayName)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(expanded)
            }
            Spacer()
            Button {
                NSWorkspace.shared.open(URL(fileURLWithPath: expanded, isDirectory: true))
            } label: {
                Image(systemName: "folder")
            }
            .buttonStyle(.borderless)
            .help("Open in Finder")
            .accessibilityLabel("Open in Finder")
            Button("Change…", action: choose)
        }
    }

    private var expanded: String { (path as NSString).expandingTildeInPath }

    private var displayName: String {
        let home = NSHomeDirectory()
        return expanded.hasPrefix(home) ? "~" + expanded.dropFirst(home.count) : expanded
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.directoryURL = URL(fileURLWithPath: expanded, isDirectory: true)
        if panel.runModal() == .OK, let url = panel.url {
            path = url.path
        }
    }
}
