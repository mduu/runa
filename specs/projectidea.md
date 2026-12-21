# Runa — Project Idea

> *Runa* — from *rune*: a written sign, cut to last. Old Norse *rún* also means *secret* or *whispered counsel*: what you write down for those who work after you. Specs are today's runes: a few signs that tell an agent what to build.
> **Mood:** clear and quiet. Your specs, clear to read and quick to change.

## 1. Vision

Runa is a native macOS app to **find, read, edit and commission the Markdown that steers agentic coding**, across all repositories and their worktrees, in one window.

In agentic coding, Markdown is source: specs, architecture notes, `AGENTS.md`, skills, roadmaps. Agents write much of it, and they read all of it. The human's part is to read it carefully, judge it and correct it, many times a day and in several repositories. Runa is built for exactly that step: the right file in seconds, shown like the finished page, changed in place or by an order to Claude, in the right worktree, committed with a click. A terminal is at hand for everything else.

**What makes Runa different** (product owner, 2026-12-21): most Markdown tools are made to keep documents. Runa is made for the Markdown that lives in a source code repository, next to the code. A change to a spec goes the same way as a change to the code: on a branch or in a worktree, with a commit, a push and a pull request.

Runa is **not a notes app** (no vault, no plugins, no graph), **not a Git client** (no merging, and history only for the open file) and **not an IDE** (it shows Markdown, not code). It is the sibling of [Sylvra](https://github.com/mduu/sylvra) and [Mina](https://github.com/mduu/mina) and follows their conventions.

## 2. Problem

- Specs live in **many repositories**. An IDE shows them between thousands of code files, one repository per window.
- Markdown apps treat a repository as a *vault*: **one window per repository**, their **own folder inside the repository** (`.obsidian`), and many features a spec does not need.
- Agents draw with **Mermaid**. Many editors show the diagram as code or only in a second pane.
- WYSIWYG editors **rewrite Markdown** when saving (list markers, table alignment, line breaks). The diff then shows changes nobody made.
- While an agent works, **files change on disk**. Editors show the old text, or overwrite the new one.
- After fixing a sentence in a spec, committing it means **switching to the terminal** or a Git client.
- Agentic work happens more and more in **worktrees**. They come and go; tools that know only "the repository" show the wrong copy of a spec, and old worktrees pile up until someone cleans them by hand.
- Before a change, the question **"here on this branch, or in a worktree?"** has to be answered by hand every time.
- Asking an agent to write or rework a spec means **another window**: a terminal, a prompt, and the path of the file typed by hand.
- No native, signed and notarized app was found (December 2026) that does all of this in one place.

## 3. Target user

A developer who works with coding agents (Claude Code first) in several repositories, who:

- keeps specs and agent instructions as Markdown in git,
- works with **git worktrees** more and more, several at a time, most of them short-lived,
- has Claude Code installed and logged in with their own subscription,
- reads far more than they write: checking what an agent wrote, looking up a decision, fixing a paragraph,
- wants a calm, fast, keyboard-friendly tool that feels at home on the Mac,
- already has an IDE and a Git client, and does not want another one.

The first goal is **one person's workflow**. Team features are not planned.

## 4. Product principles

1. **Reading first.** A document opens looking like the finished page. Editing is one click into the text, never a mode to enter.
2. **The file is the truth.** Plain Markdown on disk. Runa never reformats: what the user did not touch stays byte for byte.
3. **All repositories and their worktrees, one window.** Repositories are added once and stay side by side. Their worktrees appear and disappear by themselves.
4. **Leave no trace.** Runa writes nothing into a repository except the Markdown the user edits or creates. Its own data lives in its own folder.
5. **Safe next to a working agent.** A change on disk shows at once. Text is never lost, neither the user's nor the agent's.
6. **Native, with the editor in the app's own process.** Swift, SwiftUI, AppKit for the text. No web view in the editing path, no Electron, no Tauri. Other processes only for git, for drawing diagrams, for Claude Code and for the terminal's shell.
7. **Just enough git.** Status, commit, pull with rebase, push, and worktrees. Each on a click, never automatic. The exceptions are the look at the servers and, if the user switches it on, the tidy-up of finished worktrees and merged branches.
8. **Few concepts, explorable.** Folders, files, a document. Every action is visible as a control or a menu item.
9. **Local.** No backend, no account, no telemetry.
10. **Claude through your own CLI.** Runa drives the locally installed Claude Code with the user's login and subscription. No API key, no credentials in Runa.
11. **Claude proposes, you decide.** What Claude writes is marked and reviewable. An agent started by Runa never commits, pushes or leaves the repository's Markdown unless the user said so.
12. **The right place for a change.** Runa works out whether a change belongs on the current branch or in a worktree, and asks when in doubt.

## 5. Core features (V1)

### 5.1 Library (sidebar)
- **Repositories**: the user adds folders (git repositories or plain folders) with *Add Folder…* or by dragging them in. They stay until removed. Removing one only removes it from Runa.
- **Worktrees as a level below the repository**: every worktree of a repository shows by itself, with its branch, and goes when it is gone (§5.9). Adding any worktree of a repository adds the repository with all of them.
- **Tree of Markdown**: per folder, the `.md` and `.markdown` files and the folders that hold them. Folders without Markdown are not shown.
- **Hidden folders count**: `.claude/`, `.github/` and the like are shown when they hold Markdown. `.git` never is.
- **Ignored files stay out**: in a git repository, files ignored by git (`node_modules`, build output) are not shown.
- **Per repository and worktree**: its name, the current branch, the number of changed Markdown files, and what is ahead of or behind the upstream (as of the last pull).
- **Changed files are marked** in the tree: modified, new, deleted, conflicted.
- **Always current**: files that appear, change or disappear on disk show without a refresh.
- **Filter** the tree by name.

### 5.2 Reading and editing
- **Live preview** (default): headings, emphasis, lists, task lists, quotes, tables, code blocks with syntax highlighting, links and images are shown styled. The Markdown syntax of the element under the caret shows; elsewhere it steps back.
- **Source mode**: the plain Markdown in a monospaced font, lightly coloured.
- **Read-only lock** per document, so a stray key does not change a spec.
- **A reading column**: text in a centred column of comfortable width; wide tables may use the full width.
- **Saves by itself**: shortly after typing stops, when switching to another file or app, and before any git action. ⌘S saves at once.
- **Never reformats** (§4.2): line endings, trailing spaces, the final newline, list markers and table alignment stay as found.
- **Find and replace** in the document (⌘F).
- **Links**: a link to another Markdown file opens it in Runa, also across folders and to a heading (`file.md#heading`). Web links open in the browser.
- **Images** from the repository are shown in place. Images from the web are not loaded (V1).
- **Frontmatter**: YAML at the top of a file is shown as a quiet block, not as text or headings.
- **Task lists**: `- [ ]` toggles with a click.

### 5.3 Diagrams
- A fenced ` ```mermaid ` block shows **as the diagram, in place**. Putting the caret into it shows its source; leaving it shows the diagram again.
- Rendered **offline** by a renderer shipped inside the app; in light and dark.
- **Zoom**: a diagram opens in a view of its own to zoom and pan.
- A diagram with an error stays as code, with the renderer's message below it.

### 5.4 Finding
- **⌘K**: any Markdown file in any folder by a few letters of its name or path, and every command.
- **Search in all folders** (⇧⌘F): full text, results grouped by folder and file, with the matching line.
- **Outline**: the headings of the open document, to jump.
- **Back and forward** through the files visited, and the recently opened files in ⌘K.

### 5.5 Changes on disk
- The open file **changed on disk** and has no unsaved edits: Runa shows the new text and keeps the reading position.
- The open file changed on disk **and** has unsaved edits: Runa keeps both, says so, and offers *Show Changes*, *Keep Mine* and *Take Theirs*. Nothing is overwritten before the user chose.
- The open file was **deleted or moved** on disk: the text stays on screen, with *Save Again* and *Close*.

### 5.6 Git
- **Status** per folder and file (§5.1), read with the user's own git.
- **Changes of a file**: what is new, gone or different since the last commit, in the document as a page, down to the word.
- **History of a file**: its commits, each with its changes in the same view. Runa only shows them.
- **Commit…**: a sheet with the changed files, the changed Markdown files ticked, everything else listed but not ticked; the changes of the selected file; a message, which Claude can draft on a click. Runa commits exactly the ticked files.
- **Pull**: `git pull --rebase`. If the working copy has other changes, Runa says so and offers to commit first or to pull with autostash; it never stashes silently. If the rebase stops on a conflict, Runa shows the state and offers *Abort Rebase* and *Open in Terminal*.
- **Push**: to the upstream branch; a new branch of a worktree is published on the first push. Never forced.
- All three are **clicks**. Runa does not pull, commit or push by itself. It only looks for new commits on the servers (`git fetch`), and the user can switch that off.

### 5.7 Files
- **New file**, also in a **new folder**, **rename**, **move** by dragging within a folder, **move to the Trash**.
- **Reveal in Finder**, **Open in Terminal** (at the repository), **Copy Path** (relative to the repository, as `@path` for an agent prompt, or absolute).
- **Runa as the default app for Markdown**: a click in the settings makes it the app that opens `.md` and `.markdown` files. Runa never takes this over by itself.
- **A file from outside** (Finder, `open -a Runa <file>`, a link, a drop): a file in one of the folders opens in the main window. Each other file opens in a window of its own, without a sidebar and without git, so Runa is also a simple Markdown app. Claude and a terminal are there too, at the place of the file. A folder is added to the library.

### 5.8 Settings
- Appearance (Auto / Light / Dark), text font and size, width of the reading column, the mode a document opens in, the terminal app, updates.
- Claude: model, the language Claude answers in, what an order may touch (§5.10). Per repository: where changes go (§5.9).

### 5.9 Worktrees and where a change goes
- **Shown ad hoc**: all worktrees of a repository, whoever made them (the user, Claude Code, Sylvra, Mina, Runa), read from git and kept current. Each is a full tree of its Markdown with its own status.
- **One is current** per repository: the one whose files are shown and in which the terminal and Claude start. Switching is one click; ⌘K finds a file in the current worktree first and offers the others.
- **Same file, other worktree**: from a document, jump to the same path in another worktree, or see how the two differ.
- **Where does a change go?** When a change starts, Runa decides:
  - Typing in a document changes that file, where it is. No question.
  - An order to Claude or a writing tool on a document in a **linked worktree** works in that worktree.
  - An order in the **main working copy** goes to a **new worktree** with a branch of its own when the current branch is the default branch, or when another agent session or uncommitted work of others is in the way. It works **directly on the current branch** when that is a feature branch the user is on anyway, or when the order only touches the open document.
  - **When the signals disagree, Runa asks**, once, with the two choices and its reason. The answer can be kept per repository: *Ask*, *Always a worktree*, *Always here*.
- **New worktrees** are created outside the repository, in Runa's own folder, from the tip of the current branch, with a short readable branch name.
- **They do not pile up.** When the branch of a worktree that Runa made is merged, or the worktree has no changes and no commits of its own, Runa asks if it can remove it. With *Tidy up by itself*, it removes it without a question and says so. Runa never offers this for a worktree with uncommitted files or commits that are on no remote, and never for one it did not make.
- **From a worktree to the main line**: commit, push, then the pull request on GitHub (Runa creates it on a click, with the user's `gh`). Runa does not merge.

### 5.10 Claude
- **The local Claude Code CLI** does the work, with the user's own login: the subscription is used, never an API key. Runa only starts the CLI. Without Claude Code installed, these features are quietly absent.
- **Writing tools** on a selection, a section or the whole document: *Rephrase*, *Shorter*, *Clearer*, *Fix spelling and grammar*, *Translate (EN ⇄ DE)*, and *Ask Claude…* with a free instruction. The result appears in place as a proposal, marked with the AI accent, with the change visible; *Accept* or *Dismiss*. Nothing is written to the file before *Accept*.
- **Chat with orders**: a panel beside the document. Claude knows the open document, the selection, the repository's agent setup (`AGENTS.md`, `CLAUDE.md`, the specs) and the current worktree. Two kinds of turns:
  - a **question** is answered in the chat; file references in the answer are clickable;
  - an **order** ("write the spec for the export", "bring the roadmap in line with the architecture") makes Claude edit files in the place chosen by §5.9. By default it may read the whole repository and write **Markdown files only**, and may not run commands.
- **What Claude changed** shows like any change on disk: marked files in the tree, the changed parts marked with the AI accent in the document until committed or reverted, and one click to undo an order's changes as a whole.
- **Never by itself**: an agent started by Runa does not commit, push or touch files outside the repository. Bigger jobs that need to run code belong in the terminal.
- **Visible and stoppable**: a running order shows in the activity indicator with *Stop*; the subscription's limits (5-hour window, week) show at a glance, as in Sylvra.
- **Model and language** are settings, changeable per chat.

### 5.11 Terminal
- **A terminal panel** at the bottom of the window, toggled with a key, with one or more sessions as tabs. A new tab starts in the current worktree of the repository in view; its title says where it is.
- Made for Claude Code as in Sylvra: enough scrollback, the keyboard protocol Claude Code expects, clickable links. A Markdown path printed in the terminal opens in Runa with ⌘-click.
- ***Open in Claude Code***: starts `claude` in a new tab, in the right place, optionally with the open document as its first context.
- **Open in the external terminal** app with one click.
- Sessions survive switching documents and repositories; a tab whose worktree is removed is told so first.

## 6. Later

Ideas beyond V1 are collected in [`backlog.md`](backlog.md). The larger directions:

- **Reviewing what an agent changed** in the specs: rendered, since the last commit or since I last looked.
- **Handing a spec on to build it**: start a coding session for a spec in Mina, review its pull request in Sylvra.
- **Other agents** than Claude Code behind the same provider.
- **More than Mermaid**: other diagram languages, math.

## 7. Non-goals

- **No notes app**: no vault, wiki links, backlinks, graph, tags, daily notes, plugins or themes to install.
- **No Git client**: no history of the repository, no merging, stash, conflict resolution, staging of single lines, and no branch management beyond the branch a new worktree gets and the tidy-up of merged branches that the server deleted. Committing chosen files, pull with rebase, push, and showing, choosing, creating and removing worktrees are the whole scope.
- **No IDE**: the tree shows Markdown, not code. Code is for the IDE and for the agent in the terminal.
- **No WYSIWYG word processor**: no formatting toolbar (only the common shortcuts for bold and italic), no table editor in V1.
- **No AI API of its own**: no API key, no model calls from Runa itself, no agents other than the user's local CLI.
- **No agent orchestration**: no automations, no sessions tied to tasks, no parallel agents. That is Mina.
- **No web technology in the editing path**, no Electron or Tauri.
- **No sync, no backend, no account.**
- **No Windows, Linux or iOS versions.** No Mac App Store version (the sandbox forbids starting git).
- **No export** (PDF, HTML) in V1.

## 8. Success criteria

- From ⌘K to reading any spec of any repository: **under 3 seconds**.
- Open a file, change one word, save: `git diff` shows **exactly that word**.
- Fix a typo and commit it without leaving Runa: **under 15 seconds**.
- An agent's change to the open file shows **within 1 second**.
- After a week of use, **no file or folder of Runa's** exists in any repository, and **no worktree of Runa's** is left that has nothing in it.
- Ordering a change to a spec: select, say what is wanted, **review the proposal in place**. No window switch, no path typed.
- I never have to think about which copy of a spec I am looking at: the worktree is always visible.
- The app is one I *want* to keep open next to the terminal.

## 9. Assumptions and constraints

- macOS only, the latest major release as the minimum, Apple silicon.
- Git is installed and set up by the user; Runa uses its configuration, credentials and SSH keys and never handles credentials itself.
- Claude Code is installed and logged in by the user. It is optional: without it Runa is a reader and editor with git. Using Claude sends the text involved to the model through the user's CLI; nothing else leaves the Mac.
- Not sandboxed (Runa starts git, Claude Code and a shell, and reads folders the user chose); signed with a Developer ID and notarized; distributed as a DMG that updates itself from GitHub Releases, as Sylvra does.
- An Apple Developer account is available for signing and notarization.
- The editor builds on an existing native Markdown engine if it passes the checks of milestone M1 (`roadmap.md`); the product does not depend on that choice.
- Accessibility is welcome but not a priority now: when it conflicts with functionality or ease of use, functionality wins (see `ux.md`).

## 10. Open questions

For the product owner; until answered, the assumption in brackets holds.

1. **Push** is part of the git scope (*assumed: yes, as a click*).
2. **UI language**: English only, or German too as in Mina (*assumed: English, localizable with String Catalogs; German in the backlog*).
3. **Repository**: public and MIT like Sylvra and Mina (*assumed: yes*).
4. **File types**: more than `.md` and `.markdown`, for example `.mdc` or `.txt` (*assumed: no*).
5. **Colours and app icon**: the proposal in `ux.md` §3 and §18.
6. **Documents open editable**, with the lock as an opt-in per document (*assumed: yes*).
7. **What an order may touch**: Markdown files only and no commands by default, with more only in the terminal (*assumed: yes; a per-repository opt-in for more is in the backlog*).
8. **New worktree on the default branch**: an order placed while on the default branch goes to a new worktree without asking (*assumed: yes, unless it only touches the open document*).
9. **Pull requests**: Runa creates them with the user's `gh`, on a click (*decided by the product owner, 2026-12-20*).
10. **Removing foreign worktrees**: Runa offers it on a click with a warning, but never does it by itself (*assumed: yes*).
