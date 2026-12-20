# Runa — Backlog

Ideas that are not scheduled. They come from writing the concept and are **not agreed with the product owner yet**: treat them as a list to pick from, not as a plan. The plan lives in [`roadmap.md`](roadmap.md); the scope in [`projectidea.md`](projectidea.md).

## Working with agents

- **What did the agent change?** The changes of a spec since the last commit, or since I last looked, shown rendered (not as a raw diff).
- **Three-way merge** when the buffer and the file on disk both changed, instead of choosing one.
- **Hand over to build it**: start a coding session for a spec in Mina; review the pull request in Sylvra.
- **Orders that may do more**: a per-repository opt-in to let an order touch other files or run the repository's checks.
- **Check the specs**: Claude reads all specs of a repository and lists contradictions and gaps.
- **Other agents** (Codex, Gemini) behind the same provider.
- **Notes for the agent**: comments in the margin of a spec that an agent can read and work off.

## Git

- **Open the pull request** from Runa (`gh`), for a worktree's branch.
- **Discard changes** of a file (with confirmation).
- **History of a file**: its commits, each as a rendered before and after.
- **Fetch** on a click, to see what is behind without pulling.
- Word-level marks in the commit sheet's diff (adapt Sylvra's diff engine).

## Editor

- Two documents side by side in one window.
- A table editor (add rows and columns, align).
- Math (`MarkdownEngineLatex`).
- `<details>` in raw HTML that opens and closes. Now it is always open.
- Remote images, as an opt-in.
- More file types (`.mdc`, `.mdx`, `.txt`), as a setting.
- Export and print (PDF, HTML).

## Diagrams

- Other languages behind the same protocol (PlantUML, Graphviz, D2).
- Export a diagram as SVG or PNG; copy as image.

## macOS integration

- **`runa://` links and a `runa` command**, so Sylvra, Mina and agents can open a file at a heading.
- **Quick Look** for Markdown with Runa's rendering.
- **Spotlight**: index the Markdown of the folders; opening a result selects it in Runa.
- **Shortcuts / App Intents**: "Open spec", "Search specs".

## Later

- German UI (String Catalogs, Swiss spelling), as in Mina.
- Moving files between folders.
- A full-text index, if scanning on demand gets slow.
