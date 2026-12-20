# Runa's copy of swift-markdown-engine

Source: [nodes-app/swift-markdown-engine](https://github.com/nodes-app/swift-markdown-engine), version 0.16.0 (commit `8cb63c1`), Apache License 2.0 (`LICENSE`). The copy contains only the targets `MarkdownEngine` and `MarkdownEngineCodeBlocks`.

Version 0.16.0 changes text that the user did not change. This breaks product rule 1, and the engine has no setting for it. Each patch has the comment `RUNA:` in the code.

| File | Patch | Reason |
|---|---|---|
| `Services/WikiLinkService.swift` | The display text is the stored text. | `[[ -f a || -f b ]]` and `[[name|alias]]` lost the part after the first `|`. |
| `TextView/Coordinator/NativeTextViewCoordinator+TextDelegate.swift` | Typed text goes in as typed. Only Return and Tab in a list or quote keep their helper. | `->` became an arrow, `[[` got a closing pair, Return in a table inserted `<br>`. |
| `TextView/NativeTextView/NativeTextView+PasteHandling.swift` | Pasted text goes in unchanged. Only its line endings become LF. | Indents, empty lines and bullets were changed. |
| `TextView/Coordinator/NativeTextViewCoordinator+TextDelegate.swift` | Each link click goes to `onLinkClick`. | The engine opened each URL, also `file:` and custom schemes. |
| `TextView/NativeTextViewWrapper.swift` | No automatic data detection. | It made links from plain text. |

To update: copy the new version, apply the patches again, and run `EngineRoundTripTests`.
