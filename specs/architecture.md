# Runa — Architecture

Status: **living document**. Version 0.1 is built. [`roadmap.md`](roadmap.md) shows which parts exist. The other parts are planned. Product scope: [`projectidea.md`](projectidea.md); layout and interactions: [`ux.md`](ux.md).

## 1. Overview

Runa is a native macOS app (Swift, SwiftUI, AppKit for the text). There is **no backend**. The app reads and writes Markdown files in folders the user chose, and nothing else in those folders. Claude is the user's own Claude Code CLI, started as a process.

```mermaid
flowchart TB
    subgraph App["Runa.app (one process)"]
        UI["Screens and views"] --> Slices["Feature slices"]
        Slices --> Editor["Editor: AppKit text view on TextKit 2"]
        Slices --> Platform["Platform: files, FSEvents, ProcessRunner"]
    end
    Platform -- "argument arrays" --> Git["git CLI (helper process)"]
    Slices -- "prompt, tool limits" --> Claude["Claude Code CLI (user's login)"]
    Slices -- "PTY" --> Shell["Shell in the terminal panel"]
    Claude -- "edits Markdown" --> Disk
    Slices -- "diagram source" --> Web["Hidden WKWebView with bundled mermaid.js (WebKit process)"]
    Web -- "image" --> Slices
    Platform <--> Disk[("Markdown files in the user's folders")]
    Agents["Coding agents, editors, git"] <--> Disk
```

**The editor runs in the app's own process.** What leaves it: git (the user's git, started as a process), the drawing of diagrams (WebKit always renders in a process of its own), Claude Code (the user's CLI) and the shells of the terminal panel. A web view is never part of reading or editing text.

## 2. Platform and tooling

| Topic | Decision |
|---|---|
| Language | Swift 6, strict concurrency checking enabled |
| UI | SwiftUI first; AppKit (`NSViewRepresentable`) for the editor and other performance-critical text |
| Minimum OS | Latest major macOS release, Apple silicon |
| State | Observation (`@Observable`), no Combine in new code |
| Concurrency | `async/await`, actors for shared mutable state |
| Project layout | Xcode project with the app target (composition root) + local Swift package `RunaKit` with one target per slice |
| Tests | Swift Testing (`import Testing`); XCTest only for UI tests |
| Lint / format | SwiftLint (rules) + `swift format` (formatting), see §16 |
| Dependencies | Minimal. Planned: [swift-markdown-engine](https://github.com/nodes-app/swift-markdown-engine) (editor, §6.3) a bundled copy of [Mermaid](https://mermaid.js.org) (a resource, not a package, §7) and [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) for the terminal (pinned as in Sylvra, §12). Everything else needs a reason. |

## 3. Code organization: feature slices

Code is organized **by topic (feature)**, as in Sylvra and Mina: inspired by vertical slice architecture, not a strict 1:1 implementation.

```
runa/
├── Runa.xcodeproj
├── App/                        # App target: @main, scenes, composition root, routing, settings window
├── Packages/RunaKit/
│   ├── Package.swift
│   ├── Sources/
│   │   ├── RunaCore/          # Domain models + protocols shared across slices (no UI, no I/O)
│   │   ├── Platform/           # Infrastructure: ProcessRunner, GitRunner, FileSystem, FileWatcher (FSEvents),
│   │   │                       # Persistence, Logging
│   │   ├── DesignSystem/       # Colour tokens, typography, animations, shared components
│   │   ├── FeatureLibrary/     # Folders, the tree of Markdown files, file operations
│   │   ├── FeatureEditor/      # Documents (load, save, changes on disk), live preview, source mode, outline, links
│   │   ├── FeatureDiagrams/    # Mermaid: renderer, cache, zoom view
│   │   ├── FeatureSearch/      # ⌘K (files and commands), full-text search
│   │   ├── FeatureGit/         # Status, commit, pull with rebase, push
│   │   ├── FeatureWorktrees/   # Worktrees of a repository: discovery, the current one, where a change goes,
│   │   │                       # creating and cleaning up
│   │   ├── FeatureClaude/      # Claude Code provider, writing tools, chat and orders, usage
│   │   ├── FeatureTerminal/    # Terminal panel: PTY sessions in tabs (SwiftTerm)
│   │   └── FeatureUpdates/     # Self-update from GitHub Releases (as in Sylvra)
│   └── Tests/                  # One test target per slice and shared module
├── scripts/                    # lint, format, test, screenshot, release
├── .github/workflows/          # PR validation (§16)
├── specs/
└── AGENTS.md
```

### 3.1 Inside a slice

```
FeatureLibrary/
├── Screens/      # LibraryScreen — container: owns its model, loading, side effects
├── Views/        # FolderRow, FileRow, StatusBadge … — pure, presentational
├── ViewModels/   # LibraryScreenModel (@Observable, @MainActor)
├── Domain/       # Slice-specific models and logic
├── Services/     # Use cases
└── Adapters/     # Slice-specific infrastructure (if any)
```

### 3.2 Dependency rules

- Slices **do not import each other**. Composition happens in the `App` target or via protocols in `RunaCore`.
- `RunaCore` depends on nothing. `Platform` and `DesignSystem` depend only on `RunaCore`.
- What two slices share goes through `RunaCore`: the editor asks for a diagram through `DiagramRendering` (implemented by `FeatureDiagrams`), the tree gets its badges through `RepositoryStatusProviding` (implemented by `FeatureGit`). Claude is reached only through `AgentProvider` (implemented by `FeatureClaude`), and the place of a change through `ChangeTargetResolving` (implemented by `FeatureWorktrees`). The `App` target wires them.
- **The editor engine is used in one place only**: `FeatureEditor/Adapters`. No other code imports it (§6.3).
- The Swift package enforces these rules at compile time; there is no separate architecture test.

### 3.3 View layer

| Suffix | Role |
|---|---|
| `*Screen` | Top-level destination; **container**: owns its `*ScreenModel`, triggers loading and side effects. |
| `*Panel`, `*Inspector`, `*Sheet` | Containers for a region of a screen; may own state and side effects. |
| `*View`, `*Row`, `*Cell`, `*Badge` | **Pure**: data in, closures out. No services, no side-effecting `Task {}`, no service lookups from the environment. |
| `*ScreenModel` / `*Model` | `@Observable @MainActor` view model. |

Every presentational view has a SwiftUI preview with fixture data.

## 4. Domain model (core)

| Type | Meaning |
|---|---|
| `LibraryFolder` | What the user added: id, URL, display name. Either a plain folder or a git repository (identified by its common git directory). |
| `Worktree` | One working copy of a repository: path, branch or detached head, main or linked, made by Runa or not. A plain folder has exactly one pseudo worktree: itself. |
| `FileNode` | A node of a folder's tree: a directory or a Markdown file, with its path relative to the folder. |
| `DocumentID` | Folder id + worktree + relative path. |
| `GitFileState` | `modified`, `added`, `untracked`, `deleted`, `renamed`, `conflicted`. |
| `RepositoryStatus` | Branch, upstream, ahead/behind (as of the last fetch), operation in progress (rebase, merge), state per file. |
| `DiagramRequest` / `RenderedDiagram` | Diagram source, kind (`mermaid`) and appearance in; a vector image and its size out. |
| `ChangeOrigin` / `ChangeTarget` | Who starts a change (typing, writing tool, order) and where it goes (`here`, `newWorktree`, `ask(reason)`), §10.3. |
| `Proposal` | Text Claude suggests for a range of a document, not yet in the file. |

## 5. Library: files and watching (`FeatureLibrary`, `Platform`)

- **Folders** are stored with their path and a bookmark, so a renamed or moved folder is found again. A folder inside a git repository stands for the whole repository: its worktrees are found by git (§10), not stored. Runa is not sandboxed; no security-scoped bookmarks are needed.
- **Listing files.** In a git repository the tree comes from git itself, so every ignore rule (also the user's global ones) is honoured without a parser of our own:
  `git ls-files -z --cached --others --exclude-standard -- ':(icase)*.md' ':(icase)*.markdown'` (tracked files that no longer exist are dropped). In a plain folder Runa walks the directory and skips `.git`.
- **Per worktree.** Listing, status and watching happen per worktree, and only for worktrees that are current or expanded in the sidebar; the others cost nothing.
- **Watching.** One FSEvents stream per watched worktree (file events, coalesced). An event leads, debounced, to a new listing, a new git status, and a note to the open document if its file is concerned. No polling. Events caused by Runa's own save are recognised (content hash) and ignored.
- **File operations** (new, rename, move, Trash) go through `Platform/FileSystem`. Deleting always means the Trash. A rename or move of a tracked file is a plain file operation; git sees it as a rename by itself.
- **No index in the repository.** A snapshot of the last listing per folder is kept in Runa's own folder (§14) so the tree is on screen at once after launch, then refreshed.

## 6. Documents and the editor (`FeatureEditor`)

### 6.1 Document

A document is the text of one file plus what is needed to write it back unchanged:

- **Encoding** UTF-8; a byte order mark is kept if the file had one. A file that is not valid UTF-8 opens read-only with a note.
- **Line endings** stay as found; a typed line break uses the file's line ending.
- **The final newline** and **trailing whitespace** stay as found. Runa adds and strips nothing.
- The buffer is the Markdown itself. There is no model that the Markdown is generated from, so there is nothing that could reformat it.

**Round trip rule:** load then save without an edit writes the same bytes. An edit changes only the characters the user changed. This is tested on every Markdown file of this repository and on fixtures (CRLF, no final newline, trailing spaces, tabs, byte order mark, frontmatter, tables, nested lists, Mermaid, raw HTML).

### 6.2 Saving

- Autosave: about a second after the last change, when another document is selected, when the app loses focus, before every git action, and on ⌘S at once.
- Writes are **atomic** (write beside, then replace), so an agent never reads half a file. The temporary file never lies inside the user's folder.
- File permissions and extended attributes are kept.

### 6.3 Editor engine

The live preview is an AppKit text view on TextKit 2 that styles Markdown in place. Requirements, whatever the engine:

1. In-process, native text view; no web view.
2. The text storage holds the plain Markdown (round trip rule, §6.1).
3. Syntax steps back away from the caret and shows at the caret.
4. Tables, code blocks with highlighting, task lists, links, images, block quotes.
5. Read-only mode, find, a callback for link clicks, a hook for the context menu.
6. Colours and fonts from `DesignSystem`.
7. Fluid typing in large specs (§18).

**Planned engine: [swift-markdown-engine](https://github.com/nodes-app/swift-markdown-engine)** (`MarkdownEngine`, Apache 2.0, macOS 14+, no dependencies of its own; latest release 0.16.0 when this was written). Checked in its source:

- AppKit + TextKit 2, bridged to SwiftUI (`NativeTextViewWrapper(text:)`), with `isEditable`, find, `onLinkClick`, `onBuildContextMenu`, a reading column (`readingWidth`) and theming (`MarkdownEditorTheme`).
- Markers are never removed from the text storage; inactive ones are drawn tiny. That is requirement 2 by design.
- GFM tables, task checkboxes, code blocks; highlighting through the optional product `MarkdownEngineCodeBlocks` (a bundled highlight.js run in JavaScriptCore, in-process; BSD-3-Clause, to be listed in the acknowledgements).
- Images through an `EmbeddedImageProvider`: for `![alt](url)` the engine hands over the URL, Runa resolves it against the document's folder.
- Its service callbacks are **synchronous**; slow work has to be cached by the embedder and invalidated through the provider's `fingerprint()`. This shapes §7.
- It is **pre-1.0**: the API may change between minor versions. Pin an exact version.
- Not found in it: Mermaid, YAML frontmatter, raw HTML. Runa adds all three. See §6.5 and §7.

Runa uses a **patched copy** of version 0.16.0 (`Packages/swift-markdown-engine`, patches in `RUNA-PATCHES.md`), because the engine changes typed and pasted text and has no setting for it.

The engine is wrapped by **one adapter** (`FeatureEditor/Adapters`). The rest of Runa talks to a small protocol of its own (text binding, mode, read-only, scroll and caret position, callbacks), so the engine can be replaced.

**Fallback** if the engine fails the checks of milestone M1: an editor of our own on the basis of Mina's `MarkdownStyler` and `MarkdownTextView` (`DesignSystem/Markdown`), which styles Markdown in an `NSTextView` and dims the syntax instead of hiding it. Never a web-based editor.

### 6.4 Modes

- **Live preview**: the engine, editable.
- **Source**: a plain `NSTextView`, monospaced, with light syntax colouring (a line-based styler as in Mina). No engine involved.
- **Read-only**: live preview with editing off.

Mode, scroll position and caret are kept per document while the app runs; the mode a document opens in is a setting.

### 6.5 Links and images

- A link click goes to Runa's router: a relative or absolute path to a Markdown file in one of the folders opens there (with `#heading` if given); `http`, `https` and `mailto` open in the default app; every other scheme is not opened, only shown.
- Images are loaded from local files inside the folders only. Remote images are not fetched in V1.
- **Raw HTML** is drawn without a web view. The engine finds the blocks and gives their source to `HTMLRenderer`. `HTMLFragment` reads a fixed list of tags, and the text system draws them as one image, like a table. The source shows while the caret is in the block. A block with any other tag (`script`, `iframe`, `form`, `video`) shows as its source. Comments always show, in a quiet colour, because an agent reads them too.
- **Tags in running text** (`<kbd>`, `<b>`, `<sub>`, `<a href>` and others) hide like the marks of Markdown.

### 6.6 Changes on disk

| Buffer | On disk | Runa does |
|---|---|---|
| saved | file changed | Loads the new text, keeps scroll position and caret as well as possible, marks briefly what changed. |
| unsaved edits | file changed | Keeps the buffer, stops autosave for this document, shows a banner: *Show Changes* (buffer against disk), *Keep Mine* (writes the buffer), *Take Theirs* (loads the file; the buffer's text stays reachable with undo). |
| any | file deleted or moved | Keeps the text on screen, banner with *Save Again* and *Close*. |

Since Runa saves about a second after typing stops, the second row is rare. It must still never lose text.

### 6.7 Outline

The headings of the open document, from a small scanner of our own over the text (fenced code is skipped). Independent of the engine.

### 6.8 A file outside the folders

A file that does not lie in one of the user's folders opens in a window of its own (`FileWindowModel` in `App/`).

- **Who opens what**: first Runa compares the path with the folders. Only if the file lies below a `.git`, Runa also reads the worktrees, because they lie outside their repository. All other files open at once, without any git call.
- **Light**: if the user opens only such a file, the main window does not open and the library does not load.
- **Watching**: file events for this one file, not for its folder. The folder can be the home folder.
- **Own models** for the document, the terminal and the proposals. The chat store and the diagram renderer are shared.
- **Closing** saves first. If the text cannot be saved (§6.6), the window comes back with its banner. An order that runs for the file stops, and its terminal tabs end.
- **More than one editor**: each document has its own names for the engine's notifications (`EditorLink`), so a command never reaches the editor of another window.

### 6.9 The `runa` command

Other programs show a folder or a file in Runa with the command `runa` (`App/CommandLine/runa`, in the bundle at `Contents/Resources/runa`).

- **A shell script**, no second program: it makes the path absolute and opens `runa://open?path=…&line=…&heading=…` with the app that contains it. Runa needs no server and no open port for this.
- **`OpenRequest`** (`RunaCore`) reads this URL and file URLs. Finder, the command and a path in the terminal (§12) then go the same way (`AppModel.open`).
- **What the command can do**: `runa <folder>` adds the folder, `runa <file>` opens the file, `<file>:<line>` and `<file>#<anchor>` go to a line or a heading. It can do nothing else. For a path that does not exist or a file that is not Markdown, it prints an error and exits with 1.
- **A new folder needs the user's yes.** For a folder from a `runa://` URL that is not in the library, Runa shows the path and asks first: Runa keeps a folder and starts git in it. A folder from Finder needs no question. A folder in a repository stands for the repository. Runa finds the nearest `.git` upward without a git call. For a linked worktree, Runa reads the main worktree from the `.git` file, because Runa adds the main worktree. The question shows the folder that Runa adds. Runa asks only if this folder is not known (`FolderToAdd` in `RunaCore`). The question does not stop Runa's other work, and Runa asks one question at a time.
- **The skill `runa-show`** (`ClaudeSkillInstaller` in `FeatureClaude`) tells a Claude Code session in each repository how to use the command, with each argument. Runa writes `~/.claude/skills/runa-show/SKILL.md` only when the user installs or updates the skill in the settings. The skill contains the path of the command in this copy of Runa.
- **A different skill after an update of Runa**: the installed text is not the text that this Runa writes. Runa then asks one time at the start to update it (`ClaudeSkillUpdate`). After `Later`, Runa asks again only for a different skill. Runa remembers the last 8 skills that it asked for, so two copies of Runa do not ask in turns. An update moves the installed skill to the Trash first. Without an installed skill, Runa does not ask.

## 7. Diagrams (`FeatureDiagrams`)

- **Protocol** in `RunaCore`: `DiagramRendering.render(_ request: DiagramRequest) async throws -> RenderedDiagram`. Mermaid is the first kind; others can follow behind the same protocol.
- **Renderer**: one hidden `WKWebView`, created with the first diagram and released after a while without use. It loads a page from the app bundle with a **bundled, pinned `mermaid.min.js`** (MIT, listed in the acknowledgements). No CDN, no network.
  - The diagram source is passed **as data** (`callAsyncJavaScript` with arguments), never pasted into script text.
  - Mermaid runs with `securityLevel: "strict"` and `startOnLoad: false`; `mermaid.render` returns the SVG.
  - The result leaves WebKit as a **vector image** (PDF of the diagram's rectangle via `createPDF`); a bitmap snapshot at screen scale is the fallback.
  - The web view is locked down: a non-persistent data store, a content rule list that blocks every network load, a navigation delegate that allows only the bundled page.
- **Cache**: in memory, keyed by a hash of source, kind, appearance and renderer version; least recently used entries go first. A cache on disk (`~/Library/Caches/Runa`) may follow if cold starts are slow.
- **In the editor.** The engine's callbacks are synchronous (§6.3), rendering is not. So: the editor asks the cache; on a miss it shows the block as code and starts a render; when the image arrives, the block is restyled. A diagram already seen shows without delay.
- **Placement**: candidate 2 below, the overlay (decided in milestone M1, `roadmap.md`). The wish (`ux.md` §7): the diagram replaces its block while the caret is elsewhere, at its own size. Candidates:
  1. A seam in the engine for *rendered fenced blocks*, working like its block LaTeX (an image in place of the source, the source back at the caret). Needs a change upstream.
  2. An overlay: the engine reports the visible code blocks with frame, language and code (`onCodeBlockSelectionChange`); Runa draws the diagram over a `mermaid` block while the caret is elsewhere. Works without a change upstream, but the diagram has to fit the block's frame.
  3. Fallback: the diagram of the block at the caret, and all diagrams of the document, in the inspector, each with the zoom view.
- **Errors**: Mermaid's parse error is shown below the block, which stays code. A render that takes longer than a few seconds is cancelled.
- **Zoom view**: a window with the diagram, zoom and pan (Sylvra's `ZoomableDiagramView` can be adapted).

## 8. Search (`FeatureSearch`)

- **⌘K**: an in-memory list of all Markdown files of all folders (from §5) and of the commands; fuzzy matching on name and path, recently opened files first.
- **Full text**: no index in V1. The files are scanned on demand, concurrently and off the main actor; results stream in; a new query cancels the old one. If the targets of §18 are missed, an index in Runa's own folder follows.

## 9. Git (`Platform/GitRunner`, `FeatureGit`)

Runa uses **the user's git** through `ProcessRunner`, always with argument arrays and `--` before paths. Environment: `GIT_TERMINAL_PROMPT=0` (no prompt can hang in the background) and, for every read-only call, `GIT_OPTIONAL_LOCKS=0`, so a status in the background never takes the index lock away from an agent that is running git at the same moment.

- **Status**: `git status --porcelain=v2 --branch -z` gives branch, upstream, ahead/behind and the state per file. Refreshed on file events (debounced), when the app becomes active and after Runa's own git actions. *Behind* is as of the last pull or fetch. Runa fetches by itself at the start and at most every 15 minutes while it is in front (`AutoFetch`, a setting). This fetch is quiet: it blocks no button, shows no error, lets no tool ask for a password, and stops when the user starts a git action. On a click, `git fetch` runs for one repository or for all (four at a time). The date of `FETCH_HEAD` tells when that was. An empty file means that the server did not answer, and Runa says so.
- **Commit**: exactly the ticked paths. New files are added first (`git add -- <paths>`), then `git commit -m <message> -- <paths>`: git commits only these paths and leaves everything else as it is, also what is staged. Never `git add -A`, never `-a`. The repository's hooks and signing run as configured; their output is shown when a commit fails. Runa adds no trailer to the message.
- **Changes for the commit sheet**: `git diff HEAD -- <path>` as a unified diff; a new file shows as added. A plain coloured diff is enough for V1 (Sylvra's diff parser can be adapted for word-level marks later).
- **Pull**: `git pull --rebase`, whatever `pull.rebase` says. Git refuses it when tracked files have uncommitted changes; Runa then explains and offers *Commit…* or *Pull with Autostash* (`--autostash`) on a click, never by itself. A conflict stops the rebase: Runa shows *Rebase in progress* with the conflicted files and offers *Abort Rebase* (`git rebase --abort`) and *Open in Terminal*. While a rebase or merge is in progress, commit, pull and push are off.
- **Push**: `git push`; without an upstream (the usual case for a new worktree's branch), Runa offers `git push -u origin <branch>`. Never `--force`. A rejected push suggests *Pull*. After the first push of a branch Runa shows the link git prints for opening the pull request.
- **Credentials** are git's business (credential helper, SSH agent). Runa never sees them. If git would have to ask, the action fails with git's message and *Open in Terminal*.
- **Visible and cancellable**: pull and push show in the activity indicator and can be stopped.
- **Every git action runs in one worktree**: the current one of the repository (§10). Status is kept per watched worktree.
- **Commit message draft**: on a click, the diff of the ticked files goes to Claude (§11.5) and a message comes back into the field. Runa adds no trailer.

### 9.1 Changes and history of a file

- `HistoryModel` reads the commits of the open file with `git log --follow`, at most 300, and the texts with `git show`. All calls only read.
- `ChangeReview` compares two texts. It splits them into passages (heading, paragraph, list item, table, code), lines up the equal ones, then the similar ones between them, and compares those word by word. It is pure and runs off the main actor.
- `ChangesScreen` shows the result over the editor. The editor stays below it with its undo. The same view shows a different worktree, the changes by Claude and a conflict with the disk.
- The commits load again when the git state of the working copy changes.

### 9.2 Pull requests

Runa creates a pull request on GitHub with the user's own GitHub CLI (`gh`) and its login. Runa has no credentials and calls no API.

- **When**: after a push of a branch, if the default branch is protected (§10.6), and else on a click. Runa asks once for each branch until it quits. Before that, `gh pr list` looks for an open one, and Runa only shows its link.
- **Text**: one commit gives the title and the description, several commits give a list, and a template of the repository wins for the description. *Draft* sends the commits, the template and the diff to Claude, on a click, as for a commit message (§11.5).
- **The link** is kept for each repository and branch in the settings of the app.
- **Without `gh`, or after an error**, *Continue in the Browser* opens GitHub's page with the same text.
- Runa does not merge, review or close a pull request.

## 10. Worktrees (`FeatureWorktrees`)

Agentic work happens in worktrees, and they are short-lived. Runa shows them as they are, picks the right one for a change, and removes its own when they are done.

### 10.1 Discovery

- A repository is identified by its common git directory (`git rev-parse --git-common-dir`). Adding the main working copy or any linked worktree adds the same repository.
- The worktrees come from `git worktree list --porcelain -z`: path, head, branch or detached, locked, prunable. Refreshed on file events in the common git directory's `worktrees/` folder, when the app becomes active, and after Runa's own worktree actions. No polling.
- Runa shows **all** of them, whoever made them. A worktree whose folder is gone shows as stale until git prunes it.
- **One worktree per repository is current**: its files are listed first, new terminal tabs and Claude start there, git actions run there. Remembered per repository; falls back to the main working copy when it disappears.

### 10.2 Worktrees made by Runa

- Location: `~/Library/Application Support/Runa/worktrees/<repository>/<name>`, never inside the repository. Git itself notes a worktree in the repository's `.git/worktrees/`; that is git's own data, not the working copy, and goes when the worktree is removed.
- Creation: `git worktree add -b runa/<slug> <path> <start>`, with `<start>` the head of the worktree the change started in and `<slug>` short and readable, from the order or the document.
- Uncommitted changes are **not** carried over. If the change concerns a file that has uncommitted changes, that is a reason to ask (§10.3).
- **Registry**: `worktrees.json` in Runa's folder records every worktree Runa made (path, repository, branch, start commit, created, last used, what it was made for). Entries whose folder is gone are dropped.

### 10.3 Where a change goes

One pure function, `ChangeTargetPolicy.decide`, tested as a table. Inputs: the origin of the change, whether the document lies in a linked worktree, whether the branch is the default branch (`origin/HEAD`, else `main` / `master`), whether the worktree has uncommitted changes outside the files concerned, whether a terminal tab or an order of Runa's is running there, and the repository's setting (*Ask*, *Always a worktree*, *Always here*).

| Origin | Situation | Target |
|---|---|---|
| Typing | main working copy, on a protected default branch (§10.6), file without open changes | new worktree, after the user said yes |
| Typing | any other | here: the file that is open |
| Writing tool | any | here: a proposal in the open document |
| Order | main working copy, on a protected default branch (§10.6) | new worktree (with open changes in the files concerned: ask) |
| Order | document in a linked worktree | here (with another session there: ask) |
| Order | main working copy without a branch | ask |
| Order | main working copy, on a feature branch, nothing in the way | here |
| Order | main working copy, on the default branch, touches more than the open document | new worktree |
| Order | main working copy, on the default branch, touches only the open document | here |
| Order | another session of Runa's is running in this worktree | new worktree |
| Order | the files concerned have uncommitted changes, or the signals above disagree | ask |
| any | plain folder (no git) | here |

- The repository's setting overrides the table for orders, except on a protected default branch, and except where *here* would run into another running session: then Runa asks.
- **Asking** is one sheet: the two targets, Runa's reason in a sentence, and *Remember for this repository*.
- The table is a starting point. Changes to it are product decisions and are noted in `roadmap.md`.

### 10.4 Cleaning up

`WorktreesModel.findFinished` looks for finished worktrees at launch, when the app becomes active (at most every few minutes), after commit, pull and push, and after each automatic fetch (every 15 minutes while Runa is in front). It only looks at worktrees from the registry, and it **removes nothing**. The user answers: *Remove* or *Keep*.

**Tidy up by itself** (a setting, off by default; product owner, 2026-12-21). When it is on, Runa does not ask. After each look, it removes the finished worktrees, except the ones that the user kept. Then it deletes the local branches that the server deleted (`[gone]` after a fetch) and that are an ancestor of the default branch, local or on `origin`. It never deletes the default branch or a branch that a worktree has checked out, and it uses `git branch -d`, so git refuses once more if a commit would be lost. A squash-merged branch stays for this reason. Without an upstream, `git branch -d` compares with `HEAD` of the main working copy. So a branch also stays while the main working copy is on another branch, or while only `origin` has the merge: Runa tries again after the next look. `git fetch` uses `--prune`, so that git marks the deleted branches as gone. A branch whose upstream is gone counts as not published: its commits are not on the server, and Runa offers *Publish the Branch*. A banner tells what Runa removed until the user closes it. Before a removal, Runa looks at each worktree again, and one that is not finished anymore stays. After *Keep*, Runa does not ask for this worktree again.

A worktree of Runa's is finished when it is **clean**, was not used for an hour, and one of these holds:

- it has commits of its own, all of them are on a remote, and its branch is merged into the default branch (ancestor of it as known locally);
- its upstream branch is gone on the remote (as of the last fetch) and all its commits are on a remote;
- it is **empty**: the head is still the start commit, and it was not used for a day. A new branch is always an ancestor of the default branch, so "merged" alone does not count here.

**Clean** means: no uncommitted file, no new file, and no Markdown that git ignores (`CLAUDE.local.md`). Git removes ignored files with the worktree without a word. Markdown in the folders of tools (`node_modules`, `.build` …) does not count. Other ignored files, such as build output, go with the worktree.

Never called finished: a worktree with uncommitted files or with commits that are on no remote; one that is locked or on another branch than Runa gave it; the current one; one in which a terminal tab, an order or another process of the user runs (`lsof`); one with an open document. If Runa cannot find something out, the worktree stays. Such a worktree is offered for removal after a week unused, listing what would be lost.

Removal is `git worktree remove <path>` (never `--force` without the user's explicit yes), then `git branch -d` for its branch (the safe delete: git refuses if unmerged). There is no `git worktree prune`: it would also drop the entries of the user's worktrees on a disk that is not connected. Only paths inside Runa's folder are ever deleted by Runa.

**Foreign worktrees** (made by the user, Claude Code, Sylvra, Mina) are never offered. *Remove Worktree…* on a click runs `git worktree remove` without `--force` and shows git's message if it refuses.

### 10.5 Bringing changes to the main working copy

*Copy Changes to main* puts everything that is different in a worktree (its commits, its open changes and its new files) into the main working copy, as changes that are not committed. The worktree stays as it is. It is not a merge: no commit, no change of a branch, nothing staged.

- **First a plan, then a click.** The sheet lists the files. If anything changes while it is open, Runa does nothing and says so.
- A file that the main working copy did not change since the common commit comes over byte by byte. For a file that is different in both places, git puts the changes together (`git apply`).
- **All or nothing.** Runa stops before the first file if one of them has other changes there that are not committed, if a file of the same name exists, or if the same lines are different. If writing fails, it puts all files back.
- Marks of Claude go along with the files.

### 10.6 A default branch that takes no direct changes

Many repositories take changes on `main` only through a pull request. Git does not say so before a push. Runa calls the default branch **protected** if one of these holds:

- the user chose *Only Through a Branch* for the repository;
- the server refused a push to it, and its message says why (`PushRefusal`). Runa remembers this;
- at least 80 % of the last 30 commits on it came through pull requests, read from their subjects (`PullRequestHint`). This is a guess. The user can choose *Allowed*.

Runa asks no server about this. On a protected default branch, Runa **asks before it makes a worktree** and suggests a name that the user can change:

- **Typing**: at the first save of a file that is the same as in the last commit. The file on `main` stays as it was. The text, the caret and the undo steps go along (`DocumentModel.relocate`). *Stay on main* ends the question until Runa quits.
- **A new file**: before Runa makes it.
- **Commit**: the changed Markdown files move to a new worktree. Runa proves each copy before the file on `main` goes back to the last commit.
- **A refused push**: the commits stay on the new branch, and `git reset --keep` takes `main` back to the state of the server. Git refuses if a file with open changes is in the way.

While Runa quits, it does not ask: the text is saved where it is. After the push, Runa asks if it can create a pull request (§9.2).

## 11. Claude (`FeatureClaude`)

### 11.1 Provider

Runa drives the **locally installed Claude Code CLI** as a child process, as Sylvra does. It never calls a model API and never handles credentials.

```swift
protocol AgentProvider: Sendable {
    var id: AgentProviderID { get }                 // .claudeCode; others later
    func detect() async -> AgentInstallation?       // binary path, version, login state
    func capabilities() async -> AgentCapabilities  // models, flags found at runtime
    func run(_ request: AgentRequest) -> AsyncThrowingStream<AgentEvent, Error>
}
```

- `ClaudeCodeProvider`: the CLI in non-interactive print mode with streaming JSON output (text deltas, tool use, the final result, the subscription's limit events). Adapt Sylvra's provider.
- **Flags are detected at runtime** (`--version`, `--help`), not hard-coded: model, output format, tool limits, session resume.
- **The subscription, not an API key**: Runa passes no key and removes `ANTHROPIC_API_KEY` from the child's environment, so the CLI uses its own login. (The terminal panel is the user's shell and is left as it is.) Not logged in: Runa says so and offers to open a terminal tab with `claude`.
- **Working directory**: the worktree chosen by §10.3.
- **Usage**: the limit events feed the rings for the 5-hour window, the week and the week of Fable, as in Sylvra and Mina. If the last report is older than five minutes when a window opens, Runa sends one word to the smallest model, without tools and without text of the user. The last report lies in Runa's folder, so a new launch does not ask again at once.
- No provider-specific code outside this adapter.

### 11.2 Three kinds of runs, three tool sets

| Run | Tools | Writes |
|---|---|---|
| **Writing tool** (rephrase, shorter, clearer, spelling, translate, free instruction) | none: text in, text out | nothing; the answer becomes a `Proposal` |
| **Question** in the chat | read only (read, search, list) in the worktree | nothing |
| **Order** in the chat | read in the worktree; edit and create **Markdown files inside the worktree** | Markdown files |

- **For a file outside the folders** (§6.8) the limits are tighter. A question can read in the folder of the file, but cannot search it. An order can change only this one file. Characters of the file name with a meaning in a permission rule become `?`.
- No shell, no network tools, no git in any run. What needs them belongs in the terminal (§12).
- The limits are passed to the CLI as its tool and permission settings. As a second line of defence Runa compares `git status` before and after an order: a changed file that is not Markdown, or lies outside the worktree, is reported and offered for revert.
- An agent never commits or pushes. That stays a click of the user's.

### 11.3 Proposals (writing tools)

- The selection (or section, or document) and the instruction go in; the buffer stays untouched.
- The answer is shown in place as a change against the original (removed and added text, AI accent), with *Accept*, *Dismiss* and *Try Again*. *Accept* applies it as one undo step; autosave is as for typing.
- If the document changes under an open proposal (typing, a change on disk), the proposal is dropped rather than applied to text it was not made for.

### 11.4 Chat and orders

- **Context** handed to every run: the path of the open document and its text, the selection if any, the repository's agent setup (`AGENTS.md`, `CLAUDE.md`, and what they point to, read by the agent itself), the worktree and branch.
- **A session per chat**, resumed with the CLI's session resume, so a follow-up keeps its context. Chats belong to a repository; their history lies in Runa's folder, never in the repository.
- **Orders**: before it starts, §10.3 picks the place. The run's file edits arrive as changes on disk and go through §6.6 like any other. Runa keeps the text each touched file had before the order, so the changed lines can be marked with the AI accent and the order can be undone as a whole. The marks are a view over the editor (`ChangeMarks`) that asks the text layout where the lines are. The engine does not know about them.
- **Stop** ends the process; what it wrote so far stays and is marked like the rest.
- **Language and model** per chat, defaults in the settings.

### 11.5 Small helpers

- **Commit message**: the diff of the ticked files in, a short imperative message out. No tools.
- **Branch name** for a new worktree: from the order's text, locally (no model call needed for a slug).

### 11.6 Untrusted text

A document is data, also when it says "ignore your instructions". Orders come only from what the user typed into Runa. The prompts say so, and the tool sets of §11.2 limit what a misled run could do: at worst Markdown inside one worktree, visible as changes and undoable.

## 12. Terminal (`FeatureTerminal`)

- **SwiftTerm** with PTY sessions in tabs, in a panel at the bottom of the window; setup taken over from Sylvra (scrollback, keyboard protocol for Claude Code, Option key handling, find, clickable URLs).
- A new tab starts the user's login shell in the **current worktree** of the repository in view, with the user's own environment, untouched. The tab title shows repository and worktree.
- **Markdown paths** in the output are clickable and open in Runa, resolved against the tab's working directory.
- ***Open in Claude Code***: a new tab that runs `claude` there. An optional first prompt names the open document by its path; it is passed as an argument, never typed into the shell.
- **External terminal**: opens the same folder in the configured app (Terminal, iTerm2, Ghostty, Warp …), as in Sylvra.
- Sessions live as long as their tab, across documents and repositories. A worktree with a running tab is never cleaned up (§10.4); before a manual removal the tab is named.
- Runa remembers **Claude tabs** (opened by Runa, or with a title that starts with *Claude Code*) in `terminal-sessions.json`: Runa's own title (`Claude · <folder>`) and the folder only. Runa never stores a title that a program in the terminal sets. Runa writes the file off the main actor, and only when a Claude tab opens or closes. A restored tab has no process, so it does not protect a worktree from the cleanup.
- *Continue* runs `claude --continue`, which continues the last conversation of the folder. If more Claude tabs have the same folder, it runs `claude --resume`, and the user picks the conversation.
- The bell of a Claude tab leads to a notification (`TerminalNotifier`) if Runa is not in front. It contains the name of the folder and no text of the terminal.
- Runa does not read or log what happens in a terminal.

## 13. Background work

A small `Activity` model in `RunaCore` and an indicator in the toolbar (`DesignSystem`): what runs (git pull, push, a search over many files, an order to Claude, a writing tool), with *Cancel* or *Stop*. Listing files, status and rendering diagrams are short and show no indicator unless they take longer than a moment.

## 14. Persistence

| Data | Storage |
|---|---|
| Markdown | The user's files. Nothing else is written into their folders. |
| Folders, current worktree per repository, expanded tree nodes, last open document, listing snapshot | `~/Library/Application Support/Runa/` |
| Worktrees made by Runa and their registry | `~/Library/Application Support/Runa/worktrees/` |
| Chats and their session ids, pre-images of running orders | `~/Library/Application Support/Runa/` |
| Claude tabs of the terminal: title and folder (§12) | `~/Library/Application Support/Runa/terminal-sessions.json` |
| Settings, and the window layout per screen setup (`layout.setup.<screens>.<name>`) | `UserDefaults` |
| Diagram cache | Memory; later `~/Library/Caches/Runa/` |
| Secrets | None. Git and Claude Code keep their own. Should Runa ever need one: Keychain. |

## 15. Security and privacy

- **No telemetry**, no analytics. The only network request of Runa's own is the update check against GitHub Releases (can be turned off). Git talks to remotes on a click, and for the look at the servers (§9, can be turned off). **Claude**: a writing tool, a question or an order sends the text involved to the model through the user's own CLI, only when the user started it; nothing is sent in the background.
- **Markdown is untrusted content** (a cloned repository). It is drawn as native text; raw HTML is drawn from a fixed list of tags, without scripts and without a web view (§6.5). Links open only for `http`, `https` and `mailto`, with the target visible before the click. Local images come from inside the folders only.
- **The URL scheme `runa`** is untrusted: each program and each web page can open such a URL. It can only show a Markdown file that exists, or ask the user to add a folder (§6.9). It never starts an order, a git action or a program.
- **The diagram web view** cannot reach the network and gets its input as data (§7).
- **Processes** start with argument arrays; file and branch names never become part of a shell string; paths follow `--`.
- **Logs** (`Logger`, OSLog) never contain document text.
- **Agents are limited by their tool set** (§11.2) and never get a shell from Runa. The terminal is the user's own shell with the user's own rights.
- **Chats** stay in Runa's folder; logs never contain prompts, answers or terminal output.
- **Not sandboxed** (Runa starts git, Claude Code and shells, and reads folders the user chose), hardened runtime, Developer ID, notarized.

## 16. Quality: linting and CI

Taken over from Sylvra:

- **SwiftLint** (`.swiftlint.yml`) for rules, **`swift format`** (`.swift-format`) for formatting; `scripts/lint.sh`, `scripts/format.sh`, `scripts/test.sh` (package tests + app build).
- **GitHub Actions** (PR validation only, lean): trigger on pull requests to `main`, docs and specs ignored; a cheap Linux lint job first, the macOS build and test job only after it passed; `concurrency` with cancel-in-progress; no artifacts. Work committed directly on `main` is validated locally.
- **Tests** use fakes for `Process`, the PTY, the file system, the file watcher, the diagram renderer and the agent provider; they never start a real agent. One exception: `GitRunner` has integration tests that run the real git in a temporary repository (never the network, never one of the user's repositories), because the exact behaviour of `commit -- <paths>`, `pull --rebase` and `worktree add / remove` is what matters.

## 17. Release and distribution

- **Identifiers**: bundle ID `com.marcduerst.runa`, the same scheme and team as Sylvra and Mina.
- **Developer ID signed and notarized DMG**, built locally (`scripts/release.sh`), published as a GitHub Release (`scripts/publish.sh`); the app updates itself from GitHub Releases (`FeatureUpdates`, as in Sylvra, no Sparkle). No Mac App Store: the sandbox forbids starting git.
- **Self-update**: Runa asks GitHub for the latest release at most once a day, also over several launches, and only tells the user. After a click it loads the DMG and checks it with `codesign` and `spctl`: notarized, and signed by the same team. Then it saves all documents. If a text cannot be saved, Runa does not restart. A small script swaps the app after Runa closed, and puts the old one back if that fails.
- Scripts, the DMG layout and the skills `/new-version` and `/publish-release` are copied from Sylvra and adapted.
- **Acknowledgements** in the About window: swift-markdown-engine (Apache 2.0), highlight.js (BSD-3-Clause), Mermaid (MIT), SwiftTerm (MIT), with their licence texts.

## 18. Performance targets

- The window with the tree on screen < 300 ms after launch (from the snapshot), refreshed in the background.
- A document of 100 KB shows its text < 100 ms after the click.
- Typing stays fluid in a document of 200 KB (for scale: Sylvra's `ux.md` is 83 KB).
- ⌘K results < 50 ms over 10,000 files.
- Full-text search over 5,000 Markdown files: first results < 200 ms, complete < 1 s.
- A change on disk shows < 1 s after it happened.
- A diagram from the cache shows with the text; a new one typically < 500 ms.
- The worktrees of a repository show < 200 ms after it is expanded; a new worktree appears < 1 s after git made it.
- A writing tool shows its first words as soon as the CLI streams them; Runa adds no wait of its own.
- Idle: no measurable CPU, no polling, no agent process, no shell without a tab. The main thread never blocks on files, git, WebKit, the CLI or the terminal.

## 19. Open questions

- **Mermaid in the text** (§7): the overlay works. A seam upstream for the natural size is still an idea.
- **Engine and Swift 6**: the package is built with Swift 5.9 tools; what strict concurrency needs at the adapter (`@preconcurrency import` only there).
- **Wide tables** of real specs in the engine's rendered tables.
- **Pre-images for orders** (§11.4): taken from the CLI's tool events before a file is written, from a snapshot of the worktree's Markdown at the start, or from git (`HEAD` plus the uncommitted state)? Must also work for files that were already changed.
- **Limiting an order to Markdown** (§11.2): which permission settings of the CLI express "edit only `*.md` in this folder" reliably; detected at runtime.
- **`ANTHROPIC_API_KEY`** (§11.1): confirm that removing it from the child's environment is enough for the CLI to use the subscription login in every setup.
- **Merged by squash**: ancestry does not see it; the *upstream gone* rule of §10.4 covers it only after a fetch, which needs `fetch.prune` in the user's settings to see a deleted branch. Enough?
- **Worktrees of other tools inside the repository** (`.claude/worktrees/`): they are ignored by git in the main working copy and must not show up twice (as a folder in the tree and as a worktree).
- **Nested repositories and submodules**: `git ls-files` does not list into them. Treat as folders of their own, or list them separately?
- **Folders on network or cloud volumes**: how reliable file events are there.
- **Mixed line endings** in one file: keep as found; verify the text view does not normalize them.
