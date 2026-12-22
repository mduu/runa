import Foundation
import Testing

@testable import RunaCore

/// Runs the `runa` command of the app with a fake `open`, and reads the URL as Runa does.
struct RunaCommandTests {
    /// The path as `pwd` prints it: the folder for temporary files lies behind a link.
    private let root: URL = {
        let folder = FileManager.default.temporaryDirectory
        let real = (try? folder.resourceValues(forKeys: [.canonicalPathKey]).canonicalPath) ?? folder.path
        return URL(fileURLWithPath: real).appending(path: "RunaCommand-\(UUID().uuidString)")
    }()
    private var work: URL { root.appending(path: "work") }

    private struct Run {
        let status: Int32
        let error: String
        var output = ""
        /// The app of each call of `open` (`-a <app>`).
        var apps: [String] = []
        let requests: [OpenRequest]
    }

    private func write(_ path: String) throws {
        let file = work.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("# Text\n".utf8).write(to: file)
    }

    private func run(_ arguments: String..., environment: [String: String] = [:]) throws -> Run {
        let files = FileManager.default
        let resources = root.appending(path: "Test.app/Contents/Resources")
        let bin = root.appending(path: "bin")
        let log = root.appending(path: "opened")
        for folder in [resources, bin, work] {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let source = URL(fileURLWithPath: #filePath).appending(path: "../../../../../App/CommandLine/runa")
            .standardizedFileURL
        let command = resources.appending(path: "runa")
        if !files.fileExists(atPath: command.path) { try files.copyItem(at: source, to: command) }
        let apps = root.appending(path: "apps")
        try? files.removeItem(at: log)
        try? files.removeItem(at: apps)
        let open = bin.appending(path: "open")
        let fake = """
            #!/bin/sh
            for a in "$@"; do last=$a; done
            printf '%s\\n' "$last" >> '\(log.path)'
            if [ "$1" = -a ]; then printf '%s\\n' "$2" >> '\(apps.path)'; fi

            """
        try Data(fake.utf8).write(to: open)
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: open.path)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [command.path] + arguments
        process.currentDirectoryURL = work
        process.environment = ["PATH": "\(bin.path):/usr/bin:/bin"].merging(environment) { $1 }
        let errors = Pipe()
        process.standardError = errors
        let printed = Pipe()
        process.standardOutput = printed
        try process.run()
        let output = String(data: printed.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let error = String(data: errors.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        process.waitUntilExit()
        let opened = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        let opening = (try? String(contentsOf: apps, encoding: .utf8)) ?? ""
        return Run(
            status: process.terminationStatus, error: error, output: output,
            apps: opening.split(separator: "\n").map(String.init),
            requests: opened.split(separator: "\n").compactMap { URL(string: String($0)).flatMap(OpenRequest.init) })
    }

    private func cleanUp() { try? FileManager.default.removeItem(at: root) }

    private func request(_ path: String, line: Int? = nil, heading: String? = nil) -> OpenRequest {
        OpenRequest(file: work.appending(path: path), line: line, heading: heading, isFromURL: true)
    }

    @Test func aFileALineAndAHeading() throws {
        defer { cleanUp() }
        try write("specs/a & ä.md")
        let run = try run("specs/a & ä.md", "specs/a & ä.md:120", "specs/a & ä.md#the-layout")
        #expect(run.status == 0)
        #expect(
            run.requests == [
                request("specs/a & ä.md"), request("specs/a & ä.md", line: 120),
                request("specs/a & ä.md", heading: "the-layout"),
            ])
    }

    @Test func theCommandOpensTheAppThatContainsIt() throws {
        defer { cleanUp() }
        try write("a.md")
        let app = root.appending(path: "Test.app").path
        #expect(try run("a.md", "a.md:2").apps == [app, app])
        // Without an argument, the command only starts the app.
        let alone = try run()
        #expect(alone.status == 0)
        #expect(alone.apps == [app])
        #expect(alone.requests.isEmpty)
    }

    @Test(arguments: ["-h", "--help"])
    func helpPrintsTheUsageAndOpensNothing(_ option: String) throws {
        defer { cleanUp() }
        try write("a.md")
        let run = try run("a.md", option)
        #expect(run.status == 0)
        #expect(run.output.contains("runa specs/ux.md:120"))
        #expect(run.apps.isEmpty)
    }

    @Test func aFolder() throws {
        defer { cleanUp() }
        try write("specs/a.md")
        #expect(try run("specs").requests.map(\.file.path) == [work.appending(path: "specs").path])
        #expect(try run(".").requests.map(\.file.path) == [work.path])
    }

    @Test func aNameWinsOverALineAndAHeading() throws {
        defer { cleanUp() }
        try write("notes:12/a.md")
        try write("b#c.md")
        let run = try run("notes:12", "b#c.md")
        #expect(run.requests.map(\.file.path) == ["notes:12", "b#c.md"].map { work.appending(path: $0).path })
        #expect(run.requests.allSatisfy { $0.line == nil && $0.heading == nil })
    }

    @Test func aFolderNameWithANumberSign() throws {
        defer { cleanUp() }
        try write("C#/README.md")
        #expect(
            try run("C#/README.md:12", "C#/README.md#install").requests == [
                request("C#/README.md", line: 12), request("C#/README.md", heading: "install"),
            ])
    }

    @Test func aNameThatStartsWithAHyphen() throws {
        defer { cleanUp() }
        try write("-notes.md")
        try write("-folder/a.md")
        let run = try run("-notes.md:3", "-folder")
        #expect(run.requests.first == request("-notes.md", line: 3))
        #expect(run.requests.last?.file.path == work.appending(path: "-folder").path)
    }

    @Test func aLongPathOfEqualCharacters() throws {
        defer { cleanUp() }
        let name = String(repeating: "a", count: 80) + ".md"
        try write(name)
        #expect(try run(name).requests == [request(name)])
    }

    @Test func cdpathDoesNotChangeThePath() throws {
        defer { cleanUp() }
        try write("specs/a.md")
        try write("other/specs/a.md")
        let run = try run("specs/a.md", environment: ["CDPATH": work.appending(path: "other").path])
        #expect(run.requests == [request("specs/a.md")])
    }

    @Test func aMissingFileAndAFileThatIsNotMarkdownAreErrors() throws {
        defer { cleanUp() }
        try write("main.swift")
        try write("UPPER.MD")
        let run = try run("nope.md", "main.swift", "UPPER.MD")
        #expect(run.status == 1)
        #expect(run.error.contains("no such file or folder: nope.md"))
        #expect(run.error.contains("not a Markdown file: main.swift"))
        #expect(run.requests == [request("UPPER.MD")])
    }

    @Test func aLinkInThePathFindsTheApp() throws {
        defer { cleanUp() }
        try write("a.md")
        _ = try run("a.md")
        let link = root.appending(path: "bin/runa")
        try FileManager.default.createSymbolicLink(
            at: link, withDestinationURL: root.appending(path: "Test.app/Contents/Resources/runa"))
        let process = Process()
        process.executableURL = link
        process.arguments = ["a.md"]
        process.currentDirectoryURL = work
        process.environment = ["PATH": "\(root.path)/bin:/usr/bin:/bin"]
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }
}
