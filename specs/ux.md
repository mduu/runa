# Runa — UX

Status: concept. The colours (§3.1) are a **proposal** until the product owner has decided; the app icon's direction is chosen (§18).

## 1. Design intent

**Clear to read, quick to change.**

The interface steps back so the document comes forward. Every decision is checked against one question: *does this get me to the right text faster, and does it stay out of the way while I read?*

- **Reading first**: a document looks like the finished page. Chrome is quiet; the text has the room.
- **Calm**: generous spacing, restrained colour, no visual noise, nothing that moves without a reason.
- **Always clear where you are**: repository, worktree and branch of what you read are in view at all times.
- **The user is in control**: the state of each change (saved, committed, pushed, on which branch) is in view at all times, in words that a product owner understands. Runa never commits, pushes, merges or makes a worktree without the user's yes. What Runa does by itself, it says.
- **Explorable**: few concepts (repositories, worktrees, files, a document; Claude and the terminal beside them). Every action is visible as a control or a menu item; shortcuts only repeat it. Icons have tooltips. Empty states explain in one sentence and offer the first action.
- **Safe to try**: nothing is destructive without a way back (undo, the Trash, a banner instead of an overwrite).
- **Native**: follows Apple's Human Interface Guidelines (§2).

## 2. Apple HIG and deviations

Runa follows the **Human Interface Guidelines** by default: sidebar / content / inspector layout, toolbar, menus and keyboard shortcuts, system materials, SF Symbols, standard controls, Settings window.

We deviate **only with a clearly documented reason**. Every deviation is listed here:

| Deviation | Why |
|---|---|
| Brand colours beyond the system accent colour | Recognizability within the family (Sylvra, Mina). The system accent is still respected for standard controls where possible. |
| Markdown syntax that shrinks away from the caret instead of plain text | The core of the app: a spec should read like the finished page while staying plain Markdown. |
| Multi-hue AI gradient (the family's AI accent) | AI-written text must be recognizable at once and never be taken for the user's or the file's own. |
| Own surfaces instead of the system materials for the window, the sidebar and the inspector (as in Sylvra) | The materials take the colour of the desktop picture. Runa looks the same on each desktop, in light and dark. |
| Own *About Runa* window instead of the standard panel (as in Sylvra) | Room for the licence texts of bundled open-source software. Same look as Sylvra and Mina, also the slow movement of the light behind the icon while the window is open. It stands still with *Reduce Motion*. |

## 3. Visual language

### 3.1 Colour system (proposal)

A cool, quiet base with one warm accent: **fjord and ember**. Hex values are sRGB.

| Token | Role | Light | Dark |
|---|---|---|---|
| `brandPrimary` | Key actions, active states, links in documents | `#1E6E78` Fjord | `#7CCAD1` Glacier |
| `brandSecondary` | Subtle fills | `#7CCAD1` Glacier | `#1B4F57` Deep Fjord |
| `brandTint` | Hover backgrounds, empty states, banners | `#E2F1F2` Mist | `#12343A` Night Fjord |
| `accentEmber` | The one thing that needs attention: changed-on-disk banner, conflict, unpushed work | `#A8500E` Ember | `#F2B36B` Glow |
| `canvasDeep` | Brand backgrounds (empty window, About) | `#0C2327` | `#07171A` |

`selectionFill` `#1E6E78` with `selectionText` `#FFFFFF` and `selectionDetail` `#DDEEF0`: the selected row of a list that is not a system list (⌘K, the history). The same in light and dark. Each text colour on it has at least 4.5:1, and each other colour of the row turns into `selectionDetail`.

System accent colour (`App/Assets.xcassets/AccentColor`): `#1E6E78` light, `#1F7782` dark, so white text on a selected row keeps at least 4.5:1.

Rules:

- **Surfaces** are Runa's own, as in Sylvra: `surfacePrimary` (window and document, `#FBFDFD` / `#0A222A`), `surfaceSidebar` (sidebar and inspector, `#F0F6F7` / `#081B21`), `surfaceElevated` (cards, fields, panels, `#FFFFFF` / `#13323A`) and `hairline` (frames, `#D5E3E5` / `#234B54`). The system materials take the colour of the desktop picture, so the same window looked brown on one Mac and grey on the next.
- **Text** comes from the system semantic colours; brand colours are used sparingly on top.
- **Ember is rare**: at most one ember element in view that asks for a decision.
- **Git state colours** are muted, never neon: modified (amber), new (green), deleted (red), conflicted (red, stronger). Colour is never the only signal: each state also has a letter or symbol (§5).
- **Diff colours** in the commit sheet: low-saturation green and red backgrounds.
- **AI accent**: the family's subtle multi-hue gradient (violet → indigo → teal, as in Sylvra), reserved **exclusively** for what Claude wrote: proposals, chat answers, files changed by an order and not yet committed. It is a thin frame in the gradient around a light tint (`claudeCard`), and the fill of the one ✦ button in the toolbar.
- **User accent** (green `#2BB673` / `#5ED89A` → turquoise `#17A2B8` / `#4CC9D9`, as in Sylvra): what the user writes. Messages to Claude (`userCard`), the fields for them and the commit message (`userField`, stronger with the focus). Together, the two accents show at a glance who said what. Search, filter and name fields stay plain.
- **Worktree marks**: the main working copy is plain; a linked worktree has a small branch symbol; one made by Runa a quiet tint, so it is clear which ones will tidy themselves away.
- Every text colour reaches at least **4.5:1** on its background, in light and dark.
- All tokens live in `DesignSystem`. Feature code never uses hard-coded colours.

### 3.2 Appearance

- **Auto / Light / Dark**: follows the system by default; can be overridden in the settings and in the *View* menu.
- Both appearances are designed with equal care. Diagrams are rendered for the appearance they are shown in.

### 3.3 Typography and iconography

- **Document text**: the system font by default; font and size are settings. Headings by weight and size, few sizes.
- **Code**: SF Mono (configurable).
- **Reading column**: about 720 pt wide by default, centred; the width is a setting. Wide tables may break out to the full width.
- **UI**: SF Pro, SF Symbols in a consistent weight.

### 3.4 Motion

Animations are used where they **help to understand** what happened, never as decoration. Short, interruptible, and off with Reduce Motion.

**Nothing loops for long.** While something runs (a pull, a long search), its state shows as a symbol and a quiet step indicator, not as an endless animation.

Examples:

- A file changed on disk and reloads: the changed paragraphs flash softly once.
- A diagram arrives: it fades in over its code.
- Committing: the ticked files leave the list, the badge in the sidebar counts down.
- The caret enters an element: its syntax grows in; it shrinks again when the caret leaves.
- A proposal arrives: the new text streams in beside the old, in the AI accent.
- A worktree appears or goes: its row slides in or out of the sidebar.

## 4. Window layout

A two-column `NavigationSplitView` with an optional inspector and a bottom terminal panel.

Toolbar:
`[Sidebar] [‹ ›] file.md   [Live | Source] [Lock]   [Commit 3] [Pull ↓2] [Push ↑1]   [◎ usage] [✦ ▾] [>_] [Inspector]`

- **Left — where you are**: sidebar toggle, back and forward.
- **Above the document — where you are**: repository, worktree and folder as a breadcrumb bar. The name of the file stands only in the title. A small arrow beside the repository opens its page on the web, and a small button copies the name of the branch. The worktree part is the switcher (§14).
- **Right — what you do**: the mode, the lock, Claude (writing tools and the chat), the terminal, then git for the current worktree, with counts, and the Claude usage rings. Git buttons that have nothing to do are quiet, not hidden.

```mermaid
flowchart LR
    subgraph Sidebar["Library (sidebar)"]
        direction TB
        s1["Repository"] ~~~ s2["Worktrees: branch, changes"] ~~~ s3["Tree of Markdown files"] ~~~ s4["Filter"]
    end
    subgraph Document["Document"]
        direction TB
        d1["Banner (only when needed)"] ~~~ d2["Text in a reading column"] ~~~ d3["Diagrams in place"]
    end
    subgraph Inspector["Inspector (optional)"]
        direction TB
        i1["Outline"] ~~~ i2["Claude: chat and orders"]
    end
    Terminal["Terminal panel (tabs, toggle)"]
    Sidebar -- "select file" --> Document
    Inspector -- "jump, propose, change" --> Document
    Document ~~~ Terminal
```

- **A file outside the folders** has a window of its own: the document, the inspector and the terminal. There is no sidebar, no breadcrumb and no git. The title shows the name and the folder. Toolbar: `file.md   [Live | Source] [Lock]   [◎ usage] [✦ ▾] [>_] [Inspector]`. The menus act on the window in front.
- **One document per window.** More windows and native window tabs (⌘T) for side by side. No tab bar of our own in V1.
- **Remembered**: expanded nodes, the open document and its position, per window.
- **Remembered per screen setup** (the laptop alone, the laptop with a monitor, two monitors …): the frame of the main window, the widths of the sidebar and the inspector, which of the two are open, and the height of the terminal. When the user connects or disconnects a monitor, Runa applies the layout of the new setup. A new setup starts with the values of the last one, but without a window frame. A window of a file keeps its own frame.

## 5. Library (sidebar)

- **Repository row**: its name. Collapsible. A plain folder (no git) shows only its name and its tree.
- **Worktree rows** below it, one per worktree, the main working copy first: branch (or the worktree's name when detached), a badge with the number of changed Markdown files, `↑n ↓n` when ahead or behind. The current one is marked. A closed repository with several worktrees shows the branch and the badges of the current one. A repository with only its main working copy shows no extra level: the tree hangs directly below the repository row, which then carries branch and badges itself.
- **Expanding a worktree** shows its tree. Only the current worktree is expanded by default.
- **A click on a repository or a worktree** opens its page in place of the document: the state of its changes with the buttons for the next step (§9), the changed files, and `New File…`. The toolbar, the menus, the terminal and Claude then work there, without an open document. *Back* goes to the last document. The arrow only opens and closes the row.
- **Check All Servers** (⟳ at the foot) asks the servers of all repositories for new commits. Nothing else changes.
- **File tree** below it: folders and Markdown files; `README.md`, `AGENTS.md` and `CLAUDE.md` of a level sort first, then folders, then files by name.
- **State marks** at the right edge of a row: `M` modified, `A` new, `D` deleted, `!` conflicted, in the git state colours. A folder shows a dot when something inside changed.
- **Filter field** at the top: narrows all trees to matching names while it has text.
- **Add Folder…** as a `+` at the foot and in the File menu; folders can also be dragged in from Finder.
- **Context menu** on a file: Open in New Window, Rename, Move to Trash, Reveal in Finder, Copy Path (relative / as `@path` / absolute), Open in Terminal. On a worktree row: Make Current, New File, New Folder, Commit…, Pull, Push, New Terminal Tab Here, Open in Claude Code, Reveal in Finder, Remove Worktree…. On a repository row: New Worktree…, Where Changes Go ▸ (Ask / Always a Worktree / Always Here), Reveal in Finder, Remove from Runa.
- **Order of the folders**: by name, or the user's own order. The button at the foot of the sidebar and the context menu change it. Dragging a repository onto another one, *Move Up* and *Move Down* switch to the own order.
- **A folder that is gone** (unmounted, deleted) stays listed, greyed, with *Locate…* and *Remove*.

## 6. Document

- **Live preview** is what opens. Clicking into the text places the caret; the syntax of that element shows (`## `, `**`, the link's URL), everything else stays rendered.
- **Source** (toolbar switch, ⌘/): the plain text, monospaced. The caret keeps its place when switching.
- **Lock** (toolbar, ⌥⌘L): read-only; the caret is hidden, selection and copy still work. A locked document says so in the toolbar, nowhere else.
- **Saving is silent.** No "edited" dot to worry about, no dialog on close. The git mark in the sidebar shows that the file differs from the last commit.
- **Banners** sit above the text as cards with an ember frame, one at a time:
  - *Changed on disk while you were editing* — `Show Changes` · `Keep Mine` · `Take Theirs`
  - *Deleted on disk* — `Save Again` · `Close`
  - *Not UTF-8, opened read-only*
- **Find** (⌘F): the standard find bar, with replace.
- **Links**: ⌘-click or a click in a locked document follows a link; a plain click in an editable document places the caret. The target shows as a tooltip.
- **Task lists**: a click on the box toggles it. Not in a locked document: locked means no change.
- **Frontmatter** shows as a small quiet block at the top, collapsed to one line, expandable.
- **Tables** are shown as tables; putting the caret into one shows its source.

## 7. Diagrams

- A `mermaid` block shows as its **diagram, in place**, fitted into the frame of the block. Hovering shows two small buttons: *Zoom* and *Edit Source*.
- **Editing**: the caret in the block (or *Edit Source*) shows the code; leaving it shows the diagram again, re-rendered if the code changed.
- **While rendering** the first time: the code stays visible, then the diagram fades in. No spinner for a render under half a second.
- **Zoom**: a window of its own with the diagram, pinch and scroll to zoom, drag to pan, *Fit*.
- **An error** leaves the block as code with the renderer's message below it, in the secondary text colour.

The diagram lies over its code block and fits into the block's frame (`architecture.md` §7). A block with few lines can show a small diagram. *Zoom* or a double-click shows it at its natural size.

## 8. Finding

- **⌘K** — a palette in the middle of the window. Empty: the recently opened files. Typing: files of all repositories by name and path, from each repository's current worktree (repository and worktree shown quietly beside the name; the same file in other worktrees folds below it), then commands (*Add Folder…*, *Commit…*, *Switch Worktree…*, *Ask Claude…*, *Toggle Source* …). ⏎ opens, ⌘⏎ opens in a new window.
- **Search in all folders** (⇧⌘F): the sidebar turns into the result list, grouped by folder and file, each hit with its line and the match marked. Selecting a hit opens the file at that line with the match highlighted. Esc or clearing the field brings the tree back.
- **Outline** in the inspector (⌥⌘0): the headings as a tree. The one `#` heading at the top is the title. A chevron collapses a section and shows how many headings it hides; a button collapses all parts. The section of the caret, or of the heading the user went to, has the selection fill; the headings above it are in the brand colour, and a line under the title names the path. An icon tells what a section holds: a part (folder), a diagram (blue), a table (rose), open tasks with *done/all*, all tasks done (green check), else text. Not violet: that is the colour of AI content. A click jumps.
- **Back and forward** (⌃⌘← / ⌃⌘→) through visited files and positions.

## 9. Git

- **The state of the changes** is always at the right end of the path bar: three dots (saved, committed, pushed) and the first open step in words, for example *2 files not committed* or *All pushed*. A click shows each step with one sentence and the button for it. On a branch, it also says that the changes are not in the default branch until somebody merges them.
- **Toolbar buttons** act on the worktree of the open document or page; the same commands are in the folder row's context menu and the *Repository* menu.
  - `Commit 3` — the number of changed Markdown files. Opens the commit sheet.
  - `Pull ↓2` — commits behind, as of the last look at the server. Without a number it still pulls.
  - *Check the Server for New Commits* (menu, page, state of the changes) looks without a pull. The time of the last look stands beside the state.
  - `Push ↑1` — commits ahead. Quiet when there is nothing to push.
- **Commit sheet**:
  - left: the changed files with checkboxes. Changed Markdown files on top, ticked. Below, folded: *Other changes (12)*, not ticked.
  - right: the changes of the selected file as a diff.
  - bottom: the message (first line is the subject), `Commit` (⌘⏎) and `Commit and Push`.
  - `Commit` is off without a message or without a ticked file.
- **Pull with other changes in the working copy**: a sheet explains that git cannot rebase with uncommitted changes and offers `Commit…`, `Pull with Autostash` and `Cancel` (the default).
- **Rebase stopped on a conflict**: the folder row shows *Rebase in progress* in ember; conflicted files carry `!`. A banner offers `Abort Rebase` and `Open in Terminal`. Commit, pull and push are off until it is over.
- **Errors** show git's own message in a sheet, with `Open in Terminal`. Nothing is retried by itself.
- **A plain folder** has no git controls.

- **A push that would leave changes behind** asks first: `Commit and Push…`, `Push Without Them` or `Cancel`. It asks for Markdown files that are not committed, and for a new branch without a commit.

- **Pull request**: after a push in a repository that takes changes only through a branch, a sheet asks for one. It has the title, the description, *Not ready for review* and ✦ *Draft*. `Not Now` is always there. At the end it shows the link with `Copy Link` and `Open on GitHub`.
  - Later, the link and a copy button stand in the bar of the worktree, in the state of the changes and in the menus. Without a pull request, `Create Pull Request…` is there. It says `Push and Create Pull Request…` if it has to push first.

### 9.1 Changes and history of a file

- **Changes** (± in the toolbar, ⌥⌘D) lays a page over the editor: the document with everything since the last commit. A new passage has a green tint, a removed one is red and struck through, a changed one is amber, with the old and the new words in it. A sign beside the passage repeats the colour.
- **Parts without a change are closed** to one line with the last heading in them. A click opens the part.
- **On top**: how many passages are new, changed and gone, `↑` `↓` to the next change, `Done` (Esc). On the right, a narrow bar shows all changes of the document. A click goes there.
- **Edit Here** on a passage goes back to the editor at this place.
- The page stays on when the user opens a different file.
- **History** is a tab of the inspector (⌥⌘Y): the commits of the file by day, with author, time and lines. A commit that is only on this Mac says *Not pushed*. A small cloud marks a commit that the server has, as of the last contact. Without a server, there is no mark. A house with the name of the default branch (`main`, `master` …) stands at its newest commit in the list: all commits above it are not in that branch. If it stands at a different commit on the server, there are two such marks. If the default branch has newer commits of the file, a line on top says how many. A click shows what the commit changed, on the same page. *Current Changes* stands on top.

## 10. Files

- **New File** (⌘N): a small sheet asks for the name, and `.md` is added if it is missing. Folders in front of the name (`folder/name`) are made with the file. Then the empty document opens with the caret in it.
- **Rename**: ⏎ on a selected row, inline.
- **Move**: drag a file onto a folder of the same working copy, or use *Move to* in the context menu. Not between working copies in V1.
- **Move to Trash** (⌘⌫), with undo.

## 11. Keyboard

| Shortcut | Action |
|---|---|
| ⌘K | Open file or run command |
| ⇧⌘F | Search in all folders |
| ⌘F | Find in the terminal while it has the keyboard, else in the document |
| ⌘/ | Live preview ⇄ Source |
| ⌥⌘L | Lock / unlock |
| ⌃⌘S | Toggle sidebar |
| ⌥⌘0 | Toggle inspector (Outline, Claude) |
| ⌃⌘← / ⌃⌘→ | Back / forward |
| ⌘N | New file |
| ⌘O | Open a file |
| ⇧⌘O | Add folder |
| ⌘S | Save now |
| ⌘W | Close the window |
| ⌥⌘C | Commit… |
| ⌥⌘X | Pull |
| ⌥⌘P | Push |
| ⇧⌘R | Reveal in Finder |
| ⌥⌘D | Changes since the last commit |
| ⌥⌘↑ / ⌥⌘↓ | Previous / next change |
| ⌥⌘Y | History of the file |
| ⌃` | Toggle terminal panel |
| ⌃⇧` | New terminal tab |
| ⌘J | Rewrite the selection or the section with Claude |
| ⌥⌘J | Toggle the Claude chat |
| ⌥⌘W | Switch worktree |
| ⌘B / ⌘I | Bold / italic |
| ⌘+ / ⌘− / ⌘0 | Text size |

The sidebar is fully usable with the arrow keys; ⏎ renames, Space or → opens.

## 12. Settings

One window, few panes:

- **General**: appearance; open documents in *Live Preview* or *Source*; open documents locked (off by default); *Markdown files open with* `Use Runa`, with the name of the app that opens them now; terminal app.
- **Text**: font, size, code font, reading column width.
- **Claude**: found CLI and login state, the model for the chat (Opus) and the one to rewrite text and for commit messages (Sonnet), answer language, what an order may touch (shown, not editable in V1). *Use from Claude Code*: the path of the `runa` command, and the skill `runa-show` with its state (*Not installed*, *Installed*, *Out of date*) and `Install` (*Installed*: `Install Again`, *Out of date*: `Update`) · `Remove`. If the installed skill is out of date after an update of Runa, Runa asks one time at a start without a file: `Update` · `Later`. `Remove` moves the skill to the Trash. `Update` and `Install Again` move a different installed skill to the Trash first.
- **Worktrees**: *Tidy up by itself* (off: Runa asks first); where Runa keeps its own; the default for *Where Changes Go*; the list of Runa's worktrees, with buttons to look for finished ones and to remove them.
- **Terminal**: shell, font size, Option key as Meta, external terminal app (also one that is not in the list).
- **Updates** (in *General*): look for updates once a day. *Runa → Check for Updates…* looks at once.

A new version shows as a card in the corner of the main window, with its changes: `Install and Restart` · `Later` · `Skip This Version`. After *Later*, a button in the toolbar opens the card again.

## 13. States

- **No folders yet**: the window explains in one sentence what Runa does and offers `Add Folder…`; a folder can be dropped anywhere on the window.
- **Folder without Markdown**: the folder row with *No Markdown files* and `New File`.
- **No document selected**: a quiet hint with ⌘K.
- **Git not installed**: no git controls; one line in the settings says why and how to install it.
- **Claude Code not installed or not logged in**: the Claude button stays, quiet; its menu explains in one sentence and offers *Open Terminal to Log In*. Nothing else in the app changes.
- **A worktree vanished** while its document is open: the text stays on screen with a banner, as for a deleted file (§6).
- **Working**: while a git action runs, a ring turns in steps in its toolbar button and in the state of the changes, which also names the action and counts the seconds (*Pushing… 4s*). `Stop` is beside the state and in the *Repository* menu. The toolbar does not move. After it, the state shows a check mark for a moment (*Pushed*). The sheets for commits and worktrees use the same ring. Violet stays for Claude.

## 14. Worktrees

- **Always in view**: the breadcrumb's worktree part shows `branch` (and a mark when it is a worktree of Runa's). The window title carries it too, so two windows of the same file in different worktrees can be told apart.
- **Switching** (breadcrumb menu, *Make Current* in the sidebar, ⌥⌘W): lists the repository's worktrees by branch. Picking one makes it current and opens the same path there if it exists, else its `README.md` or nothing. Opening a document in another worktree makes that worktree current too.
- **The same file elsewhere**: the breadcrumb menu marks worktrees in which this file differs; *Compare with* shows the difference, like the commit sheet.
- **A protected default branch** (`architecture.md` §10.6): a sheet asks before Runa makes a worktree. It says why, suggests a name and shows the branch. `Create Worktree` is the default, `Stay on main` is beside it. The rule for each repository is in the context menu of its row: *Direct Changes on the Default Branch*.
- **A change needs a place.** Typing on a different branch needs none. For an order (§15), Runa decides by the rules of `architecture.md` §10.3 and shows the decision before it starts, as one line above the chat field: *In a new worktree `runa/export-spec`* or *Here on `feature/export`*, with *Change*. Only when in doubt it asks first, in a sheet:

  > **Where should this change go?**
  > Runa is not sure: `specs/export.md` has uncommitted changes.
  > `New Worktree` · `Here on main` · ☐ Remember for this repository

- **After an order in a new worktree**, Runa makes that worktree current, so the result is what you see.
- **In each linked worktree**, a bar above the document says that its changes are not in the main working copy. `Show main` goes to the main working copy, and the changes stay in the worktree. `Copy Changes to main…` shows the files, then puts them into the main working copy without a commit and opens the changes there (`architecture.md` §10.5). A bar there says where they came from, until the commit.
- **Runa asks before it tidies up.** When a worktree of its own is finished (merged, or empty), a bar names it and offers `Remove Worktree` and `Keep`. After `Keep`, Runa does not ask again. The same list is in the settings.
- **Tidy up by itself** (a setting, off by default): Runa does not ask. It removes its finished worktrees, except the kept ones, and the local branches that are merged and gone on the server. A bar names what it removed, with the repository of each branch, until the user clicks `OK`.
- **Something would be lost**: Runa never removes such a worktree by itself. After a week unused it shows a quiet ember mark on the row; *Remove Worktree…* lists the uncommitted files, the ignored Markdown files and the unpushed commits, and asks.
- **Foreign worktrees** look the same but carry no tint; *Remove Worktree…* is available on a click and says that Runa did not make it. Git refuses if files would be lost.

## 15. Claude

Everything Claude wrote carries the AI accent; everything the user tells Claude is written into a field with the user accent.

### 15.1 Writing tools

- Select text (or put the caret into a section) and press ⌘J, use *Rewrite with Claude…* in the ✦ menu or the context menu: *Rephrase*, *Shorter*, *Clearer*, *Fix Spelling and Grammar*, *Translate to German / English*, or a free instruction in a field.
- **The proposal appears in a panel** at the bottom of the document: the original struck through quietly, the new text below it in the AI accent, streaming in. A small bar offers `Accept` (⌘⏎) · `Dismiss` (Esc) · `Try Again` · `Refine…`.
- Nothing is in the file until `Accept`. Accepting is one undo step.
- In a locked document the tools are off.

### 15.2 Chat and orders

- **In the inspector**, as a tab beside *Outline* (⌥⌘J, or a click on ✦ in the toolbar; its arrow has the writing tools and *Open in Claude Code*). The tabs are the family's `SectionTabBar`. On top: the repository and worktree it works in. Below: the conversation; at the bottom the field (user accent) with model and language as small menus.
- **What it knows** is shown as chips above the field and can be removed: the open document, and the selection that the user adds with `+`.
- **A question** is answered in the chat. File names and headings in the answer are links.
- **Ask or Change** is a switch below the field. Runa does not guess: with *Ask*, Claude cannot change a file. In the specs, a message with *Ask* is a question, and one with *Change* is an order.
- **An order** makes Claude change files. Above the field, the place of the change is shown before sending (§14). While it runs: what Claude is doing in a line (*reading `architecture.md`*, *writing `specs/export.md`*), and `Stop`.
- **When it is done**: a summary card in the chat lists the changed and new files; a click opens one. The file carries ✦ in the sidebar and a card above the document (`Show Changes`, `Accept`) until it is accepted or committed. A thin bar in the AI colours stands beside each changed line, in *Live* and in *Source*. The card offers `Review Changes` (the commit sheet, these files ticked), `Undo This Change` and, in a new worktree, `Discard Worktree`.
- **Delete a chat** with the bin below the field, after a question. The copies for *Undo This Change* go with it.
- **Claude never commits.** The way on is the user's: review, commit, push.
- **Usage**: the rings in the toolbar show what is left, as in Sylvra and Mina: the 5-hour window (outside), the week, and the week of Fable when Claude Code reports it. They have the AI colours, ember at 20 % or less, and red below 10 %. A click shows the numbers, the reset times and *Update*. The rings are there from the start (`architecture.md` §11.1).
- **In the window of a single file** the chat is about this file only. An order shows *Changes only `file.md`* instead of a place.

### 15.3 In other places

- **Commit sheet**: ✦ *Draft* beside the message field writes a message from the ticked changes; it stays editable and is marked until edited.
- **Bigger jobs**: *Open in Claude Code* (Claude menu, worktree context menu) opens a terminal tab with `claude` in the current worktree.

## 16. Terminal

- **A panel at the bottom** of the window, toggled with ⌃` or the `>_` toolbar button; its height is remembered.
- **Tabs**: each shows repository and worktree. `+` opens a tab in the current worktree; the arrow beside it lists the other worktrees and *Claude Code Here*.
- **Follows nothing by itself**: a tab stays where it was started when the document or worktree changes. A quiet hint in the tab bar offers *New Tab in `<current worktree>`* when the open document lies elsewhere.
- **Paths** printed in the terminal: a ⌘-click opens Markdown in Runa, at the line if there is one (`specs/ux.md:12`). Finder shows each other file. A bare name such as `README.md` works too, but has no underline.
- **↗** opens the tab's folder in the external terminal app. The settings have the shell, the size, the Option key and the external app, also one that is not in the list.
- **⌘F** searches the terminal while it has the keyboard, else the document.
- **Claude after a restart**: a tab with Claude Code comes back when Runa starts. It shows its folder with `Continue` and `Close`. `Continue` runs `claude --continue`. With more Claude tabs in the same folder, it runs `claude --resume`, and the user chooses the conversation. No process runs before that click. The window of a single file forgets its tabs.
- **Claude waits**: the tab gets a dot. If a different app is in front, macOS shows a notification with the name of the folder. A click opens the tab.
- The panel opens 400 pt high: Claude Code leaves out status lines in a lower one.
- The terminal keeps the keyboard while it has the focus: Runa's single-purpose shortcuts (⌘K, ⌃`) still work, text shortcuts go to the shell.

## 17. Accessibility

Take the cheap wins: labels on every control, full keyboard access, adjustable text size, Reduce Motion, sufficient contrast. Where accessibility conflicts with functionality or ease of use, functionality wins for now.

## 18. App icon

**Chosen direction** (product owner, 2026-12-20): [`design/app-icon-reference.png`](design/app-icon-reference.png).

A dark slate tile with one sign carved into it as a V-groove: the letter **R** in the shape of the rune *Raidō* (ᚱ, "journey"), with an ember glow inside the cut. Fjord tones for the stone, ember for the glow: the same two families as the colour system (§3.1).

The reference is a flat picture with its own dark background and rounded corners. The real icon is built as an Icon Composer file (`App/AppIcon.icon`), as in Sylvra and Mina, from separate full-bleed layers; the system adds the shape, the highlights and the dark and tinted variants:

| Layer | Content |
|---|---|
| Background | The slate surface alone, edge to edge, no rounded corners, no sign |
| Groove | The carved R: its bevelled walls and inner shadow, on transparency |
| Glow | The ember light in the cut and its soft spill, on transparency |

The layers are in [`design/app-icon/`](design/app-icon/), 1024 × 1024 each: `layer-1-background.png`, `layer-2-groove.png` and `layer-3-glow.png` (both with transparency), and `preview-flat.png`, the three put together. In the reference the sign fills about 70 % of the tile's height; in the layers it fills about half of the canvas, so groove and glow are scaled up together in Icon Composer (about 1.35×).

Keep the sign plain and abstract: one letter, no rows of runes, no historical symbols that carry other meanings.
