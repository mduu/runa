<p align="center">
  <img src="specs/design/app-icon-reference.png" alt="Runa app icon" width="128">
</p>

# Runa

Runa is a native macOS app to find, read and edit the Markdown files in your git repositories: specs, `AGENTS.md`, skills and docs. One window shows all repositories and their worktrees.

I build it for my own work with coding agents. It is related to [Sylvra](https://github.com/mduu/sylvra) (code review) and [Mina](https://github.com/mduu/mina) (tasks and sessions).

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/app-dark.jpg">
    <img src="assets/readme/app-light.jpg" alt="The main window: repositories and worktrees, a spec with a diagram, the chat with Claude" width="100%">
  </picture>
</p>

Version 0.2 is an early version. There is no release on GitHub, so you must [build it yourself](#build). The pictures show an invented project.

## See what changed

⌥⌘D shows the document with everything since the last commit. New passages are green and removed ones are red. In a changed passage, you see the old and the new words. The history lists the commits of the file. A click shows what a commit changed.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/changes-dark.jpg">
    <img src="assets/readme/changes-light.jpg" alt="Changes since the last commit, down to the word and the table cell, beside the history of the file" width="95%">
  </picture>
</p>

## Work with Claude

Runa uses your own [Claude Code](https://docs.claude.com/en/docs/claude-code) with its login. It needs no API key.

- **Ask**: Claude reads the repository and answers. It changes nothing.
- **Change**: Claude edits Markdown files, and runs no commands. A bar marks each changed line. You can undo the change as a whole.
- A change can go to a new worktree, so your branch stays as it is.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/claude-dark.jpg">
    <img src="assets/readme/claude-light.jpg" alt="A file that Claude changed, with a bar beside the changed lines, and the chat" width="95%">
  </picture>
</p>

⌘J writes a new version of the selected text. You see it as a proposal before it goes into the document.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/rewrite-dark.jpg">
    <img src="assets/readme/rewrite-light.jpg" alt="The field to rewrite text: rephrase, shorter, clearer, spelling, translate" width="70%">
  </picture>
</p>

## Read it as a page, edit it in place

The live preview shows the finished page. Click into the text to edit it. The source mode shows the plain Markdown.

Common HTML shows as a page too: centred text, images, links and tables. Runa loads no images from the web.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/html-dark.jpg">
    <img src="assets/readme/html-light.jpg" alt="A README with a picture, centred links and an HTML table" width="75%">
  </picture>
</p>

Runa draws Mermaid diagrams in the document, offline.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/diagram-dark.jpg">
    <img src="assets/readme/diagram-light.jpg" alt="A flowchart in the document" width="80%">
  </picture>
</p>

## All repositories and worktrees in one window

The sidebar shows only Markdown files. Runa can make a worktree for a change, and offers to remove it after the work is merged and pushed. You can compare a file with the same file in a different worktree. *Copy Changes to main* takes the changes of a worktree to your main working copy, without a commit. If `main` takes changes only through pull requests, Runa offers a worktree before your first change.

⌘K opens a file or runs a command. ⇧⌘F searches in all folders.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/worktrees-dark.jpg">
    <img src="assets/readme/worktrees-light.jpg" alt="The sidebar with a repository and two worktrees" width="32%">
  </picture>
  &nbsp;
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/open-dark.jpg">
    <img src="assets/readme/open-light.jpg" alt="The palette to open a file or run a command" width="55%">
  </picture>
</p>

## Git and a terminal, where you need them

- Commit the files that you select, pull with rebase, and push. Each action starts with a click.
- The terminal starts in the current worktree. ⌘-click a path to open the file at its line.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/terminal-dark.jpg">
    <img src="assets/readme/terminal-light.jpg" alt="The terminal with paths to Markdown files" width="80%">
  </picture>
</p>

## Also for a single file

Runa can be the default app for `.md` files. A file outside your folders opens in a simple window, with Claude and a terminal at the place of the file.

## Rules that Runa follows

- Runa does not reformat Markdown. If you change one word, `git diff` shows one word.
- Runa writes only the Markdown files that you edit or create, or that you let Claude change. Its own data is in `~/Library/Application Support/Runa`.
- If a file changes on disk while you edit it, Runa keeps both versions and asks you.
- Runa does not fetch, pull, commit or push by itself.

Runa is not a notes app, not a full git client and not an IDE.

## Build

You need a Mac with Apple silicon, macOS 27, Xcode 27 and git. Claude Code is optional.

```bash
scripts/install.sh   # builds Runa and copies it to /Applications
scripts/test.sh      # runs the tests and builds the app
```

## Documents

- [Project idea](specs/projectidea.md), [architecture](specs/architecture.md), [UX](specs/ux.md), [roadmap](specs/roadmap.md), [backlog](specs/backlog.md)
- [AGENTS.md](AGENTS.md): rules for people and agents who change the code

## License

[MIT](LICENSE). Runa uses [swift-markdown-engine](https://github.com/werk-42/swift-markdown-engine) (Apache 2.0, a patched copy), [Mermaid](https://mermaid.js.org) (MIT), [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) (MIT) and [highlight.js](https://highlightjs.org) (BSD-3-Clause).
