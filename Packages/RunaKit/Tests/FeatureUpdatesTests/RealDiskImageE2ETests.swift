import Foundation
import Platform
import Testing

@testable import FeatureUpdates

/// Opt-in: the real installer on a real notarized disk image, e.g.
/// `RUNA_E2E_DMG=.build/release/Runa-0.1.3.dmg swift test --filter RealDiskImage` (codesign, spctl, hdiutil).
struct RealDiskImageE2ETests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["RUNA_E2E_DMG"] != nil))
    func preparesTheRealDiskImage() async throws {
        let dmg = URL(filePath: try #require(ProcessInfo.processInfo.environment["RUNA_E2E_DMG"]))
        let folder = FileManager.default.temporaryDirectory.appending(path: "e2e-\(UUID().uuidString)/Applications")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let installer = SystemUpdateInstaller(appURL: folder.appending(path: "Runa.app"))
        let staged = try await installer.prepare(diskImage: dmg)
        #expect(FileManager.default.fileExists(atPath: staged.appending(path: "Contents/MacOS/Runa").path))

        // The swap as after a restart, with an old app in place and without opening the new one.
        let target = folder.appending(path: "Runa.app")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let result = try await SystemProcessRunner().run(
            URL(filePath: "/bin/sh"),
            arguments: [
                "-c", "open() { :; }\n" + SystemUpdateInstaller.swapScript, "runa-update", "99999999", staged.path,
                target.path,
            ], workingDirectory: nil, environment: [:])
        #expect(result.exitCode == 0)
        let check = try await SystemProcessRunner().run(
            URL(filePath: "/usr/sbin/spctl"), arguments: ["--assess", "--type", "execute", target.path],
            workingDirectory: nil, environment: [:])
        #expect(check.exitCode == 0)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["Runa.app"])
        try? FileManager.default.removeItem(at: folder.deletingLastPathComponent())
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["RUNA_E2E_DMG"] != nil))
    func refusesAnUnsignedDiskImage() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "e2e-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: folder.appending(path: "Applications/content"), withIntermediateDirectories: true)
        let dmg = folder.appending(path: "fake.dmg")
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/hdiutil")
        process.arguments = [
            "create", "-quiet", "-srcfolder", folder.appending(path: "Applications").path, "-format", "UDZO", dmg.path,
        ]
        try process.run()
        process.waitUntilExit()
        let installer = SystemUpdateInstaller(appURL: folder.appending(path: "Applications/Runa.app"))
        do {
            _ = try await installer.prepare(diskImage: dmg)
            Issue.record("an unsigned disk image was accepted")
        } catch let error as UpdateError {
            guard case .notTrusted = error else { Issue.record("wrong error \(error)"); return }
        }
    }
}
