<p align="center">
  <img src="specs/design/app-icon-reference.png" alt="Runa app icon" width="128">
</p>

# Runa

Runa is a native macOS app to find, read and edit the Markdown files in your git repositories: specs, `AGENTS.md`, skills and docs. One window shows all repositories and their worktrees.

I build it for my own work with coding agents. It is related to [Sylvra](https://github.com/mduu/sylvra) (code review) and [Mina](https://github.com/mduu/mina) (tasks and sessions).

## Status

Version 0.2 is an early version. There is no release on GitHub, so you must build it yourself.

| Function | 0.2 |
|---|---|
| Repositories, worktrees and folders in the sidebar, only Markdown files | yes |
| Live preview, source mode, read-only lock, autosave | yes |
| Mermaid diagrams in the document, offline | yes |
| Open a file by name (⌘K), search in all files, outline | yes |
| Git: status, commit of selected files, pull with rebase, push | yes |
| Terminal panel, start of Claude Code in a worktree | yes |
| Default app for `.md`: a file outside your folders opens in a simple window, with Claude and a terminal | yes |
| Changes since the last commit, and the history of a file | yes |
| Claude in the app: rewrite text, ask questions, change files | yes |
| Creation and automatic removal of worktrees | yes |
| Update from GitHub, after a click | yes |

The [roadmap](specs/roadmap.md) shows the next steps.

## Rules that Runa follows

- Runa does not reformat Markdown. If you change one word, `git diff` shows one word.
- Runa writes only the Markdown files that you edit or create. Its own data is in `~/Library/Application Support/Runa`.
- If a file changes on disk while you edit it, Runa keeps both versions and asks you.
- Git actions start only when you click. Runa does not fetch, pull, commit or push by itself.

Runa is not a notes app, not a full git client and not an IDE.

## Build

You need a Mac with Apple silicon, macOS 27, Xcode 27 and git.

```bash
scripts/install.sh   # builds Runa and copies it to /Applications
scripts/test.sh      # runs the tests and builds the app
```

## Documents

- [Project idea](specs/projectidea.md), [architecture](specs/architecture.md), [UX](specs/ux.md), [roadmap](specs/roadmap.md), [backlog](specs/backlog.md)
- [AGENTS.md](AGENTS.md): rules for people and agents who change the code

## License

[MIT](LICENSE). Runa uses [swift-markdown-engine](https://github.com/nodes-app/swift-markdown-engine) (Apache 2.0, a patched copy), [Mermaid](https://mermaid.js.org) (MIT), [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) (MIT) and [highlight.js](https://highlightjs.org) (BSD-3-Clause).
