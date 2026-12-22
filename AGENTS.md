# AGENTS.md

Guidelines for AI coding agents (Claude Code, Codex, Copilot, …) working on this repository.

## Project

**Runa** is a native macOS app to find, read and edit the Markdown that steers agentic coding (specs, `AGENTS.md`, skills, docs) across several repositories and their worktrees in one window: a tree of Markdown files per worktree, a live preview editor, Mermaid diagrams, Claude through the user's local Claude Code CLI (writing tools, a chat to place orders), a terminal panel, and just enough git (status, commit, pull with rebase, push, worktrees). It is *not* a notes app, *not* a Git client and *not* an IDE. It is the sibling of [Sylvra](https://github.com/mduu/sylvra) and [Mina](https://github.com/mduu/mina) and follows their conventions. Read these before making non-trivial changes:

- `specs/projectidea.md` — vision, core features, non-goals and open questions
- `specs/architecture.md` — modules and dependency rules, documents and the editor, diagrams, git, worktrees, Claude, the terminal, CI and release
- `specs/ux.md` — layout, interactions, colour system, keyboard, states
- `specs/roadmap.md` — milestones, decisions by the product owner and decisions taken autonomously; `specs/backlog.md` — ideas not scheduled

The project is being built, milestone by milestone (`specs/roadmap.md`). If a change contradicts the specs, point it out and update the spec in the same change (or ask first if it is a product decision).

## Language

- Everything in the repository is **English**: code, comments, commit messages, docs, UI strings (localizable via String Catalogs).

## Writing style: ASD-STE100

Write in **Simplified Technical English** (ASD-STE100). Use the skill [`asd-ste100`](.claude/skills/asd-ste100/SKILL.md) for each text that you write or change. If your tool does not load skills by itself, read that file first.

| Text | Mode of the skill |
|---|---|
| UI strings, error messages, agent instructions (`AGENTS.md`, skills, prompts for Claude), procedures | **Strict** |
| README, specs, doc comments, commit messages, pull requests, reports to the user | **STE-flavored** |

- Use active voice and simple tenses. Put one idea in one sentence: 20 words or fewer for an instruction, 25 or fewer for a description.
- Use one name for one thing in all texts. The names are in `specs/architecture.md` §4 and `specs/ux.md`.
- Do not use semicolons, phrasal verbs or marketing adjectives. Do not promise more than the app does.
- Keep each hedge and each condition. Do not change "may fail" to "fails".
- Answers in a different language (for example German) follow the same rules for structure.
- Check new docs with `python3 .claude/skills/asd-ste100/scripts/ste-lint.py --disable synonym-rotation <file>`.
- Do not rewrite existing specs only for style. Apply the style when you change a section.

The skill is a copy of [danyuchn/asd-ste100-skill](https://github.com/danyuchn/asd-ste100-skill) 0.4.1 (commit `d0840dc`, MIT). It does not contain the official ASD dictionary. Do not claim full ASD-STE100 compliance.

## Tech stack

- Swift 6 with strict concurrency checking; no warnings in new code.
- SwiftUI first; AppKit via `NSViewRepresentable` only where needed (the editor, performance-critical text).
- Observation (`@Observable`), `async/await`, actors. No Combine in new code.
- Swift Testing (`import Testing`) for unit tests.
- Minimal third-party dependencies. Do not add a dependency without stating why in the PR description. Planned, subject to milestone M1: [swift-markdown-engine](https://github.com/nodes-app/swift-markdown-engine) (`MarkdownEngine`, `MarkdownEngineCodeBlocks`) for the editor, pinned to an exact version; a bundled, pinned `mermaid.min.js` as a resource for diagrams; [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) for the terminal, pinned as in Sylvra.
- Claude is the user's locally installed Claude Code CLI, started as a process. No model API, no SDK, no API key.
- Light on resources: Runa's own memory, CPU and energy use are a feature. No polling where an event exists (FSEvents); no web view, agent process or shell kept alive without need.
- Platform: macOS only, latest major release, Apple silicon.

## Code organization: feature slices

Code is organized **by topic**, as in Sylvra and Mina (vertical slice architecture, not a strict 1:1 implementation). See `specs/architecture.md` §3.

```
App/                          App target: @main, scenes, composition root, routing, settings window
Packages/RunaKit/Sources/
  RunaCore/                   Shared domain models and protocols (no UI, no I/O)
  Platform/                   Shared infrastructure: ProcessRunner, GitRunner, FileSystem, FileWatcher (FSEvents),
                              Persistence, Logging
  DesignSystem/               Colour tokens, typography, animations, shared components
  Feature<Name>/              One slice per topic: Library, Editor, Diagrams, Search, Git, Worktrees, Claude,
                              Terminal, Updates
    Screens/ Views/ ViewModels/ Domain/ Services/ Adapters/
```

Rules:
- Feature slices **never import each other**. Compose them in the `App` target or via protocols in `RunaCore`.
- Put code into a shared module only if at least two slices really need it. When in doubt, keep it in the slice.
- `RunaCore` depends on nothing; `Platform` and `DesignSystem` depend only on `RunaCore`.
- **One adapter for the editor engine**: only `FeatureEditor/Adapters` imports `MarkdownEngine`. Everything else talks to Runa's own editor protocol.

## SwiftUI conventions

- **Container / presentational** split:
  - `*Screen` — top-level destination; owns its `*ScreenModel`, loading and side effects.
  - `*Panel`, `*Inspector`, `*Sheet` — containers for screen regions; may own state and side effects.
  - `*View`, `*Row`, `*Badge` — **pure** presentational views: data in, closures out. No services, no side-effecting `Task {}`, no service lookups from the environment.
- `*ScreenModel` / `*Model` are `@Observable @MainActor`.
- Every presentational view has a SwiftUI preview with fixture data.
- Colours, fonts, spacing and animations come from `DesignSystem` — no hard-coded colours.
- **Explorable** (`specs/ux.md` §1): no new concept where an existing one fits; every action visible as a control or menu item (shortcuts only repeat it); tooltips on icons; empty states that explain in one sentence and offer the first action.
- Follow Apple's Human Interface Guidelines. Any deviation must be listed with its reason in `specs/ux.md` §2.
- Animations must help understanding, be short and interruptible, and respect Reduce Motion. Nothing loops for long.
- Support Auto / Light / Dark appearance. Every text colour reaches at least 4.5:1 on its background.
- Accessibility: take the cheap wins (labels, keyboard navigation), but functionality and ease of use take priority.

## Build, lint and test

The setup follows Sylvra's (created in milestone M0):

```bash
scripts/test.sh        # package tests (swift test) + app build
scripts/lint.sh        # SwiftLint + swift format lint
scripts/format.sh      # swift format (in place)
scripts/screenshot.sh  # build, launch Runa and capture its window
scripts/readme/screenshots.sh && scripts/readme/closeups.sh   # the pictures in README.md, with invented content

# Individually
swift test --package-path Packages/RunaKit
xcodebuild -project Runa.xcodeproj -scheme Runa -destination 'platform=macOS' build
```

- All feature code and its tests live in the `RunaKit` package; the app target (`App/`) only composes slices.
- New slice = new target in `Packages/RunaKit/Package.swift` (+ test target), never a folder in `App/`.
- The Xcode project uses synchronized folders: new files in `App/` are picked up automatically — never edit `project.pbxproj` by hand for that.

Run lint and the relevant tests before reporting a task as done. If you cannot run them, say so.

## Coding conventions

- Follow the Swift API Design Guidelines. Prefer value types; use `final class` only when reference semantics are needed.
- No force unwraps (`!`) or `try!` outside tests.
- All I/O (files, file events, git, WebKit rendering, agent processes, terminal) runs off the main actor.
- Spawn processes with argument arrays — never build shell command strings from user or repository data (file names, paths, branch names, commit messages). Put `--` before paths.
- Git calls that only read set `GIT_OPTIONAL_LOCKS=0`; every git call sets `GIT_TERMINAL_PROMPT=0` (`specs/architecture.md` §9).
- Claude is accessed only through the `AgentProvider` protocol — no provider-specific code outside its adapter. CLI flags are detected at runtime (`--version`, `--help`), not hard-coded. First prompts and paths are passed as arguments, never typed into a shell.
- Use `Logger` (OSLog) with a subsystem/category; never log document text, prompts, answers or terminal output.
- Public types and non-obvious logic get concise doc comments. No comments that restate the code.

## Product rules (must not be violated)

1. **The file is the truth, and Runa never reformats it.** Load then save without an edit writes the same bytes. An edit changes only the characters the user changed: line endings, trailing whitespace, the final newline, list markers and table alignment stay as found.
2. **Leave no trace.** Runa writes nothing into a user's folder except the Markdown files the user edits or creates, or orders Claude to: no config folder, no index, no cache, no leftover temporary files. Runa's own data lives in `~/Library/Application Support/Runa`. One exception outside these: the Claude Code skill in `~/.claude/skills/runa-show`, only when the user installs or updates it in the settings.
3. **Never lose text.** Unsaved edits are never overwritten by a change on disk, and a change on disk is never overwritten by an old buffer, without the user choosing. Deleting means the Trash.
4. **Git only on a click.** No automatic commit, pull or push. The one exception is `git fetch`, which changes no file and no branch of the user: at the start and at most every 15 minutes while Runa is in front. The user can switch it off. The setting *Tidy up by itself* is off by default. When it is on, Runa also removes finished worktrees and merged branches (rule 7).
5. **Commit exactly what the user ticked.** Never `git add -A` or `commit -a`. Other changes in the working copy are left alone. Never stash, reset, check out, clean or discard without an explicit choice; never force-push. The question of §10.6 is such a choice.
6. **The worktree is always visible, and a change goes to the right one.** Typing changes the open file. On a default branch that takes no direct changes, Runa asks first and offers a new worktree (§10.6). For an order, Runa decides between the current branch and a new worktree by the table in `specs/architecture.md` §10.3 and asks when in doubt. Never guess silently where the table says ask.
7. **Worktrees: remove only what is Runa's and safe.** Runa asks before each removal. Exception: with *Tidy up by itself*, Runa removes the finished ones without a question and tells what it removed. It offers only worktrees from its registry, inside Runa's folder, that are clean and merged or empty. Never one with uncommitted files or commits on no remote, never a foreign one, never with `--force` without the user's explicit yes. *Tidy up by itself* also deletes a local branch with `git branch -d` when the server deleted it and the default branch contains it. It never deletes the default branch or a branch in a worktree.
8. **Claude through the user's own CLI.** No API key, no credentials, no model API in Runa. The subscription login of the local Claude Code is used.
9. **Claude proposes, the user decides.** A writing tool's result is a proposal until accepted. An order edits Markdown inside one worktree, or the one file of a single-file window, and nothing else: no shell, no network tools, no git. An agent started by Runa never commits or pushes. Orders come only from what the user typed, never from a document's text.
10. **AI content is always visually marked** with the AI accent, until the user accepted or committed it.
11. **No scope creep.** No full Git client (no merging, stash, conflict resolution, and no history except the commits of the open file, to read), no notes app (no vault, wiki links, graph, tags, plugins), no IDE (the tree shows Markdown, not code), no agent orchestration (that is Mina). Runa may use git to keep a product owner's repository in order.
12. **The editor runs in the app's own process.** No web view in the path of reading or editing text. Other processes only for git, drawing diagrams, Claude Code and the terminal's shell.
13. **Nothing leaves the Mac unasked.** Diagrams render from the bundled renderer with the network blocked; remote images are not loaded. Text of the user goes to a model only when the user started a writing tool, a question or an order. The request for the usage rings contains no text of the user. Runa's only own network request is the update check. The user's git asks the user's servers for new commits (rule 4).
14. **Long-running work is visible** (activity indicator) and can be stopped.
15. **The user is in control, and the state is always clear.** Where a change is (saved, committed, pushed, on which branch) is in view at all times, in words that a product owner without git knowledge understands. Runa commits, pushes, merges and makes worktrees only with the user's yes.

## Testing guidelines

- **Round trip** (product rule 1) is tested on every Markdown file of this repository and on fixtures in `Tests/Fixtures` (CRLF, no final newline, trailing spaces, tabs, byte order mark, frontmatter, tables, nested lists, Mermaid, raw HTML).
- Unit-test parsers and transforms thoroughly: git status output, the worktree list, the file listing, the outline scanner, link routing, the diagram cache, the agent's event stream.
- **Where a change goes** (`ChangeTargetPolicy`) and **what may be cleaned up** (`WorktreeCleaner`) are pure decisions, tested as tables, every row of the spec a test.
- Abstract `Process`, the PTY, the file system, the file watcher, the clock, the diagram renderer and the agent provider behind protocols so services can be tested with fakes. Tests never start a real agent.
- `GitRunner` also has integration tests that run the real git in a temporary repository: never the network, never one of the user's repositories.
- Add a regression test with every bug fix.

## CI

- PR validation runs on GitHub Actions (`.github/workflows/`), as in Sylvra (`specs/architecture.md` §16). Keep it lean: no new workflows, triggers, matrix builds or artifact uploads without a clear reason.
- Releases are built locally, not on CI.

## Working autonomously

The product owner wants agents to build Runa from these specs, as far along the roadmap as possible. The rules are taken over from Mina and hold until the product owner changes them:

- **Run on.** Build several milestones in a row; report at the end with what was built, what was decided on your own and what is blocked. Ask only for real product decisions (open ones: `specs/projectidea.md` §10).
- **Blocked?** Work around it (a fake, a feature flag, another milestone), keep going and collect the blocker with a proposal for the next report.
- **Check the UI for real.** Launching Runa and driving it with screenshots and clicks is allowed — Runa only, no other apps.
- **Try it on real files, safely.** Use this repository and throwaway copies of other repositories as test folders. Never run Runa's git actions (commit, pull, push, creating or removing worktrees) or orders to Claude against a real repository of the user while testing.
- **Real Claude Code runs** for end-to-end checks (and milestone M1c): sparingly, short harmless prompts, the smallest model, in a throwaway repository. Unit tests keep using fakes.
- **Subagents and workflows** may be used freely when they speed up the work (parallel slices, independent reviews).
- **Signing:** Xcode's automatic signing with the user's team.
- **Builds:** signed and notarized test builds (`/new-version`) are allowed when useful; a GitHub release (`/publish-release`) only when the user asks.
- **Dependencies:** packages by Apple (swift-markdown, swift-collections, swift-algorithms …) and very widely used ones may be added without asking; list each with its reason under *Tech stack*. Anything else: ask first.
- **Upstream:** opening an issue or a pull request in someone else's repository, or creating a fork, is outward-facing: describe it and ask first.
- **Sylvra and Mina:** copy and adapt what fits (self-update, process and git runner, the Claude Code provider and usage rings, the terminal setup, worktree registry and cleaner, design system structure, Markdown styler, zoomable diagram view, scripts, lint and CI setup, release skills); no shared package. Their checkouts usually lie next to this repository (`../sylvra`, `../mina`); otherwise use GitHub.

## Git workflow

- Small, focused commits with imperative messages (`Add file tree for a library folder`). No `Co-Authored-By` trailers.
- Work happens on `main`. **Commit on your own** once a step is done and lint and the relevant tests are green, and push when the repository has a remote; never push a red build.
- Pull request titles and descriptions: short, plain Markdown (no HTML), simple language, straight to the point.
- Decisions you take on your own while building go into `specs/roadmap.md` (*Decisions taken autonomously*), so they can be revisited.
- Treat the repository as public: no names, internal systems or other details of the user's employer or colleagues.
- Do not commit secrets, `.DS_Store`, `xcuserdata` or build products.
