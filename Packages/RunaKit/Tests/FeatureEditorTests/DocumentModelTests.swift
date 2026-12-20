import Foundation
import Platform
import RunaCore
import Testing

@testable import FeatureEditor

/// Product rule 3: never lose text.
@MainActor
struct DocumentModelTests {
    private let root: URL
    private let a: DocumentID
    private let b: DocumentID

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "runa-doc-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        a = DocumentID(root: root, path: "a.md")
        b = DocumentID(root: root, path: "b.md")
        try Data("one\r\ntwo  \r\n".utf8).write(to: a.url)
        try Data("b\n".utf8).write(to: b.url)
    }

    private func disk(_ id: DocumentID) throws -> String {
        String(decoding: try Data(contentsOf: id.url), as: UTF8.self)
    }

    @Test func savesOnlyTheChangeAndLeavesNoOtherFile() async throws {
        let model = DocumentModel(autosaveDelay: .milliseconds(20))
        await model.open(a)
        model.edit("one\nthree  \n", of: a)
        for _ in 0..<100 where model.isDirty { try await Task.sleep(for: .milliseconds(20)) }
        #expect(try disk(a) == "one\r\nthree  \r\n")
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).sorted() == ["a.md", "b.md"])
    }

    @Test func keepsPermissionsAndSymbolicLinks() async throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: a.url.path)
        let link = DocumentID(root: root, path: "link.md")
        try FileManager.default.createSymbolicLink(atPath: link.url.path, withDestinationPath: "a.md")
        let model = DocumentModel()
        await model.open(link)
        model.edit("linked\n", of: link)
        await model.save()
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.url.path) == "a.md")
        #expect(try disk(a) == "linked\r\n")
        let mode = try FileManager.default.attributesOfItem(atPath: a.url.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
    }

    @Test func switchingSavesFirst() async throws {
        let model = DocumentModel(autosaveDelay: .seconds(60))
        await model.open(a)
        model.edit("edited\n", of: a)
        await model.open(b)
        #expect(try disk(a) == "edited\r\n")
        #expect(model.text == "b\n")
        // A late report of the old editor must not land in the new document.
        model.edit("late", of: a)
        #expect(model.text == "b\n")
    }

    @Test func aChangeOnDiskShowsWhenNothingIsUnsaved() async throws {
        let model = DocumentModel()
        await model.open(b)
        try Data("agent\n".utf8).write(to: b.url)
        await model.checkDisk()
        #expect(model.text == "agent\n")
        #expect(model.banner == nil)
    }

    @Test func aConflictKeepsBothAndWaits() async throws {
        let model = DocumentModel(autosaveDelay: .seconds(60))
        await model.open(b)
        model.edit("mine\n", of: b)
        try Data("theirs\n".utf8).write(to: b.url)
        // Even without a file event, saving must notice it.
        await model.save()
        #expect(model.banner == .changedOnDisk)
        #expect(try disk(b) == "theirs\n")
        #expect(model.text == "mine\n")

        // Another document in between loses nothing.
        await model.open(a)
        #expect(model.unsavedDocuments == [b])
        await model.open(b)
        #expect(model.text == "mine\n")
        #expect(model.banner == .changedOnDisk)

        await model.takeTheirs()
        #expect(model.text == "theirs\n")
        model.restoreMine()
        await model.save()
        #expect(try disk(b) == "mine\n")
    }

    @Test func myTextSurvivesTypingChangesAndOtherDocuments() async throws {
        let model = DocumentModel(autosaveDelay: .seconds(60))
        await model.open(b)
        model.edit("mine\n", of: b)
        try Data("theirs\n".utf8).write(to: b.url)
        await model.checkDisk()
        await model.takeTheirs()
        model.edit("theirs!\n", of: b)
        await model.save()
        try Data("theirs 2\n".utf8).write(to: b.url)
        await model.checkDisk()
        await model.open(a)
        await model.open(b)
        #expect(model.banner == .tookTheirs)
        model.restoreMine()
        #expect(model.text == "mine\n")
        model.restoreMine()
        #expect(model.text == "theirs 2\n")
        model.dismissBanner()
        #expect(model.banner == nil)
    }

    @Test func aKeyPressedDuringAReloadIsAConflict() async throws {
        try Data("---\nd: old\n---\nText\n".utf8).write(to: b.url)
        let model = DocumentModel(autosaveDelay: .seconds(60))
        await model.open(b)
        try Data("---\nd: new\n---\nText by an agent\n".utf8).write(to: b.url)
        await model.checkDisk()
        // The engine reports the key one turn late, with the text from before.
        model.editBody("Textx\n", of: b)
        #expect(model.banner == .changedOnDisk)
        #expect(model.text == "---\nd: old\n---\nTextx\n")
        await model.flush()
        #expect(try disk(b) == "---\nd: new\n---\nText by an agent\n")
    }

    @Test func keepMineWritesTheBuffer() async throws {
        let model = DocumentModel(autosaveDelay: .seconds(60))
        await model.open(b)
        model.edit("mine\n", of: b)
        try Data("theirs\n".utf8).write(to: b.url)
        await model.checkDisk()
        #expect(model.banner == .changedOnDisk)
        await model.keepMine()
        #expect(try disk(b) == "mine\n")
        #expect(!model.isDirty)
    }

    @Test func aDeletedFileStaysOnScreenAndComesBackOnAClick() async throws {
        let model = DocumentModel(autosaveDelay: .seconds(60))
        await model.open(b)
        model.edit("mine\n", of: b)
        try FileManager.default.removeItem(at: b.url)
        await model.save()
        #expect(model.banner == .deletedOnDisk)
        #expect(!FileManager.default.fileExists(atPath: b.url.path))
        await model.saveAgain()
        #expect(try disk(b) == "mine\n")
        #expect(model.banner == nil)
    }

    @Test func otherEncodingsOpenReadOnly() async throws {
        let bytes = Data([0x41, 0xE9, 0x0A])
        try bytes.write(to: b.url)
        let model = DocumentModel()
        await model.open(b)
        model.edit("x", of: b)
        await model.flush()
        #expect(model.isReadOnly)
        #expect(try Data(contentsOf: b.url) == bytes)
    }
}
