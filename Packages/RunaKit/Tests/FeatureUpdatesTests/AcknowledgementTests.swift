import Testing

@testable import FeatureUpdates

struct AcknowledgementTests {
    @Test func joinsTheLinesOfAParagraphOnly() {
        let text =
            "Copyright (c) 2019 A\nCopyright (c) 2020 B\n\nPermission is\n  hereby granted:\n\n* One\n  item\n* Two\n"
        #expect(
            Acknowledgement.reflowed(text)
                == "Copyright (c) 2019 A\nCopyright (c) 2020 B\n\nPermission is hereby granted:\n\n* One item\n* Two")
    }
}
