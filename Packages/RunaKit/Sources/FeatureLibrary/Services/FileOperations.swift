import Foundation
import RunaCore

public enum FileOperationError: LocalizedError, Equatable {
    case invalidName
    case exists(String)

    public var errorDescription: String? {
        switch self {
        case .invalidName: String(localized: "This name cannot be used for a file.")
        case .exists(let name): String(localized: "\(name) exists already.")
        }
    }
}

/// New, rename and delete for Markdown files. Deleting means the Trash.
public enum FileOperations {
    /// The name with `.md` when the user typed no Markdown extension.
    public static func fileName(_ input: String) throws -> String {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains(":") else {
            throw FileOperationError.invalidName
        }
        return MarkdownFile.isMarkdown(name) ? name : name + ".md"
    }

    /// `name` can have folders in front (`notes/today`). Missing folders are made with the file: Runa shows a folder
    /// only if it has Markdown in it.
    public static func create(name: String, in directory: String, of root: URL) throws -> DocumentID {
        var parts = name.split(separator: "/", omittingEmptySubsequences: false).map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let file = try fileName(parts.removeLast())
        guard parts.allSatisfy({ !["", ".", "..", ".git"].contains($0.lowercased()) && !$0.contains(":") }) else {
            throw FileOperationError.invalidName
        }
        let document = DocumentID(root: root, path: join(directory, (parts + [file]).joined(separator: "/")))
        guard !FileManager.default.fileExists(atPath: document.url.path) else {
            throw FileOperationError.exists(document.name)
        }
        try FileManager.default.createDirectory(
            at: document.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: document.url, options: .withoutOverwriting)
        return document
    }

    public static func rename(_ document: DocumentID, to name: String) throws -> DocumentID {
        let directory = (document.path as NSString).deletingLastPathComponent
        let target = DocumentID(root: document.root, path: join(directory, try fileName(name)))
        guard target != document else { return document }
        // On a volume that ignores case, `readme.md` → `README.md` is the same file and allowed.
        let isCaseChange = target.path.lowercased() == document.path.lowercased()
        guard isCaseChange || !FileManager.default.fileExists(atPath: target.url.path) else {
            throw FileOperationError.exists(target.name)
        }
        try FileManager.default.moveItem(at: document.url, to: target.url)
        return target
    }

    /// Moves a file to a different folder of the same working copy.
    public static func move(_ document: DocumentID, to directory: String) throws -> DocumentID {
        let target = DocumentID(root: document.root, path: join(directory, document.name))
        guard target != document else { return document }
        guard !FileManager.default.fileExists(atPath: target.url.path) else {
            throw FileOperationError.exists(target.path)
        }
        try FileManager.default.moveItem(at: document.url, to: target.url)
        return target
    }

    public static func moveToTrash(_ document: DocumentID) throws {
        try FileManager.default.trashItem(at: document.url, resultingItemURL: nil)
    }

    private static func join(_ directory: String, _ name: String) -> String {
        directory.isEmpty ? name : directory + "/" + name
    }
}
