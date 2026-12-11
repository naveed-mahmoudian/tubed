import Foundation
import TubedCore

/// yt-dlp metadata for one URL, plus the saved `-J` file that the download step reuses.
struct FetchedInfo: Sendable, Hashable {
    var info: VideoInfo
    var jsonFile: URL
    /// What the naming template in Settings produces, relative to the download
    /// folder, e.g. "Me at the zoo [jNQXAC9IVRw].webm".
    var suggestedFilename: String?
    var fetchedAt: Date = .now

    /// Signed stream URLs expire after a few hours; refetch well before that.
    var isFresh: Bool { Date.now.timeIntervalSince(fetchedAt) < 3 * 3600 }
}

struct TubedError: LocalizedError, Sendable {
    var friendly: FriendlyError
    var log: String
    var errorDescription: String? { friendly.message }
}

enum InfoFetcher {
    static func fetch(url: String, tools: ToolPaths, extras: ExtraOptions, tempDirectory: URL) async throws -> FetchedInfo {
        let args = YTDLPCommand.infoArguments(url: url, tools: tools, extras: extras)
        let result = try await ProcessRunner.run(tools.ytdlp, args, extraPath: [tools.deno.deletingLastPathComponent()])
        try Task.checkCancellation()

        // Output is a "TUBEDFILENAME|…" line followed by one line of JSON.
        let lines = result.stdout.split(whereSeparator: \.isNewline)
        let suggested = lines.first { $0.hasPrefix(YTDLPCommand.filenameMarker) }
            .map { String($0.dropFirst(YTDLPCommand.filenameMarker.count)) }
        let json = lines.last { $0.hasPrefix("{") }.map(String.init) ?? ""

        guard result.succeeded, let data = json.data(using: .utf8), !data.isEmpty else {
            let errorLine = result.stderr.split(whereSeparator: \.isNewline)
                .last(where: { $0.hasPrefix("ERROR:") })
                .map { String($0.dropFirst(6)) } ?? result.stderr
            throw TubedError(friendly: ErrorClassifier.classify(errorLine), log: result.stderr)
        }

        let info: VideoInfo
        do {
            info = try VideoInfo.decode(data)
        } catch {
            throw TubedError(
                friendly: .init(message: "Couldn't read the video details.", suggestion: .updateYTDLP),
                log: "\(error)\n\(result.stderr)"
            )
        }
        if info.isPlaylist {
            throw TubedError(
                friendly: .init(message: "That's a playlist link. Paste a link to a single video.", suggestion: .none),
                log: ""
            )
        }

        let file = tempDirectory.appending(path: "info-\(UUID().uuidString).json")
        try data.write(to: file)
        return FetchedInfo(info: info, jsonFile: file, suggestedFilename: suggested)
    }
}
