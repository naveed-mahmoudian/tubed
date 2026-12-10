import Foundation
import Observation
import TubedCore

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
    private(set) var phase: Phase = .empty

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

    /// Hands the current URL off to the queue and clears the field.
    func takeForDownload() -> (url: String, fetched: FetchedInfo?)? {
        guard let url = normalizedURL, canDownload else { return nil }
        let fetched = self.fetched
        fetchTask?.cancel()
        fetchTask = nil
        urlText = ""
        phase = .empty
        return (url, fetched)
    }

    func clear() {
        urlText = ""
    }
}
