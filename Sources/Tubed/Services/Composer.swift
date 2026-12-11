import Foundation
import Observation
import TubedCore

/// A file name the user typed for one download (without extension).
struct CustomFileName: Sendable, Hashable, Codable {
    var name: String
    /// Folder from the naming template (e.g. a channel folder), kept as-is.
    var folder: String?
}

/// State of the "new download" area in the main window: the URL and its fetched details.
@Observable @MainActor
final class Composer {
    enum Phase: Equatable {
        case empty
        case invalid
        case loading
        case loaded(FetchedInfo)
        case failed(FriendlyError)
    }

    var urlText = "" {
        didSet { if urlText != oldValue { scheduleFetch() } }
    }
    private(set) var phase: Phase = .empty {
        didSet { if phase != oldValue { updateDefaultFileName() } }
    }

    /// The file name shown in the main window. Starts as the name the Settings
    /// template produces for this video, and the user can type over it.
    var fileName = ""
    /// The template-generated name for the loaded video (no extension), if any.
    private(set) var defaultFileName: String?
    /// Folder part of the template (e.g. a per-channel folder), if any.
    private(set) var fileFolder: String?

    /// True when the user typed a name different from the default.
    var isFileNameEdited: Bool {
        guard let defaultFileName else { return false }
        return fileName.trimmingCharacters(in: .whitespaces) != defaultFileName
    }

    /// The name that will actually be used if it differs from what was typed
    /// (for example "AC/DC" becomes "AC-DC"), so the UI can say so.
    var sanitizedFileNameIfChanged: String? {
        guard isFileNameEdited, let clean = FileNaming.sanitize(fileName) else { return nil }
        return clean == fileName.trimmingCharacters(in: .whitespaces) ? nil : clean
    }

    func resetFileName() {
        fileName = defaultFileName ?? ""
    }

    private func updateDefaultFileName() {
        guard case .loaded(let f) = phase else {
            defaultFileName = nil
            fileFolder = nil
            fileName = ""
            return
        }
        if let suggested = f.suggestedFilename {
            let parts = FileNaming.split(suggested: suggested)
            defaultFileName = parts.name
            fileFolder = parts.folder
        } else {
            defaultFileName = FileNaming.sanitize(f.info.title) ?? f.info.id
            fileFolder = nil
        }
        fileName = defaultFileName ?? ""
    }

    @ObservationIgnored private var fetchTask: Task<Void, Never>?
    @ObservationIgnored private let tools: ToolManager

    init(tools: ToolManager) {
        self.tools = tools
    }

    /// The cleaned-up URL, or nil if the text doesn't look like a link.
    var normalizedURL: String? { Self.normalize(urlText) }

    var fetched: FetchedInfo? {
        if case .loaded(let f) = phase { return f }
        return nil
    }

    var canDownload: Bool {
        switch phase {
        case .loaded, .loading: true
        default: false
        }
    }

    static func normalize(_ text: String) -> String? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !s.contains(" ") else { return nil }
        if !s.lowercased().hasPrefix("http://") && !s.lowercased().hasPrefix("https://") {
            s = "https://" + s
        }
        guard let url = URL(string: s), let host = url.host(), host.contains(".") else { return nil }
        return url.absoluteString
    }

    func scheduleFetch(immediately: Bool = false) {
        fetchTask?.cancel()
        guard let url = normalizedURL else {
            phase = urlText.trimmingCharacters(in: .whitespaces).isEmpty ? .empty : .invalid
            return
        }
        guard tools.isReady else { phase = .empty; return }
        phase = .loading
        let tools = self.tools
        fetchTask = Task {
            if !immediately { try? await Task.sleep(for: .milliseconds(350)) }
            guard !Task.isCancelled else { return }
            do {
                let info = try await InfoFetcher.fetch(
                    url: url, tools: tools.paths, extras: Prefs.extraOptions(), tempDirectory: tools.tempDirectory
                )
                guard !Task.isCancelled else { return }
                phase = .loaded(info)
            } catch {
                guard !Task.isCancelled else { return }
                let friendly = (error as? TubedError)?.friendly ?? .init(message: error.localizedDescription, suggestion: .none)
                phase = .failed(friendly)
            }
        }
    }

    /// Hands the current URL off to the queue and clears the field. `fileName` is
    /// set only when the user chose their own name.
    func takeForDownload() -> (url: String, fetched: FetchedInfo?, fileName: CustomFileName?)? {
        guard let url = normalizedURL, canDownload else { return nil }
        let fetched = self.fetched
        var custom: CustomFileName?
        if isFileNameEdited, let clean = FileNaming.sanitize(fileName), clean != defaultFileName {
            custom = CustomFileName(name: clean, folder: fileFolder)
        }
        fetchTask?.cancel()
        fetchTask = nil
        urlText = ""
        phase = .empty
        return (url, fetched, custom)
    }

    func clear() {
        urlText = ""
    }
}
