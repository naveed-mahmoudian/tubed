import SwiftUI

/// First-run screen that downloads yt-dlp, Deno and FFmpeg.
struct SetupView: View {
    @Environment(ToolManager.self) private var tools

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)

            VStack(spacing: 6) {
                Text("Welcome to Tubed")
                    .font(.largeTitle.weight(.semibold))
                Text("Tubed uses three free, open-source tools to download videos. They're downloaded once (about 130 MB) and kept up to date automatically.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 380)
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(Tool.allCases) { tool in
                    HStack(spacing: 10) {
                        Image(systemName: tools.isInstalled(tool) ? "checkmark.circle.fill" : "arrow.down.circle")
                            .foregroundStyle(tools.isInstalled(tool) ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(tool.name).font(.headline)
                            Text(tool.role).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .frame(width: 280, alignment: .leading)
            .card(fill: false)

            VStack(spacing: 10) {
                if tools.busy {
                    ProgressView(value: tools.progress)
                        .frame(width: 280)
                    Text(tools.statusText)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Button {
                        Task { await tools.installMissing() }
                    } label: {
                        Text(tools.lastError == nil ? "Install Components" : "Try Again")
                            .frame(width: 200)
                    }
                    .prominentStyle()
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                }
                if let error = tools.lastError {
                    Text(error)
                        .font(.callout)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                }
            }
            .frame(height: 80, alignment: .top)
            Spacer()
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
