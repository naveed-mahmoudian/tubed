import AppKit
import SwiftUI
import TubedCore

/// Sheet shown at launch when an update is found and automatic updates are off.
struct UpdatePromptView: View {
    let prompt: UpdatePrompt
    @Environment(UpdateCenter.self) private var updates
    @Environment(ToolManager.self) private var tools

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(message)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            details

            HStack {
                Button("Skip This Version") { updates.skip(prompt) }
                Spacer()
                Button("Remind Me Next Time") { updates.remindLater(prompt) }
                    .keyboardShortcut(.cancelAction)
                Button("Update Now") { updates.updateNow(prompt) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
    }

    private var title: String {
        switch prompt {
        case .app: "A new version of Tubed is available"
        case .tools(let u): u.count == 1 ? "A component update is available" : "Component updates are available"
        }
    }

    private var message: String {
        switch prompt {
        case .app(let r):
            "Tubed \(updates.app.versionText(r)) is available. You have \(updates.app.currentVersionText). Tubed will relaunch after updating; your settings and downloads are kept."
        case .tools:
            "Tubed uses these tools to download and convert videos. YouTube changes often, so keeping them current keeps downloads working."
        }
    }

    @ViewBuilder
    private var details: some View {
        switch prompt {
        case .app(let r):
            let notes = r.displayNotes
            if !notes.isEmpty {
                ScrollView {
                    Text(ReleaseNotes.attributed(notes))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(12)
                }
                .frame(height: 170)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator.opacity(0.5)))
            }
            Link("View release on GitHub", destination: r.pageURL)
                .font(.callout)
        case .tools(let u):
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Tool.allCases.filter { u[$0] != nil }) { tool in
                    LabeledContent {
                        Text("\(tools.versions[tool] ?? "?")  →  \(u[tool] ?? "")")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    } label: {
                        Text(tool.name)
                    }
                }
            }
            .card()
        }
    }
}

enum ReleaseNotes {
    /// Release notes are Markdown; SwiftUI's Text only handles inline Markdown, so
    /// headings become bold lines and list dashes become bullets.
    static func attributed(_ markdown: String) -> AttributedString {
        var inCode = false
        let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).compactMap { raw -> String? in
            let line = String(raw)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") { inCode.toggle(); return nil }
            if inCode { return line }
            if trimmed.hasPrefix("#") {
                let text = trimmed.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
                return "**\(text)**"
            }
            if let dash = line.firstIndex(where: { $0 != " " }), line[dash...].hasPrefix("- ") || line[dash...].hasPrefix("* ") {
                let indent = String(repeating: "    ", count: line.distance(from: line.startIndex, to: dash) / 2)
                return indent + "• " + line[line.index(dash, offsetBy: 2)...]
            }
            return line
        }
        let text = lines.joined(separator: "\n")
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

/// Thin strip at the bottom of the main window while Tubed or its components update.
struct UpdateBanner: View {
    @Environment(AppUpdater.self) private var app
    @Environment(ToolManager.self) private var tools

    var body: some View {
        if let content {
            HStack(spacing: 10) {
                content
            }
            .font(.callout)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.bar)
            .overlay(alignment: .top) { Divider() }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private var content: AnyView? {
        switch app.phase {
        case .downloading(let f):
            return AnyView(progressRow("Downloading Tubed update…", value: f))
        case .installing:
            return AnyView(progressRow("Installing Tubed update…", value: nil))
        case .relaunching:
            return AnyView(progressRow("Relaunching Tubed…", value: nil))
        case .failed(let message):
            return AnyView(Group {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(message).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Link("Releases", destination: AppUpdater.releasesPage)
                Button("Dismiss") { app.dismissError() }
            })
        default:
            break
        }
        if tools.isReady, tools.busy, tools.statusText.hasPrefix("Updating") {
            return AnyView(progressRow(tools.statusText, value: tools.progress))
        }
        return nil
    }

    private func progressRow(_ text: String, value: Double?) -> some View {
        Group {
            Text(text).foregroundStyle(.secondary)
            Spacer()
            if let value {
                ProgressView(value: value).frame(width: 140)
            } else {
                ProgressView().controlSize(.small)
            }
        }
    }
}
