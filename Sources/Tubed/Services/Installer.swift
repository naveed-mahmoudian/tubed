import CryptoKit
import Foundation

enum InstallError: LocalizedError {
    case http(URL, Int)
    case checksumMismatch(String)
    case checksumMissing(String)
    case missingFile(String)
    case commandFailed(String, String)

    var errorDescription: String? {
        switch self {
        case .http(let url, let code): "Download failed (HTTP \(code)) for \(url.host() ?? url.absoluteString)."
        case .checksumMismatch(let name): "Checksum mismatch for \(name). The download may be corrupted; try again."
        case .checksumMissing(let name): "Couldn't find a published checksum for \(name)."
        case .missingFile(let name): "\(name) wasn't found in the downloaded archive."
        case .commandFailed(let cmd, let out): "\(cmd) failed: \(out)"
        }
    }
}

/// Low-level helpers for fetching and unpacking tool archives.
enum Installer {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 60
        config.httpAdditionalHeaders = ["User-Agent": "Tubed (macOS)"]
        return URLSession(configuration: config)
    }()

    /// Downloads `url` to `destination`, reporting progress. Returns the final URL after redirects.
    @discardableResult
    static func download(
        _ url: URL,
        to destination: URL,
        progress: @escaping @Sendable (Double) -> Void = { _ in }
    ) async throws -> URL {
        let box = ObservationBox()
        let taskBox = TaskBox()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<URL, Error>) in
                let task = session.downloadTask(with: url) { tmp, response, error in
                    box.observation = nil
                    if let error { cont.resume(throwing: error); return }
                    guard let tmp, let http = response as? HTTPURLResponse else {
                        cont.resume(throwing: URLError(.badServerResponse)); return
                    }
                    guard (200..<300).contains(http.statusCode) else {
                        cont.resume(throwing: InstallError.http(url, http.statusCode)); return
                    }
                    do {
                        let fm = FileManager.default
                        try? fm.removeItem(at: destination)
                        try fm.moveItem(at: tmp, to: destination)
                        cont.resume(returning: http.url ?? url)
                    } catch {
                        cont.resume(throwing: error)
                    }
                }
                box.observation = task.progress.observe(\.fractionCompleted) { p, _ in
                    progress(p.fractionCompleted)
                }
                taskBox.task = task
                task.resume()
            }
        } onCancel: {
            taskBox.task?.cancel()
        }
    }

    /// Fetches a small text resource.
    static func text(_ url: URL) async throws -> (String, URL) {
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw InstallError.http(url, http.statusCode)
        }
        return (String(decoding: data, as: UTF8.self), response.url ?? url)
    }

    /// Follows redirects with a HEAD request and returns the final URL (used to read
    /// the latest GitHub release tag without hitting the API rate limit).
    /// `rangedGet` asks for a single byte instead of using HEAD, for servers that
    /// answer HEAD unreliably.
    static func resolveRedirect(_ url: URL, rangedGet: Bool = false) async throws -> URL {
        var request = URLRequest(url: url)
        if rangedGet {
            request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        } else {
            request.httpMethod = "HEAD"
        }
        let (_, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<400).contains(http.statusCode) {
            throw InstallError.http(url, http.statusCode)
        }
        return response.url ?? url
    }

    /// Finds the hash for `fileName` in a `sha256sum`-style listing ("<hash>  <name>").
    static func checksum(for fileName: String, in listing: String) -> String? {
        for line in listing.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard let hash = parts.first, hash.count == 64 else { continue }
            if parts.count == 1 { return String(hash).lowercased() }
            let name = parts.last!.trimmingCharacters(in: CharacterSet(charactersIn: "*"))
            if name == fileName { return String(hash).lowercased() }
        }
        return nil
    }

    static func sha256(of file: URL) async throws -> String {
        try await Task.detached(priority: .utility) {
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            var hasher = SHA256()
            while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
                hasher.update(data: chunk)
            }
            return hasher.finalize().map { String(format: "%02x", $0) }.joined()
        }.value
    }

    static func verify(_ file: URL, expected: String, name: String) async throws {
        let actual = try await sha256(of: file)
        guard actual == expected.lowercased() else { throw InstallError.checksumMismatch(name) }
    }

    static func unzip(_ archive: URL, into folder: URL) async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let r = try await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/ditto"), ["-x", "-k", archive.path, folder.path])
        guard r.succeeded else { throw InstallError.commandFailed("Unzip", r.stderr) }
    }

    /// Searches `folder` recursively for an executable file named `name`.
    static func findFile(named name: String, in folder: URL) -> URL? {
        let fm = FileManager.default
        guard let e = fm.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey]) else { return nil }
        for case let url as URL in e where url.lastPathComponent == name {
            if (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true { return url }
        }
        return nil
    }

    /// Makes a downloaded binary runnable: executable bit, no quarantine, valid signature.
    static func prepareExecutable(_ file: URL) async throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        _ = try? await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/xattr"), ["-d", "com.apple.quarantine", file.path])
        let check = try await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/codesign"), ["--verify", file.path])
        if !check.succeeded {
            // Apple Silicon refuses to run unsigned code; an ad-hoc signature is enough.
            let sign = try await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/codesign"), ["--force", "--sign", "-", file.path])
            guard sign.succeeded else { throw InstallError.commandFailed("codesign", sign.stderr) }
        }
    }

    /// Moves `item` to `destination`, replacing anything already there.
    static func replace(_ destination: URL, with item: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: destination.path) {
            _ = try fm.replaceItemAt(destination, withItemAt: item)
        } else {
            try fm.moveItem(at: item, to: destination)
        }
    }
}

private final class ObservationBox: @unchecked Sendable {
    var observation: NSKeyValueObservation?
}

private final class TaskBox: @unchecked Sendable {
    var task: URLSessionTask?
}
