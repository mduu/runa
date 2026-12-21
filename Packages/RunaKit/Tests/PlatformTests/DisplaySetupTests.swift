import Foundation
import Testing

@testable import Platform

@Suite struct DisplaySetupTests {
    private let laptop = DisplaySetup.Display(name: "Built-in Retina Display", width: 1512, height: 982)
    private let wide = DisplaySetup.Display(name: "LG HDR WQHD", width: 3440, height: 1440)

    private func memory() throws -> (DisplayLayoutMemory, UserDefaults) {
        let defaults = try #require(UserDefaults(suiteName: "DisplaySetupTests-\(UUID().uuidString)"))
        return (DisplayLayoutMemory(defaults: defaults), defaults)
    }

    @Test func theOrderOfTheScreensDoesNotMatter() {
        #expect(DisplaySetup(displays: [laptop, wide]) == DisplaySetup(displays: [wide, laptop]))
        #expect(DisplaySetup(displays: [laptop, wide]).key == DisplaySetup(displays: [wide, laptop]).key)
    }

    @Test func twoEqualScreensDifferFromOne() {
        let one = DisplaySetup(displays: [wide])
        let two = DisplaySetup(displays: [wide, wide])
        #expect(one != two)
        #expect(one.key != two.key)
    }

    @Test func remembersValuesPerSetup() throws {
        let (memory, _) = try memory()
        let office = DisplaySetup(displays: [laptop, wide])
        let mobile = DisplaySetup(displays: [laptop])
        memory.setNumber(400, "sidebarWidth", for: office)
        memory.setNumber(240, "sidebarWidth", for: mobile)
        memory.setText("{{0, 0}, {2000, 1200}}", "frame.main", for: office)

        #expect(memory.number("sidebarWidth", for: office) == 400)
        #expect(memory.number("sidebarWidth", for: mobile) == 240)
        #expect(memory.text("frame.main", for: office) == "{{0, 0}, {2000, 1200}}")
        #expect(memory.text("frame.main", for: mobile) == nil)
    }

    @Test func aNewSetupStartsWithTheLastNumbersButNoFrame() throws {
        let (memory, _) = try memory()
        let old = DisplaySetup(displays: [wide])
        memory.setNumber(333, "sidebarWidth", for: old)
        memory.setText("{{0, 0}, {2000, 1200}}", "frame.main", for: old)
        let new = DisplaySetup(displays: [wide, wide])
        #expect(memory.number("sidebarWidth", for: new) == 333)
        #expect(memory.text("frame.main", for: new) == nil)
    }

    @Test func remembersFlagsPerSetupAndStartsANewSetupWithTheLastOne() throws {
        let (memory, _) = try memory()
        let office = DisplaySetup(displays: [laptop, wide])
        let mobile = DisplaySetup(displays: [laptop])
        memory.setFlag(true, "sidebarShown", for: office)
        memory.setFlag(false, "sidebarShown", for: mobile)
        #expect(memory.flag("sidebarShown", for: office) == true)
        #expect(memory.flag("sidebarShown", for: mobile) == false)
        #expect(memory.flag("sidebarShown", for: DisplaySetup(displays: [wide])) == false)
    }

    @Test func readsTheValueSavedBeforeItWasPerSetup() throws {
        let (memory, defaults) = try memory()
        defaults.set(310.0, forKey: "layout.terminalHeight")
        #expect(memory.number("terminalHeight", for: DisplaySetup(displays: [laptop])) == 310)
    }
}
