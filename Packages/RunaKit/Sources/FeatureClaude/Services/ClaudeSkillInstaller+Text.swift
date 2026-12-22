import Foundation

extension ClaudeSkillInstaller {
    // swiftlint:disable function_body_length
    /// The skill: when to show something in Runa, and each argument of the `runa` command. It is one Markdown
    /// document. The description has German examples, so that Claude Code also finds the skill for a German request.
    public static func skill(command path: String) -> String {
        let command = shellQuoted(path)
        return """
            ---
            name: \(skillName)
            description: Show a Markdown file or a folder to the user in Runa, the user's Markdown app for code \
            repositories — at a line or a heading if needed. Use when the user asks to see, show or open something in \
            Runa ("zeig mir das in Runa", "öffne die Spec in Runa", "show me this in Runa"), or after you changed a \
            Markdown file and the user wants to look at the result in Runa.
            ---

            # Show something in Runa

            Runa is a macOS app for the Markdown in code repositories. Its command `runa` shows a folder or a Markdown \
            file in the app. The command only shows: it does not edit, commit or start Claude.

            ## The command

            Use the full path. The user does not need a link in the `PATH`.

            ```bash
            \(command) <argument>…
            ```

            If this file does not exist, Runa moved or is not installed. Tell the user to open Runa and to update the \
            skill there: Settings → Claude → Use from Claude Code. Do not use a different app.

            ## Arguments

            | Argument | What Runa does |
            |---|---|
            | (none) | Starts Runa, or brings it to the front. |
            | `<folder>` | Adds the folder to Runa's list of folders, for example `.` for the repository. For a new \
            folder, Runa asks the user first. Tell the user to answer the question in Runa. |
            | `<file>` | Opens the Markdown file. |
            | `<file>:<line>` | Opens the file and goes to this line. Lines start at 1. |
            | `<file>#<anchor>` | Opens the file and goes to the heading with this anchor. |
            | `-h`, `--help` | Prints the usage and opens nothing. |

            - You can give more than one argument. Runa opens each of them.
            - Paths can be relative to the current folder or absolute.
            - Put each argument in quotes. This is necessary for spaces and for `#`.
            - The anchor is the heading as GitHub writes it in a link: lowercase, spaces as `-`, no punctuation. \
            `## What only Runa does` has the anchor `what-only-runa-does`.
            - The command prints `runa: no such file or folder: …` and exits with 1 if a path does not exist.

            ## How to use it

            1. Runa shows only Markdown files (`.md`, `.markdown`) and folders. For a different file, tell the user \
            that Runa cannot show it.
            2. To show a specific place, find the line first (`grep -n`), then use `<file>:<line>`. Prefer the line to \
            the anchor: the line is exact.
            3. To show a change that you made, use the first line that you changed.
            4. Open each file one time. Do not open more files than the user asked for.
            5. Tell the user in one short sentence what Runa shows now.

            ## Examples

            ```bash
            runa=\(command)

            "$runa" "specs/ux.md"                      # the file
            "$runa" "specs/ux.md:120"                  # the file at line 120
            "$runa" "README.md#from-the-command-line"  # the file at a heading
            "$runa" "."                                # the repository as a folder in Runa
            ```

            """
    }
    // swiftlint:enable function_body_length

    /// The path as one word of a shell command: Runa.app can lie in a folder with each character in its name.
    static func shellQuoted(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
