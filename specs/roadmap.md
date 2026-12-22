# Runa — Roadmap

Working plan for V1. Each milestone is a vertical slice that ends in a runnable app and a commit on `main`. Ideas that are agreed but not scheduled live in [`backlog.md`](backlog.md).

Status: ✅ done · 🚧 in progress · ⏳ open

| # | Milestone | Status |
|---|---|---|
| C | Concept: project idea, architecture, UX, roadmap (extended on the same day by worktrees, Claude and the terminal) | ✅ |
| M0 | Project skeleton: Xcode project, `RunaKit` package with the slices, lint, CI, scripts, `LICENSE`, `CONTRIBUTING.md` (all adapted from Sylvra); the app starts with an empty window | ✅ |
| M1 | Three checks before building on them: the editor engine, Mermaid in the text, and the limits of the Claude Code CLI (see below) | ✅ |
| M2 | Library: add and remove repositories and folders, their worktrees as a level (read from git, kept current), the tree of Markdown files per worktree (ignore rules from git), live updates from disk, remembered state; a selected file shows read-only | ✅ |
| M3 | Editor: live preview, source mode, lock, autosave, round trip rule with its tests, changes on disk (reload, banner), find, links between documents, images, code highlighting, frontmatter | ✅ |
| M4 | Diagrams: Mermaid in place, cache, light and dark, zoom window, errors | ✅ |
| M5 | Finding: ⌘K (files and commands), search in all folders, outline, back and forward | ✅ |
| M6 | Git: status in the tree and per worktree, commit sheet with the changes, pull with rebase, push, activity indicator, errors, rebase in progress | ✅ |
| M7 | Worktrees: the current worktree and switching, the same file in another worktree, creating worktrees in Runa's folder, where a change goes (policy as a tested table), registry and automatic cleanup, removing on a click. *The question when in doubt and the setting per repository come with the orders in M9.* | ✅ |
| M8 | Terminal: panel with tabs (SwiftTerm, setup from Sylvra), starts in the current worktree, clickable Markdown paths, *Open in Claude Code*, external terminal | ✅ |
| M9 | Claude: provider for the local CLI (from Sylvra), writing tools with proposals in place, chat with questions and orders, AI accent on changed parts, undo of an order, commit message draft, usage rings | ✅ |
| M10 | Files: new file and folder, rename, move, Trash; Reveal in Finder, Copy Path; `open -a Runa <file>`; default app for Markdown, a window for a file outside the folders | ✅ |
| M11 | Polish and release: app icon, colours, animations, settings, performance targets, About with acknowledgements, Developer ID release, self-update, README screenshots *Done: app icon, settings, About, notarized DMG, self-update, README screenshots. Also done: the first release on GitHub (0.2.5). Open: performance targets.* | 🚧 |

## M1 in detail

M1 is small and comes early because M3 and M4 build on its answers. Its code lives in the app behind a debug menu and is replaced by the real slices later. Write the result of each check below under *Decisions taken autonomously*.

### M1a — Editor engine

Try [swift-markdown-engine](https://github.com/nodes-app/swift-markdown-engine) (pin an exact version) against `architecture.md` §6.3. It is taken if all of this holds:

1. **Round trip**: every Markdown file of this repository and the fixtures load and save to the same bytes; changing one word changes only that word.
2. **Real specs look right**: headings, nested lists, task lists, quotes, links, images, code blocks with highlighting, wide tables. Try this repository's specs and a few large ones (Sylvra's `ux.md`).
3. **Fluid typing** in a document of 200 KB.
4. **Swift 6**: our code builds without warnings; `@preconcurrency import` at most in the adapter.
5. Read-only, find, link clicks, the context menu hook and theming from `DesignSystem` work.
6. **Frontmatter** can be shown as a quiet block (`architecture.md` §19).

If it fails on a point that cannot be worked around: build the editor on Mina's `MarkdownStyler` and `MarkdownTextView` instead (syntax dimmed, not hidden) and note what was given up. A web-based editor is not an option.

### M1b — Mermaid in the text

1. **Renderer**: flowchart, sequence, class, state, entity-relationship and Gantt fixtures render to a vector image through the hidden web view; light and dark; with the network blocked; the source passed as data.
2. **Placement**, in this order of preference (`architecture.md` §7):
   1. a seam in the engine for rendered fenced blocks — if it needs a change upstream, describe it and **ask the product owner** before opening an issue, a pull request or a fork;
   2. an overlay on the block's frame;
   3. the inspector and the zoom window only.
3. Note the choice and what it means for `ux.md` §7; update that section.

### M1c — Claude Code CLI

Short runs with harmless prompts in a throwaway repository, the smallest model (`architecture.md` §11, §19):

1. **Subscription**: a headless run works with the CLI's own login and no API key; note what the environment needs for that.
2. **Markdown only**: find the CLI settings that let an order edit `*.md` inside one folder and nothing else, with no shell. Try to break out; note what holds.
3. **Pre-images**: decide how Runa gets the text of a file from before an order touched it.
4. **Streaming**: text and tool events arrive as they happen; the limit events for the usage rings are there.

## Decisions by the product owner (2026-12-20)

From the conversation in which the concept was written:

- **Name**: Runa, in the family of Sylvra and Mina.
- **Native Swift app.** No Tauri, no Electron.
- **The editor runs in the app's own process.** Git and the rendering of Mermaid may run as separate processes.
- **Live preview** is wanted; a full WYSIWYG editor is not needed.
- **Mermaid** is required.
- **Several repositories in one window**; no window per repository.
- **No folder of its own inside a repository** (the `.obsidian` problem).
- **Few features**: only what reading and editing specs needs.
- **Simple git**: commit and pull with rebase.
- **Notarized**, like its siblings: a missing notarization ruled out an existing app.
- **Built by Claude Code** from these specs.

Added the same day:

- **A terminal as in Sylvra**, to get to the command line quickly and to use Claude for tasks.
- **Claude in the app**: writing tools, and a chat to place orders such as writing a spec.
- **Claude through the local CLI, without an API key**, so the user's own subscription is used.
- **Worktrees are first class**: repositories are added, their worktrees show ad hoc (for example as a level below the repository) and can be chosen.
- **Worktrees are short-lived and must not need manual cleanup.**
- **Runa works out whether a change belongs in a worktree or directly on the current branch, and asks when in doubt.**

Later on the same day:

- **Runa can be the default app for `.md`.** A file outside the folders opens as in a simple Markdown app, with Claude and a terminal at the place of the file.
- **The usage rings show as in Sylvra and Mina**, also before the first run.

2026-12-21:

- **What only Runa does** comes first in the README and in the vision (`specs/projectidea.md` §1): the Markdown in a code repository, next to the code, changed and submitted like the code. Other Markdown tools keep documents.
- **Tidy up by itself**: a setting, off by default, so Runa asks first. When it is on, Runa removes its finished worktrees and the local branches that are merged and gone on the server, without a question, and tells what it removed. Runa looks also after each automatic fetch, because it can run for a long time without a restart. Rule 11 is "no full Git client": git that keeps a product owner's repository in order is allowed.

## Assumptions of the concept

Made while writing the concept, without a decision by the product owner. They are listed as open questions in [`projectidea.md`](projectidea.md) §10 and hold until answered: push as part of git, English UI, a public MIT repository, only `.md` and `.markdown`, the proposed colours and icon, documents opening editable. Two more that shape the daily use:

- **Autosave** instead of explicit saving (`architecture.md` §6.2).
- **Agents commit and push on `main` on their own** once lint and tests are green, as in Mina (`AGENTS.md`, *Git workflow*). This is about agents *building Runa*, not about Claude *inside Runa*, which never commits.
- **The rules for where a change goes** and **for cleaning up** (`architecture.md` §10.3, §10.4) are a first proposal.
- **An order may only edit Markdown** and run no commands (`architecture.md` §11.2).

## Decisions taken autonomously

Decisions made while building without the product owner present. Revisit when convenient.

Version 0.1 (2026-12-20):

- **M1a, editor engine: taken.** swift-markdown-engine 0.16.0 holds the round trip rule. A test types into the real engine and compares the bytes for samples (CRLF, byte order mark, tables, `[[a|b]]`) and for the specs of this repository. Typing in a document of 219 KB takes 12 ms for each key (median, release build).
- **The engine is a patched copy** in `Packages/swift-markdown-engine`. Version 0.16.0 changes text that the user did not change: `->` becomes an arrow, pasted text loses its indent, and `[[a|b]]` can lose `|b`. The engine has no setting for this. `RUNA-PATCHES.md` lists the patches. Next step for the product owner: decide if Runa proposes settings upstream.
- **List helper**: Return and Tab in a list or quote still continue or indent it. All other typed and pasted text goes in unchanged.
- **After *Take Theirs*** the user's text stays available until *Dismiss*, also after typing, a new change on disk, or a change of the document.
- **Frontmatter** does not go to the engine. The adapter cuts it from the text, shows it as a block above the text and adds it again to each edit. The source mode edits it.
- **CRLF**: a file with only CRLF is edited with LF and saved with CRLF. A file with mixed endings goes to the editor as it is.
- **M1b, diagrams: overlay.** The diagram lies over its code block and is fitted into the block's frame. The zoom window shows the natural size. No change in the engine is necessary.
- **Diagram page**: the web view loads a page without origin. Its content security policy permits no load. WebKit injects the bundled Mermaid 13.0.0.
- **Saving compares first**: Runa reads the file before it writes. If the file does not hold the text that Runa knows, the banner shows, also without a file event.
- **Links**: the engine opens each link with the system. Runa takes the click before the engine: ⌘-click follows a link, a plain click places the caret.
- **The breadcrumb is a bar above the document**, not in the toolbar. The toolbar has no room for it.
- **One main window** in 0.1. Files outside the folders have windows of their own.
- **Rename and new file use a small sheet**, not a row in the tree.
- **The ASD-STE100 skill** is a copy of danyuchn/asd-ste100-skill 0.4.1 in `.claude/skills/`, so that each agent has the same version.

Worktrees (M7, 2026-12-20):

- **Cleanup is stricter than the first proposal** (`architecture.md` §10.4). A new worktree does not count as merged. Merged work must also be on a remote. Markdown that git ignores holds a worktree. A process of the user in the folder holds it too.
- **No `git worktree prune`**: it would also drop the user's entries on a disk that is not connected.
- **The worktree of the open document is the current one**, also after a click on a file in another worktree.
- **Compare** shows one diff, not two columns.
- **The rules for an order in doubt**: a linked worktree with another session and a main working copy without a branch lead to the question.

Claude Code CLI (M1c, 2026-12-20, version 2.1.353, short runs with the smallest model in throwaway repositories):

- **Subscription: works.** Without `ANTHROPIC_API_KEY` the CLI uses its own login (`apiKeySource` is `none`).
- **Markdown only: holds.** `--restricted`, `--permission-mode dontAsk`, `--tools Read,Grep,Glob,Edit,Write` and allow rules for `*.md` and `*.markdown`. The CLI refused a text file, a Swift file, paths outside the folder (also to read), a path through a symbolic link, `.git/` and `.claude/`. It wrote the permitted Markdown file.
- **Consequence**: an order cannot change skills in `.claude/`. The CLI protects that folder. Such changes belong in the terminal.
- **Pre-images: from the tool events.** Each result of `Edit` and `Write` has `originalFile`, the text from before. It is `null` for a new file.
- **Streaming: works.** Text deltas, tool calls and the limits (`rate_limit_event`) arrive while the run continues. The 5-hour window is not in each report.

Claude (M9, 2026-12-20):

- **Question or Order is a switch.** Runa does not guess the kind of a message from its text.
- **The kind of a message stands in the message**, not in the system prompt. The CLI keeps the first system prompt for the whole session, so an order after a question was refused.
- **Own copies for the undo**: before an order, Runa copies the worktree's Markdown files into its own folder. The text that the CLI reports has only LF, so it cannot bring back a file with CRLF. A file that changed after the order stays as it is.
- **A proposal shows in a panel**, not between the lines: the editor engine has no place for it.
- **Claude's mark is on the file and beside the changed lines.** Runa compares the text with the text from before the last order. Lines that the user changes after the order get the mark too, until *Accept* or a commit. Removed lines show only in *Show Changes*.
- **An order on the default branch goes to a new worktree.** Runa cannot know that it will touch only the open document. The user can choose *Here* before sending.

Look (2026-12-20, product owner: "as beautiful as Sylvra", with the AI and user colours):

- **Own surfaces** in fjord tones for light and dark, instead of the system materials.
- **From Sylvra**: frames in the AI and user accents, the tab bar of the inspector, the split ✦ button, the filter at the top of the sidebar, settings in panes, Markdown in chat answers. Not taken: the handles at the edges of the columns. Runa has the system's buttons for both.
- **Undo reaches the file**: on macOS 27.3, AppKit does not report undo and redo to the app. Runa now passes them on. Before, the file kept the text from before the undo until the next key press.

Single files (2026-12-20):

- **A window for each file**, not a place in the sidebar. The library stays as the user made it. Before, Runa added the folder of such a file.
- **An order changes only the open file.** Beside it can lie anything, for example in the downloads. Checked with Claude Code 2.1.353, also for names with brackets, spaces and umlauts: it refused the file beside it.
- **Runa does not take over `.md`.** It registers as an alternate editor. The user makes it the default app in the settings or in Finder.
- **The usage request** is the same as in Sylvra and Mina, at most once in five minutes.

Terminal paths and files (M8, M10, 2026-12-20):

- **A ⌘-click in the terminal never starts anything.** Markdown opens in Runa, at the line if the text names one. Finder shows each other file. Only `http` and `https` links go to the browser. Other links do nothing.
- **Relative paths** start in the folder where the shell is now, then in the folder where the tab began.
- **No command for an empty folder.** The sidebar shows only folders with Markdown in them, so an empty one would not appear. A new file can have its folders in front of the name (`folder/name`).
- **Move** works by dragging onto a folder and with *Move to* in the context menu, inside one working copy. Runa does not change links that point to the file.
- **Shortcuts and menus**: SwiftUI updates a menu only when it opens. Runa updates the menus before each shortcut, or ⌘F would do nothing right after the launch.

Version 0.2 (2026-12-20):

- **Self-update from Sylvra and Mina**, with two changes: the daily check counts over launches, and Runa does not restart while a text is not saved.
- **0.2.0 is a notarized DMG, not a release on GitHub** (product owner). The self-update finds nothing until the first release is there. The first one is 0.2.5 (2026-12-20).
- **The DMG contains only the code for Apple silicon.**

Raw HTML (2026-12-20, product owner: yes to drawing the common tags, no web view):

- **HTML blocks use the path of the tables in the engine.** This keeps the patch small: the caret shows the source, and a new width draws the block again.
- **An image from the web shows as its name in a frame**, for example a badge. Runa loads nothing from the web.
- **Comments stay visible.** They can hold instructions for agents.
- **Markdown between two HTML blocks** (`<div align="center">`, an empty line, text) is not centred.

Changes, history and names (2026-12-20, wishes of the product owner):

- **The changes are a page over the editor**, not marks in it. The editor has no place for text that is gone.
- **The history is for one file and only to read.** Going back to an old version is not part of it.
- **Names**: *Ask* and *Change* instead of *Question* and *Order*, *Rewrite with Claude* instead of *Ask Claude About the Text*.
- **Two models**: Opus for the chat, Sonnet to rewrite text and for commit messages. A model that the user chose before stays for the chat.

Out of a worktree (2026-12-20, after the first real use):

- **Bring to main is not a merge.** The product owner asked how a change gets from the worktree to `main`. Runa puts it there without a commit, so the user looks at it and commits it. Merging branches stays in the terminal and on GitHub.
- **A bar in each worktree**, not only after it was made: it was not clear how to leave one.
- **A push asks** when Markdown is not committed. A push had published an empty branch, and the change was still only on the Mac.

A default branch that takes no direct changes (2026-12-20, on request of the product owner):

- **Runa asks, with a name**, before it makes a worktree. The first idea was to make it without a question.
- **The history counts as a hint** (80 % of 30 commits). A wrong guess costs one question, and the user can switch it off for the repository.
- **Runa resets `main` only after a yes**, and only for commits that are on the new branch.

The user is in control (2026-12-20, decision by the product owner):

- The state of branches, worktrees, commits and pushes must be clear at all times. Product owners who are not developers will also use Runa. This is product rule 15 in `AGENTS.md`.
- First steps: the state of the changes in the path bar, and a question before Runa makes or removes a worktree. Before, Runa removed finished worktrees by itself.
- *Back to main* and *Bring to main* had names that were too similar. They are now *Show main* and *Copy Changes to main*.

Git without an open document (2026-12-20, on request of the product owner):

- **A repository has a page.** The other way, a document of one repository with git buttons for a different one, would hide where a commit goes.
- **Fetch on a click**, for one repository or all. Then the product owner also wanted it without a click: at the start and every 15 minutes, as the one exception to product rule 4.

Pull requests (2026-12-20, on request of the product owner):

- **Created with the user's `gh`**, as Claude runs with the user's CLI: no credentials in Runa. GitHub only.
- **The draft by Claude needs a click**, as for commit messages (product rule 13).

Terminal like Sylvra's (2026-12-20, on request of the product owner): find, Claude tabs after a restart, a notification, all settings and the height of 400 pt. Not taken over: the custom tools and the panel with all commands.

Layout per screen setup (2026-12-21, on request of the product owner, as in Sylvra and Mina): the frame of the main window, the widths of the sidebar and the inspector, which of the two are open, and the height of the terminal.

- **A new setup changes only the split views.** Runa finds the `NSSplitViewItem`s of the open windows by their behavior (sidebar, inspector) and moves the dividers with `setPosition(_:ofDividerAt:)`. A new identity for the SwiftUI views (as in Sylvra) would lose the editor's undo, the focus and the state of the panels.
- **Runa removes SwiftUI's own sidebar width** (`NSSplitView Subview Frames main, …`) before it builds the columns. Otherwise the width of the last setup wins.
- **Two details of AppKit that Apple does not document:** the key of the sidebar width and the split views that SwiftUI makes. Check both with each new major release of macOS (last checked on macOS 27.3). Without the split views, Runa logs an error and keeps the widths.
- **The timing rules stay in the app target without tests** (`DisplaySetupMonitor`): they are glue to AppKit's notifications and windows, taken over from Sylvra. An error there changes only the layout.
- **The inspector of the main window opens as it was in this setup.** Before, it was always closed at the start. A window of a file keeps its own frame and opens without the inspector.

The `runa` command (2026-12-22, on request of the product owner):

- **A shell script in the bundle and a URL scheme**, not a compiled tool as in Sylvra. The command only tells the app what to show, and `open` does that without a second program to sign.
- **The command only shows.** It has no option for an order, a git action or a writing tool: orders come only from what the user typed (product rule 9).
- **No menu item installs the command yet.** The README gives the `ln -s` line. A link in `/usr/local/bin` can need the administrator's password.
- **A name wins over a line and a heading.** If a folder with the name `notes:12` or a file with the name `b#c.md` exists, Runa opens it. Only without such a name, `:12` is a line and `#c.md` is a heading.
- **Not tested: the start of Runa by the command.** The check used a running test copy. The start goes through the same `OpenRequest`.
- **The skill `runa-show` is installed by the user**, as in Sylvra: *Settings → Claude → Use from Claude Code*. It lies in `~/.claude/skills`, which is the folder of Claude Code, not a folder of the user's documents (product rule 2). Runa writes there only on a click.
- **Runa asks with an alert of the app, not of a window**, to update a skill that is out of date. Runa can start with only a window of a file, so no window is sure to exist.
- **Tests and screenshots write the skill into their own folder** (`RUNA_SUPPORT_DIRECTORY`), never into `~/.claude`.
- **Runa asks before it adds a folder from a `runa://` URL.** Also `runa .` in a terminal asks one time for a new folder: Runa cannot know who sent the URL.
- **Runa asks to update the skill only at a start without a file or a folder.** The question must not lie in front of a file that the user asked for. The next plain start asks.
- **`Remove` moves the skill to the Trash** (product rule 3): the user can have changed the file.
- **The `runa` command has tests** (`RunaCommandTests`): they run the script with a fake `open` and read the URL with `OpenRequest`.
- **Runa's questions as alerts do not stop its other work.** `runModal()` in a job of the main actor stops saving and the chat until the answer. `NSAlert.answer()` lets the run loop start the alert. Requests of other programs to open something wait in one line (`AppModel.open(later:)`), so only one question shows at a time.
- **In a linked worktree, the question shows the main worktree**, because Runa adds the main worktree. Runa reads it from the `.git` file, without a git call.
- **An update of the skill moves a different installed skill to the Trash first.** Runa cannot know if the user changed it.
- **Runa remembers the last 8 skills that it asked to update.** Two copies of Runa (in `/Applications` and a build) have different skills and must not ask in turns.
- **`--help` wins over each other argument**: the command then opens nothing.
- **Product rule 2 names the skill as the one exception**, as the README does.
