# Runa's copy of swift-markdown-engine

Source: [werk-42/swift-markdown-engine](https://github.com/werk-42/swift-markdown-engine) (before: `nodes-app`), version 0.16.0 (commit `8cb63c1`), Apache License 2.0 (`LICENSE`). The copy contains only the targets `MarkdownEngine` and `MarkdownEngineCodeBlocks`.

Version 0.16.0 changes text that the user did not change. This breaks product rule 1, and the engine has no setting for it. Each patch has the comment `RUNA:` in the code.

| File | Patch | Reason |
|---|---|---|
| `Services/WikiLinkService.swift` | The display text is the stored text. | `[[ -f a || -f b ]]` and `[[name|alias]]` lost the part after the first `|`. |
| `TextView/Coordinator/NativeTextViewCoordinator+TextDelegate.swift` | Typed text goes in as typed. Only Return and Tab in a list or quote keep their helper. | `->` became an arrow, `[[` got a closing pair, Return in a table inserted `<br>`. |
| `TextView/NativeTextView/NativeTextView+PasteHandling.swift` | Pasted text goes in unchanged. Only its line endings become LF. | Indents, empty lines and bullets were changed. |
| `TextView/Coordinator/NativeTextViewCoordinator+TextDelegate.swift` | Each link click goes to `onLinkClick`. | The engine opened each URL, also `file:` and custom schemes. |
| `TextView/NativeTextViewWrapper.swift` | A new `readingWidth` changes the column at once. | The engine set the width only once. In a narrow window, the text touched the edge. |
| `TextView/NativeTextViewWrapper.swift` | No automatic data detection. | It made links from plain text. |
| `Parser/HTMLBlockScanner.swift` (new), `Parser/BlockParser.swift`, `Parser/BlockLevelTokenizer.swift`, `Parser/BlockScopedTokenizer.swift`, `Styling/MarkdownStyler+Tables.swift`, `Services/MarkdownEditorServices.swift`, `Renderer/MarkdownHTMLRenderer.swift` | Blocks of raw HTML are `.table` blocks. The new service `html` draws them. | The engine showed HTML as text. |
| `Parser/InlineParser.swift` | `<a href>` is a link, `<br>` at the end of a line hides, and a closer such as `</b>` can have other tags before it. | As above, for running text. |
| `Extensions/MarkdownExtension.swift`, `Styling/MarkdownASTStyler.swift` | An extension can change the font (`contentFont`). | `<b>` and `<kbd>` need it. |

## Upstream

Opened for Runa. All were open on 2026-12-20.

| Link | Content | Effect on the patches |
|---|---|---|
| [PR #251](https://github.com/werk-42/swift-markdown-engine/pull/251) | Switches for typed arrows and for Return in a table. | Replaces a part of the patch for typed text. |
| [Issue #252](https://github.com/werk-42/swift-markdown-engine/issues/252) | Text after `|` in `[[ … ]]` is hidden in code and lost on edit. | PR #253 closes it. |
| [PR #253](https://github.com/werk-42/swift-markdown-engine/pull/253) | Leaves `[[a|b]]` in code as written. | Replaces a part of the patch in `WikiLinkService.swift`. Outside code, the engine still hides `|alias`. |

Opened by others, and also necessary before Runa can remove its copy:

- Paste: [PR #197](https://github.com/werk-42/swift-markdown-engine/pull/197)
- Closing pair for `[[`: [issue #114](https://github.com/werk-42/swift-markdown-engine/issues/114), [PR #179](https://github.com/werk-42/swift-markdown-engine/pull/179)
- Link clicks: [issue #190](https://github.com/werk-42/swift-markdown-engine/issues/190), [PR #192](https://github.com/werk-42/swift-markdown-engine/pull/192)

A search on 2026-12-20 found no upstream issue for `[[name|alias]]` outside code or for the automatic data detection.

## Update

To update: copy the new version, apply the patches again, and run `EngineRoundTripTests`.
