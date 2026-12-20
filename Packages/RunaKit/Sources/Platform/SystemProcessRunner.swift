import Foundation

/// Runs child processes with `Foundation.Process` (adapted from Sylvra).
public struct SystemProcessRunner: ProcessRunning {
    public init() {}

    public func run(
        _ executable: URL, arguments: [String], workingDirectory: URL?, environment: [String: String]
    ) async throws -> ProcessResult {
        let box = ProcessBox()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let process = Process()
                process.executableURL = executable
                process.arguments = arguments
                process.currentDirectoryURL = workingDirectory
                process.environment = ExecutableLocator.environment.merging(environment) { $1 }
                process.standardInput = FileHandle.nullDevice
                let stdout = Pipe()
                let stderr = Pipe()
                process.standardOutput = stdout
                process.standardError = stderr
                // Read both pipes at once, so a large output cannot block the child.
                let output = PipeBuffer(pipe: stdout)
                let errors = PipeBuffer(pipe: stderr)
                process.terminationHandler = { finished in
                    continuation.resume(
                        returning: ProcessResult(
                            exitCode: finished.terminationStatus, standardOutput: output.finish(),
                            standardError: errors.finish()))
                }
                do {
                    guard !box.isCancelled else { throw CancellationError() }
                    try process.run()
                    // `terminate()` on a process that never ran raises an exception, so the box gets it now.
                    box.set(process)
                } catch {
                    // Without a child, only closing the write ends lets the readers finish.
                    try? stdout.fileHandleForWriting.close()
                    try? stderr.fileHandleForWriting.close()
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            box.terminate()
        }
    }
}

/// Reads a pipe to its end on a thread of its own.
private final class PipeBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()
    private let done = DispatchGroup()

    init(pipe: Pipe) {
        let handle = pipe.fileHandleForReading
        done.enter()
        let reader = Thread { [self] in
            let all = handle.readDataToEndOfFile()
            lock.withLock { data = all }
            done.leave()
        }
        reader.qualityOfService = .userInitiated
        reader.start()
    }

    func finish() -> String {
        done.wait()
        return lock.withLock { String(decoding: data, as: UTF8.self) }
    }
}

/// Holds the running process so that a task cancellation can stop it.
private final class ProcessBox: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var cancelled = false

    var isCancelled: Bool { lock.withLock { cancelled } }

    func set(_ process: Process) {
        let cancelled = lock.withLock {
            self.process = process
            return self.cancelled
        }
        if cancelled, process.isRunning { process.terminate() }
    }

    func terminate() {
        let process = lock.withLock {
            cancelled = true
            return self.process
        }
        if let process, process.isRunning { process.terminate() }
    }
}

extension SystemProcessRunner: ProcessStreaming {
    public func lines(
        _ executable: URL, arguments: [String], workingDirectory: URL, removing: Set<String>, input: Data
    ) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { continuation in
            let box = ProcessBox()
            continuation.onTermination = { _ in box.terminate() }
            let reader = Thread {
                let process = Process()
                process.executableURL = executable
                process.arguments = arguments
                process.currentDirectoryURL = workingDirectory
                process.environment = ExecutableLocator.environment.filter { !removing.contains($0.key) }
                let (stdin, stdout, stderr) = (Pipe(), Pipe(), Pipe())
                process.standardInput = stdin
                process.standardOutput = stdout
                process.standardError = stderr
                do {
                    guard !box.isCancelled else { throw CancellationError() }
                    try process.run()
                    box.set(process)
                } catch {
                    continuation.finish(throwing: error)
                    return
                }
                let errors = PipeBuffer(pipe: stderr)
                Self.send(input, to: stdin.fileHandleForWriting)
                Self.readLines(of: stdout.fileHandleForReading) { continuation.yield($0) }
                process.waitUntilExit()
                let message = errors.finish().trimmingCharacters(in: .whitespacesAndNewlines)
                let code = process.terminationStatus
                continuation.finish(throwing: code == 0 ? nil : ProcessFailure(exitCode: code, message: message))
            }
            reader.qualityOfService = .userInitiated
            reader.start()
        }
    }

    /// On a thread of its own: a child that does not read yet must not block its output.
    private static func send(_ input: Data, to handle: FileHandle) {
        // A child that ended early must not end Runa with SIGPIPE.
        _ = fcntl(handle.fileDescriptor, F_SETNOSIGPIPE, 1)
        Thread.detachNewThread {
            try? handle.write(contentsOf: input)
            try? handle.close()
        }
    }

    private static func readLines(of handle: FileHandle, yield: (String) -> Void) {
        var rest = Data()
        while true {
            let chunk = handle.availableData
            if chunk.isEmpty { break }
            rest.append(chunk)
            while let end = rest.firstIndex(of: 0x0A) {
                yield(String(decoding: rest[rest.startIndex..<end], as: UTF8.self))
                rest = Data(rest[rest.index(after: end)...])
            }
        }
        if !rest.isEmpty { yield(String(decoding: rest, as: UTF8.self)) }
    }
}
