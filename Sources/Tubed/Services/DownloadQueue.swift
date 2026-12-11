import AppKit
import Foundation
import Observation
import TubedCore

@Observable @MainActor
final class DownloadItem: Identifiable {
    enum State: Equatable {
        case waiting, fetching, downloading, processing, finished, failed, cancelled

        var isActive: Bool { self == .fetching || self == .downloading || self == .processing }
        var isDone: Bool { self == .finished || self == .failed || self == .cancelled }
    }

    let id: UUID
    let url: String
    let options: DownloadOptions
    let destination: URL
    var extras: ExtraOptions

    var fetched: FetchedInfo?
    /// Name chosen by the user for this download; nil means the Settings template.
    let customFileName: CustomFileName?
    var title: String
    var author: String?
    var thumbnail: URL?

    var state: State = .waiting
    var fraction: Double?
    var stream: DownloadProgress.Stream = .video
    var detail = ""
    var error: FriendlyError?
    var outputFile: URL?
    var expectedFilename: String?
    private(set) var log: [String] = []

    @ObservationIgnored var process: ManagedProcess?
    @ObservationIgnored var task: Task<Void, Never>?
    @ObservationIgnored var cancelRequested = false

    /// When the download was added.
    let addedAt: Date

    init(url: String, fetched: FetchedInfo?, options: DownloadOptions, destination: URL, extras: ExtraOptions, customFileName: CustomFileName? = nil) {
        self.id = UUID()
        self.addedAt = .now
        self.url = url
        self.fetched = fetched
        self.customFileName = customFileName
        self.options = options
        self.destination = destination
        self.extras = extras
        self.title = fetched?.info.title ?? url
        self.author = fetched?.info.author
        self.thumbnail = fetched?.info.thumbnail
    }

    /// Restores a download saved in the history file.
    init(record r: DownloadRecord) {
        id = r.id
        addedAt = r.addedAt
        url = r.url
        options = r.options
        destination = URL(fileURLWithPath: r.destination, isDirectory: true)
        extras = Prefs.extraOptions()
        customFileName = r.customFileName
        title = r.title
        author = r.author
        thumbnail = r.thumbnail
        outputFile = r.outputFile.map { URL(fileURLWithPath: $0) }
        error = r.error
        switch r.state {
        case "finished": state = .finished
        case "failed": state = .failed
        default: state = .cancelled
        }
        detail = r.detail
        fraction = state == .finished ? 1 : nil
    }

    var record: DownloadRecord {
        // Anything still waiting or running when Tubed quits can be retried later.
        let interrupted = !state.isDone
        return DownloadRecord(
            id: id, addedAt: addedAt, url: url, options: options, destination: destination.path,
            customFileName: customFileName, title: title, author: author, thumbnail: thumbnail,
            state: interrupted ? "cancelled" : "\(state)",
            detail: interrupted ? "Interrupted when Tubed quit" : detail,
            outputFile: outputFile?.path, error: error
        )
    }

    func appendLog(_ line: String) {
        log.append(line)
        if log.count > 400 { log.removeFirst(log.count - 400) }
    }

    func apply(_ info: FetchedInfo) {
        fetched = info
        title = info.info.title
        author = info.info.author
        thumbnail = info.info.thumbnail
    }
}

/// One download as stored in history.json.
struct DownloadRecord: Codable {
    var id: UUID
    var addedAt: Date
    var url: String
    var options: DownloadOptions
    var destination: String
    var customFileName: CustomFileName?
    var title: String
    var author: String?
    var thumbnail: URL?
    var state: String
    var detail: String
    var outputFile: String?
    var error: FriendlyError?
}

@Observable @MainActor
final class DownloadQueue {
    private(set) var items: [DownloadItem] = []
    private let tools: ToolManager
    private let historyFile: URL
    static let historyLimit = 200

    init(tools: ToolManager) {
        self.tools = tools
        historyFile = tools.supportDirectory.appending(path: "history.json")
        loadHistory()
    }

    // MARK: History

    private func loadHistory() {
        guard let data = try? Data(contentsOf: historyFile) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let records = try? decoder.decode([DownloadRecord].self, from: data) else { return }
        items = records.prefix(Self.historyLimit).map(DownloadItem.init(record:))
    }

    /// Writes the list (newest first) so it survives quitting and app updates.
    func saveHistory() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(items.prefix(Self.historyLimit).map(\.record)) else { return }
        try? data.write(to: historyFile, options: .atomic)
    }

    var hasActive: Bool { items.contains { $0.state.isActive } }
    var hasFinished: Bool { items.contains { $0.state.isDone } }

    func add(url: String, fetched: FetchedInfo?, options: DownloadOptions, destination: URL, fileName: CustomFileName? = nil) {
        let item = DownloadItem(
            url: url, fetched: fetched, options: options, destination: destination,
            extras: Prefs.extraOptions(), customFileName: fileName
        )
        items.insert(item, at: 0)
        pump()
        saveHistory()
    }

    func cancel(_ item: DownloadItem) {
        switch item.state {
        case .waiting:
            item.state = .cancelled
            item.detail = "Cancelled"
            saveHistory()
        case .fetching, .downloading, .processing:
            item.cancelRequested = true
            item.detail = "Cancelling…"
            item.task?.cancel()
            if let p = item.process {
                p.interrupt()
                Task {
                    try? await Task.sleep(for: .seconds(4))
                    p.terminate()
                }
            }
        default:
            break
        }
    }

    func retry(_ item: DownloadItem) {
        guard item.state == .failed || item.state == .cancelled else { return }
        item.state = .waiting
        item.error = nil
        item.fraction = nil
        item.detail = ""
        item.cancelRequested = false
        item.extras = Prefs.extraOptions()
        if let f = item.fetched, !f.isFresh || !FileManager.default.fileExists(atPath: f.jsonFile.path) {
            item.fetched = nil
        }
        pump()
    }

    func remove(_ item: DownloadItem) {
        if item.state.isActive { cancel(item) }
        items.removeAll { $0.id == item.id }
        saveHistory()
    }

    func clearFinished() {
        items.removeAll { $0.state.isDone }
        saveHistory()
    }

    /// Starts waiting items while there is capacity.
    func pump() {
        guard tools.isReady, !tools.busy else { return }
        let limit = max(1, UserDefaults.standard.integer(forKey: Prefs.maxConcurrent))
        var running = items.filter { $0.state.isActive }.count
        // Oldest first: items are stored newest-first.
        for item in items.reversed() where item.state == .waiting && running < limit {
            running += 1
            item.state = item.fetched == nil ? .fetching : .downloading
            item.task = Task { await self.run(item) }
        }
    }

    // MARK: - Running one item

    private func run(_ item: DownloadItem) async {
        defer {
            item.process = nil
            item.task = nil
            pump()
            saveHistory()
        }
        let paths = tools.paths

        // 1. Metadata (skipped when the main window already fetched it).
        if item.fetched == nil {
            item.state = .fetching
            item.detail = "Getting video info…"
            do {
                let info = try await InfoFetcher.fetch(url: item.url, tools: paths, extras: item.extras, tempDirectory: tools.tempDirectory)
                item.apply(info)
            } catch {
                if item.cancelRequested || Task.isCancelled { return markCancelled(item) }
                let e = error as? TubedError
                e?.log.split(whereSeparator: \.isNewline).forEach { item.appendLog(String($0)) }
                return markFailed(item, e?.friendly ?? .init(message: error.localizedDescription, suggestion: .none))
            }
        }
        if item.cancelRequested { return markCancelled(item) }

        // 2. Download.
        guard let fetched = item.fetched else { return }
        item.state = .downloading
        item.detail = "Starting…"
        item.fraction = nil

        var outputTemplate: String?
        if let custom = item.customFileName {
            let name = Self.availableName(custom, ext: FileNaming.finalExtension(for: item.options), in: item.destination)
            outputTemplate = FileNaming.literalTemplate(name: name, folder: custom.folder)
        }
        var args = YTDLPCommand.downloadArguments(
            source: .infoJSON(fetched.jsonFile),
            destination: item.destination,
            options: item.options,
            extras: item.extras,
            tools: paths,
            outputTemplate: outputTemplate
        )
        args.insert(contentsOf: ["--print", "before_dl:TUBEDNAME|%(filename)s"], at: 0)

        let process = ManagedProcess(executable: paths.ytdlp, arguments: args, extraPath: [paths.deno.deletingLastPathComponent()])
        item.process = process

        let (lines, continuation) = AsyncStream.makeStream(of: String.self)
        let runner = Task.detached { () -> Int32 in
            defer { continuation.finish() }
            return (try? await process.run { _, line in continuation.yield(line) }) ?? -1
        }

        var lastError: String?
        for await line in lines {
            if line.hasPrefix("TUBEDNAME|") {
                item.expectedFilename = String(line.dropFirst("TUBEDNAME|".count))
                continue
            }
            switch ProgressParser.parse(line) {
            case .progress(let p):
                update(item, with: p)
            case .finalPath(let path):
                item.outputFile = URL(fileURLWithPath: path)
            case .error(let message):
                lastError = message
                item.appendLog(line)
            case .other(let text):
                if !text.isEmpty { item.appendLog(text) }
            }
        }
        let status = await runner.value

        if item.cancelRequested {
            cleanupPartials(item)
            return markCancelled(item)
        }
        guard status == 0 else {
            cleanupPartials(item)
            return markFailed(item, ErrorClassifier.classify(lastError ?? item.log.last ?? ""))
        }

        // 3. Done.
        item.state = .finished
        item.fraction = 1
        if let file = item.outputFile {
            let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize).flatMap { $0 }
            item.detail = [size.map { Formatting.bytes(Int64($0)) }, item.options.summary].compactMap { $0 }.joined(separator: " · ")
        } else {
            item.detail = "Done · \(item.options.summary)"
        }
        try? FileManager.default.removeItem(at: fetched.jsonFile)

        let d = UserDefaults.standard
        if d.bool(forKey: Prefs.notifyWhenDone) {
            Notifier.post(title: "Download complete", body: item.title)
        }
        if d.bool(forKey: Prefs.revealWhenDone), let file = item.outputFile {
            NSWorkspace.shared.activateFileViewerSelecting([file])
        }
    }

    /// Avoids overwriting (or silently skipping because of) an existing file with a
    /// name the user typed: "Name" becomes "Name 2", "Name 3", and so on.
    static func availableName(_ custom: CustomFileName, ext: String?, in destination: URL) -> String {
        guard let ext else { return custom.name }
        let folder = custom.folder.map { destination.appending(path: $0, directoryHint: .isDirectory) } ?? destination
        var candidate = custom.name
        var n = 2
        while FileManager.default.fileExists(atPath: folder.appending(path: "\(candidate).\(ext)").path) {
            candidate = "\(custom.name) \(n)"
            n += 1
        }
        return candidate
    }

    private func update(_ item: DownloadItem, with p: DownloadProgress) {
        if p.isFinished {
            item.fraction = 1
            item.state = .processing
            item.detail = "Finishing…"
            return
        }
        item.state = .downloading
        item.stream = p.stream
        item.fraction = p.fraction
        var parts: [String] = []
        if item.options.kind == .video {
            parts.append(p.stream == .video ? "Video" : "Audio")
        }
        if let done = p.downloadedBytes {
            if let total = p.totalBytes {
                parts.append("\(Formatting.bytes(done)) of \(Formatting.bytes(total))")
            } else {
                parts.append(Formatting.bytes(done))
            }
        }
        if let speed = p.speed { parts.append(Formatting.speed(speed)) }
        if let eta = p.eta { parts.append(Formatting.eta(eta)) }
        item.detail = parts.joined(separator: " · ")
    }

    private func markFailed(_ item: DownloadItem, _ error: FriendlyError) {
        item.state = .failed
        item.error = error
        item.detail = error.message
        item.fraction = nil
        if error.suggestion == .useCookies && item.extras.cookies != .none {
            item.detail += " (Cookies are already on; make sure you're signed in to YouTube in \(item.extras.cookies.label).)"
        }
    }

    private func markCancelled(_ item: DownloadItem) {
        item.state = .cancelled
        item.detail = "Cancelled"
        item.fraction = nil
    }

    /// Removes yt-dlp's intermediate files (.part, .ytdl, per-format streams) for this item.
    private func cleanupPartials(_ item: DownloadItem) {
        guard let name = item.expectedFilename else { return }
        let expected = URL(fileURLWithPath: name, relativeTo: item.destination).standardizedFileURL
        let folder = expected.deletingLastPathComponent()
        let stem = expected.deletingPathExtension().lastPathComponent
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(atPath: folder.path) else { return }
        for file in contents where file.hasPrefix(stem) {
            let rest = file.dropFirst(stem.count)
            let isPartial = file.hasSuffix(".part") || file.hasSuffix(".ytdl") || file.contains(".part-Frag")
                || rest.range(of: #"^\.f[0-9A-Za-z-]+\."#, options: .regularExpression) != nil
                || rest.hasPrefix(".temp.")
                // Thumbnail fetched for embedding, and subtitle sidecars.
                || rest.range(of: #"^\.(jpg|jpeg|webp|png)$"#, options: [.regularExpression, .caseInsensitive]) != nil
                || rest.range(of: #"^\.[A-Za-z0-9_-]+\.(vtt|srt|ass|ttml|srv[0-9]|json3)$"#, options: .regularExpression) != nil
            if isPartial {
                try? fm.removeItem(at: folder.appending(path: file))
            }
        }
    }
}
