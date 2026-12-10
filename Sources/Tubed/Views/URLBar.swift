import SwiftUI

struct URLBar: View {
    @Environment(Composer.self) private var composer
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var composer = composer
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "link")
                    .foregroundStyle(.secondary)
                TextField("Paste a YouTube link", text: $composer.urlText)
                    .textFieldStyle(.plain)
                    .font(.body)
                    .focused($focused)
                    .onSubmit { composer.scheduleFetch(immediately: true) }
                if !composer.urlText.isEmpty {
                    Button {
                        composer.clear()
                        focused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(.background, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(focused ? Color.accentColor.opacity(0.7) : Color.secondary.opacity(0.25), lineWidth: focused ? 2 : 1)
            )

            PasteButton(payloadType: String.self) { strings in
                guard let s = strings.first else { return }
                Task { @MainActor in composer.urlText = s.trimmingCharacters(in: .whitespacesAndNewlines) }
            }
            .labelStyle(.titleAndIcon)
            .controlSize(.large)
        }
        .onAppear { focused = true }
    }
}
