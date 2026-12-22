<p align="center">
  <img src="specs/design/app-icon-reference.png" alt="Runa app icon" width="128">
</p>

# Runa

Runa is the Markdown app for code repositories. Other Markdown apps keep documents in a place of their own. Runa works on the Markdown that lives next to your code: specs, `AGENTS.md`, skills and docs. You submit a change to it as you submit a change to the code: on a branch, with a commit, a push and a pull request. Runa is a native macOS app, and one window shows all repositories and their worktrees.

I build it for my own work with coding agents. It is related to [Sylvra](https://github.com/mduu/sylvra) (code review) and [Mina](https://github.com/mduu/mina) (tasks and sessions).

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/app-dark.jpg">
    <img src="assets/readme/app-light.jpg" alt="The main window: repositories and worktrees, a spec with a diagram, the chat with Claude" width="100%">
  </picture>
</p>

**[Download the latest version](https://github.com/mduu/runa/releases/latest)**, open the DMG and drag Runa into Applications. You need a Mac with Apple silicon and macOS 27. Runa then finds new versions itself, and installs them on a click.

Version 0.2 is an early version. You can also [build it yourself](#build). The pictures show an invented project.

## Always know where your changes are

It is easy to lose track of changes in git, above all if you do not use it each day. Runa always shows if your changes are saved, committed and pushed. It uses plain words, and has a button for the next step.

- A click on a repository opens its page. You can commit, pull and push there without an open file.
- The sidebar shows `↑` for commits to push and `↓` for new commits on the server.
- Runa looks for new commits at the start and every 15 minutes while you use it. You can switch this off.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/page-dark.jpg">
    <img src="assets/readme/page-light.jpg" alt="The page of a repository: one file is not committed, one commit is not pushed, with a button for each step" width="80%">
  </picture>
</p>

## See what changed

⌥⌘D shows the document with everything since the last commit. New passages are green and removed ones are red. In a changed passage, you see the old and the new words. The history lists the commits of the file. It marks the commits that are not pushed, and shows where `main` stands. A click shows what a commit changed.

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

The sidebar shows only Markdown files. You can compare a file with the same file in a different worktree.

Runa can make a worktree for a change, and asks you first. A bar says when you are in a worktree. *Show main* goes back, and *Copy Changes to main* takes the changes along, without a commit. After the work is merged and pushed, Runa offers to remove the worktree.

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

## From a change to a pull request

Many repositories take changes on `main` only through a pull request. There, Runa offers a worktree before your first change. After the push, it asks for a pull request.

- The title and the description come from your commits or from the template of the repository. Claude can write a draft.
- Runa uses your own [GitHub CLI](https://cli.github.com) (`gh`) with its login. Without it, you continue in the browser.
- The link stays in view, with a button to copy it.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/pullrequest-dark.jpg">
    <img src="assets/readme/pullrequest-light.jpg" alt="The sheet for a pull request, with a title and a description from the commits" width="70%">
  </picture>
</p>

## A terminal, where you need it

The terminal starts in the current worktree. ⌘-click a path to open the file at its line.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/terminal-dark.jpg">
    <img src="assets/readme/terminal-light.jpg" alt="The terminal with paths to Markdown files" width="80%">
  </picture>
</p>

## Also for a single file

Runa can be the default app for `.md` files. A file outside your folders opens in a simple window, with Claude and a terminal at the place of the file.

## From the command line

Runa contains the command `runa`. It shows a folder or a Markdown file in Runa, also from a script or from Claude Code.

```bash
sudo mkdir -p /usr/local/bin   # one time, with your password
sudo ln -s /Applications/Runa.app/Contents/Resources/runa /usr/local/bin/runa

runa .                     # add the folder to Runa
runa specs/ux.md:120       # open the file at line 120
runa 'README.md#install'   # open the file at a heading
```

Claude Code can use the command too. Install the skill `runa-show` in *Settings → Claude*. Then ask Claude Code in a repository: "Show me this in Runa."

## Rules that Runa follows

- Runa does not reformat Markdown. If you change one word, `git diff` shows one word.
- Runa writes only the Markdown files that you edit or create, or that you let Claude change. Its own data is in `~/Library/Application Support/Runa`. One exception: when you install the skill for Claude Code in the settings, Runa writes it to `~/.claude/skills/runa-show`.
- If a file changes on disk while you edit it, Runa keeps both versions and asks you.
- Runa does not commit, pull, push or merge by itself. It asks before it makes or removes a worktree, unless you switch on *Tidy up by itself* in the settings.

Runa is not a notes app, not a full git client and not an IDE.

## Build

You need a Mac with Apple silicon, macOS 27, Xcode 27 and git. Claude Code and the GitHub CLI are optional.

```bash
scripts/install.sh   # builds Runa and copies it to /Applications
scripts/test.sh      # runs the tests and builds the app
```

## Documents

- [Project idea](specs/projectidea.md), [architecture](specs/architecture.md), [UX](specs/ux.md), [roadmap](specs/roadmap.md), [backlog](specs/backlog.md)
- [AGENTS.md](AGENTS.md): rules for people and agents who change the code

## License

[MIT](LICENSE). Runa uses [swift-markdown-engine](https://github.com/werk-42/swift-markdown-engine) (Apache 2.0, a patched copy), [Mermaid](https://mermaid.js.org) (MIT), [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) (MIT) and [highlight.js](https://highlightjs.org) (BSD-3-Clause).
