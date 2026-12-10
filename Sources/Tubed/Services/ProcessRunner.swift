import Foundation

/// A child process whose stdout/stderr are streamed line by line.
final class ManagedProcess: @unchecked Sendable {
    enum Stream: Sendable { case stdout, stderr }

    private let process = Process()
    private let outPipe = Pipe()
    private let errPipe = Pipe()
    private let exit = ExitWaiter()

    init(executable: URL, arguments: [String], extraPath: [URL] = []) {
        process.executableURL = executable
        process.arguments = arguments
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice

        var env = ProcessInfo.processInfo.environment
        let basePath = env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        env["PATH"] = (extraPath.map(\.path) + [basePath]).joined(separator: ":")
        env["PYTHONUNBUFFERED"] = "1"
        env["PYTHONIOENCODING"] = "utf-8"
        env["LC_ALL"] = "en_US.UTF-8"
        process.environment = env

        let exit = self.exit
        process.terminationHandler = { p in exit.finish(p.terminationStatus) }
    }

    /// Runs to completion, calling `onLine` for each output line. Returns the exit status.
    func run(onLine: @escaping @Sendable (Stream, String) -> Void) async throws -> Int32 {
        try process.run()
        let out = outPipe.fileHandleForReading
        let err = errPipe.fileHandleForReading
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await Self.pump(out, .stdout, onLine) }
            group.addTask { await Self.pump(err, .stderr, onLine) }
        }
        return await exit.wait()
    }

    var isRunning: Bool { process.isRunning }

    /// Polite stop (SIGINT): yt-dlp cleans up and stops ffmpeg.
    func interrupt() { if process.isRunning { process.interrupt() } }

    func terminate() { if process.isRunning { process.terminate() } }

    /// Reads a pipe until EOF, splitting it into lines. Uses a readability handler so
    /// the pipe is drained as data arrives (a full pipe would block the child).
    private static func pump(_ handle: FileHandle, _ stream: Stream, _ onLine: @escaping @Sendable (Stream, String) -> Void) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            let splitter = LineSplitter { onLine(stream, $0) }
            handle.readabilityHandler = { h in
                let data = h.availableData
                if data.isEmpty {
                    h.readabilityHandler = nil
                    splitter.finish()
                    done.resume()
                } else {
                    splitter.append(data)
                }
            }
        }
    }
}

/// Accumulates bytes and emits complete lines (split on \n or \r).
private final class LineSplitter: @unchecked Sendable {
    private var buffer = Data()
    private let emit: (String) -> Void

    init(emit: @escaping (String) -> Void) { self.emit = emit }

    // Called serially from the handle's readability queue.
    func append(_ data: Data) {
        buffer.append(data)
        while let i = buffer.firstIndex(where: { $0 == 0x0A || $0 == 0x0D }) {
            let line = buffer[buffer.startIndex..<i]
            buffer.removeSubrange(buffer.startIndex...i)
            if !line.isEmpty { emit(String(decoding: line, as: UTF8.self)) }
        }
    }

    func finish() {
        if !buffer.isEmpty { emit(String(decoding: buffer, as: UTF8.self)) }
        buffer.removeAll()
    }
}

private final class ExitWaiter: @unchecked Sendable {
    private let lock = NSLock()
    private var status: Int32?
    private var continuation: CheckedContinuation<Int32, Never>?

    func finish(_ s: Int32) {
        lock.lock()
        if let c = continuation {
            continuation = nil
            lock.unlock()
            c.resume(returning: s)
        } else {
            status = s
            lock.unlock()
        }
    }

    func wait() async -> Int32 {
        await withCheckedContinuation { c in
            lock.lock()
            if let s = status {
                lock.unlock()
                c.resume(returning: s)
            } else {
                continuation = c
                lock.unlock()
            }
        }
    }
}

struct ProcessResult: Sendable {
    var status: Int32
    var stdout: String
    var stderr: String
    var succeeded: Bool { status == 0 }
}

enum ProcessRunner {
    /// Runs a command and collects all of its output.
    static func run(_ executable: URL, _ arguments: [String], extraPath: [URL] = []) async throws -> ProcessResult {
        let p = ManagedProcess(executable: executable, arguments: arguments, extraPath: extraPath)
        let collector = OutputCollector()
        let status = try await withTaskCancellationHandler {
            try await p.run { stream, line in collector.append(stream, line) }
        } onCancel: {
            p.terminate()
        }
        return ProcessResult(status: status, stdout: collector.stdout, stderr: collector.stderr)
    }
}

final class OutputCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var out: [String] = []
    private var err: [String] = []

    func append(_ stream: ManagedProcess.Stream, _ line: String) {
        lock.lock(); defer { lock.unlock() }
        if stream == .stdout { out.append(line) } else { err.append(line) }
    }

    var stdout: String { lock.lock(); defer { lock.unlock() }; return out.joined(separator: "\n") }
    var stderr: String { lock.lock(); defer { lock.unlock() }; return err.joined(separator: "\n") }
}
