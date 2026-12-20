<p align="center">
  <img src="specs/design/app-icon-reference.png" alt="Runa app icon (reference)" width="160">
</p>

<h1 align="center">Runa</h1>

<p align="center"><em>Your specs, clear to read and quick to change.</em></p>

Runa is a native macOS app to **find, read, edit and commission the Markdown that steers agentic coding**: specs, `AGENTS.md`, skills and docs, across all your repositories and their worktrees, in one window, with a terminal and Claude Code built in. It is my personal tool, built around how I work, and the sibling of [Sylvra](https://github.com/mduu/sylvra) (review) and [Mina](https://github.com/mduu/mina) (tasks, knowledge and sessions). If it fits your way of working too, you're welcome to use it.

Runa is **not a notes app**, **not a Git client** and **not an IDE**. It has no vault, no plugins and no graph, and it writes nothing into a repository except the Markdown you, or Claude on your order, edit.

**Why "Runa"?** From *rune*: a written sign, cut to last. Old Norse *rún* also means *secret* or *whispered counsel*: what you write down for those who work after you. Specs are today's runes: a few signs that tell an agent what to build. Sylvra, Mina and Runa come from the same workshop.

## What it focuses on

### 1. All repositories and their worktrees, one window
- **Add repositories once** (or plain folders); they stay in the sidebar, side by side.
- **Worktrees show up by themselves**, as a level below their repository, and disappear when they are gone. Pick the one you want to read.
- **Only Markdown**: each folder shows its tree of `.md` files and the folders that hold them. Code, build output and ignored files stay out of sight.
- **Agent files included**: `AGENTS.md`, `CLAUDE.md`, `.claude/skills/…`, `.github/…` show up like any other Markdown.
- **⌘K** opens any file in any repository by a few letters of its name; full-text search covers all of them.

### 2. Reading first, editing in place
- **Live preview**: headings, lists, tables, code and links look like the finished page while the text stays plain Markdown. The syntax shows where the caret is.
- **Source mode** for the plain text, and a **read-only lock** for when you only want to read.
- **The file is the truth**: Runa never reformats Markdown. Change one word and `git diff` shows one word.
- **A native editor**, running in the app itself: no web view, no Electron.

### 3. Mermaid diagrams
- A ` ```mermaid ` block shows as the diagram, in place; its source shows when you edit it.
- Rendered offline from a renderer inside the app, in light and dark, with a zoomable view for large diagrams.

### 4. Claude built in
- **Through your own Claude Code**: Runa drives the locally installed CLI with your login and your subscription. No API key, no account in Runa.
- **Writing tools** on a selection or a document: rephrase, shorten, make it clearer, fix spelling, translate. The result is a proposal you accept or dismiss.
- **A chat to place orders**: "write the spec for the export feature", "bring the roadmap in line with the architecture". Claude works in the repository's Markdown; what it changed shows as changes you review and commit.
- **Always marked**: what Claude wrote carries the AI accent until you accept it.

### 5. A terminal at hand
- A terminal panel at the bottom, opened in the repository or worktree you are in, with tabs. For a quick command, or for Claude Code itself on a bigger task.
- One click continues in your own terminal app.

### 6. The right place for a change
- **Worktree or current branch**: when a change starts, Runa works out where it belongs: in the worktree you are in, directly on the current branch, or in a fresh worktree of its own. When it is not clear, it asks.
- **Worktrees clean up after themselves**: the ones Runa made go away once their work is merged or dropped. Never one with work that is not safe elsewhere.

### 7. Safe next to a working agent
- **Changes on disk show at once**: when an agent rewrites the file you are reading, you see the new text.
- **Nothing gets lost**: if you and the agent changed the same file, Runa keeps both versions and lets you choose.
- **No trace in your repositories**: no config folder, no index, no leftover files.

### 8. Just enough git
- **See what changed**: changed and new files are marked in the tree; each repository shows its branch and what is ahead or behind.
- **Commit** the files you picked, with a message (Claude can draft it). Other changes in the working copy (an agent's code) are left alone.
- **Pull with rebase** and **push**, each on a click. Nothing happens automatically.

## Principles

- **Reading first.** Most of the time you read; editing is one click into the text.
- **The file is the truth.** Plain Markdown on disk, untouched where you did not edit.
- **One window, few concepts.** Folders, files, a document.
- **Leave no trace.** Runa keeps its own data in its own folder, never in yours.
- **Claude proposes, you decide.** AI text is marked; nothing is committed or pushed by an agent.
- **Git only on a click.** No automatic commit, pull, push or fetch. The one thing Runa does by itself is tidy up its own worktrees.
- **Fast and light.** Native, instant, and easy on memory and battery.

## Status and install

Runa is at the concept stage (December 2026): the specs are written, the app is being built milestone by milestone ([roadmap](specs/roadmap.md)). There is no release yet.

**Requirements (planned):** a Mac with Apple silicon and macOS 27 or later, [Git](https://git-scm.com) for the git features, and for Claude [Claude Code](https://docs.claude.com/en/docs/claude-code), installed and logged in.

## Design

The design lives in [`specs/`](specs/):

- [Project idea](specs/projectidea.md): vision, core features and non-goals.
- [Architecture](specs/architecture.md): modules, the editor, diagrams, worktrees, git, Claude, the terminal, CI and release.
- [UX](specs/ux.md): layout, interactions, colour system, keyboard.
- [Roadmap](specs/roadmap.md) and [backlog](specs/backlog.md).

## Contributing

Agents and humans follow [AGENTS.md](AGENTS.md).

## License

MIT, as Sylvra and Mina (the `LICENSE` file comes with the project skeleton).

## Acknowledgements

The editor is planned on top of [swift-markdown-engine](https://github.com/nodes-app/swift-markdown-engine); diagrams are drawn by [Mermaid](https://mermaid.js.org); the terminal is [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), as in Sylvra.
