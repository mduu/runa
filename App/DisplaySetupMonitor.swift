import AppKit
import FeatureTerminal
import Observation
import Platform
import SwiftUI

/// Remembers the main window's frame, the widths of the sidebar and the inspector, which of them are open and the
/// height of the terminal per screen combination (laptop only, 34", two 27"…). It restores them when the screens
/// change or at launch (taken over from Sylvra).
///
/// While macOS rearranges windows after a screen change, the columns and windows report sizes that the user did
/// not choose. Nothing is saved until the new setup has been applied.
@MainActor @Observable
final class DisplaySetupMonitor {
    static let shared = DisplaySetupMonitor()
    private static let logger = RunaLog.logger("layout")

    /// The columns whose widths are remembered. `NavigationSplitView` and `.inspector` do not keep them: each
    /// column reports its width, and the stored value becomes its ideal width when the columns are built.
    enum Column: String, CaseIterable {
        case sidebar, inspector

        var range: ClosedRange<CGFloat> {
            switch self {
            case .sidebar: 200...480
            case .inspector: 220...520
            }
        }

        var defaultWidth: CGFloat {
            switch self {
            case .sidebar: 280
            case .inspector: 300
            }
        }

        var memoryName: String { "\(rawValue)Width" }
    }

    static let terminalHeights: ClosedRange<Double> = 120...700

    /// The setup whose layout is on screen.
    private(set) var setup: DisplaySetup
    private(set) var isSidebarShown = true
    private(set) var isInspectorShown = false
    private(set) var terminalHeight = TerminalPreferences.defaultHeight

    /// The screens connected now (cached: asking `NSScreen` on every resize tick is too slow).
    @ObservationIgnored private var connected: DisplaySetup
    /// Saved after dragging pauses: a UserDefaults write per frame makes resizing stutter.
    @ObservationIgnored private var pendingWidths: [Column: CGFloat] = [:]
    @ObservationIgnored private var pendingFrames: [String: NSRect] = [:]
    @ObservationIgnored private var pendingHeight: Double?
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    /// Widths reported before this moment come from the split view, not from the user. While the window is placed,
    /// restored, resized or moved to other screens, the split view squeezes the columns.
    @ObservationIgnored private var acceptsWidthsAfter = Date.now.addingTimeInterval(2)
    @ObservationIgnored private var windowSizes: [ObjectIdentifier: CGSize] = [:]
    @ObservationIgnored private var widths: [Column: CGFloat] = [:]
    @ObservationIgnored private let memory = DisplayLayoutMemory()
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var pendingChange: Task<Void, Never>?
    /// Windows whose frame was restored for the current setup. Before that, their frames are not saved.
    @ObservationIgnored private var restoredWindows: Set<String> = []

    private init() {
        let current = DisplaySetup.current
        setup = current
        connected = current
        load()
    }

    func start() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(
            center.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.screensChanged() }
            })
        observers.append(
            center.addObserver(
                forName: NSApplication.willTerminateNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.flushPendingSaves() }
            })
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                    guard let window = note.object as? NSWindow else { return }
                    MainActor.assumeIsolated { self?.windowChanged(window) }
                })
        }
        // Visible (occlusion) or key: SwiftUI has placed the window by then.
        for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didBecomeKeyNotification] {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                    guard let window = note.object as? NSWindow else { return }
                    MainActor.assumeIsolated { self?.windowAppeared(window) }
                })
        }
    }

    private func load() {
        // SwiftUI keeps the sidebar width of the last setup here. It would win over the width for this setup.
        UserDefaults.standard.removeObject(
            forKey: "NSSplitView Subview Frames \(RunaApp.mainWindow), SidebarNavigationSplitView")
        for column in Column.allCases {
            let stored = memory.number(column.memoryName, for: setup).map { CGFloat($0) } ?? column.defaultWidth
            widths[column] = min(max(stored, column.range.lowerBound), column.range.upperBound)
        }
        isSidebarShown = memory.flag("sidebarShown", for: setup) ?? true
        isInspectorShown = memory.flag("inspectorShown", for: setup) ?? false
        // `terminal.height` holds the height from before it was remembered per setup.
        let height =
            memory.number("terminalHeight", for: setup) ?? UserDefaults.standard.object(forKey: "terminal.height")
            as? Double ?? TerminalPreferences.defaultHeight
        terminalHeight = min(max(height, Self.terminalHeights.lowerBound), Self.terminalHeights.upperBound)
    }

    // MARK: Columns and panels

    /// The width a column starts with in the current setup.
    func width(_ column: Column) -> CGFloat {
        widths[column] ?? column.defaultWidth
    }

    func saveWidth(_ width: CGFloat, for column: Column) {
        guard isSettled, column.range.contains(width), Date.now > acceptsWidthsAfter,
            !NSApplication.shared.windows.contains(where: \.inLiveResize)
        else { return }
        pendingWidths[column] = width.rounded()
        scheduleSave()
    }

    func setSidebarShown(_ isShown: Bool) {
        isSidebarShown = isShown
        if isSettled { memory.setFlag(isShown, "sidebarShown", for: setup) }
    }

    func setInspectorShown(_ isShown: Bool) {
        isInspectorShown = isShown
        if isSettled { memory.setFlag(isShown, "inspectorShown", for: setup) }
    }

    func setTerminalHeight(_ height: Double) {
        terminalHeight = min(max(height, Self.terminalHeights.lowerBound), Self.terminalHeights.upperBound)
        guard isSettled else { return }
        pendingHeight = terminalHeight
        scheduleSave()
    }

    // MARK: Window frames

    /// Saves a moved or resized window's frame once its frame for this setup has been restored.
    private func windowChanged(_ window: NSWindow) {
        // A new window size squeezes or widens the columns, also in a window of a file: not a width the user chose.
        if windowSizes.updateValue(window.frame.size, forKey: ObjectIdentifier(window)) != window.frame.size {
            ignoreWidths(for: 0.8)
        }
        guard let name = Self.frameName(of: window), restoredWindows.contains(name), window.isVisible, isSettled,
            !window.styleMask.contains(.fullScreen)
        else { return }
        pendingFrames[name] = window.frame
        scheduleSave()
    }

    private func ignoreWidths(for seconds: TimeInterval) {
        acceptsWidthsAfter = max(acceptsWidthsAfter, Date.now.addingTimeInterval(seconds))
        // Widths measured just before belong to the old size too.
        pendingWidths = [:]
    }

    /// The first time a window is shown: SwiftUI has placed it by then, so the remembered frame wins.
    private func windowAppeared(_ window: NSWindow) {
        guard let name = Self.frameName(of: window), window.isVisible, isSettled,
            restoredWindows.insert(name).inserted
        else { return }
        restoreFrame(of: window, name: name)
    }

    private func restoreFrame(of window: NSWindow, name: String) {
        ignoreWidths(for: 1.5)
        guard let stored = memory.text(name, for: setup) else { return }
        let frame = NSRectFromString(stored)
        // Only where it is fully reachable: the screens can be arranged differently in the same setup.
        guard frame.width > 200, frame.height > 200,
            NSScreen.screens.contains(where: { $0.visibleFrame.insetBy(dx: -8, dy: -8).contains(frame) }),
            frame != window.frame
        else { return }
        window.setFrame(frame, display: true, animate: false)
    }

    /// The main window only. A window of a file keeps AppKit's own frame memory.
    private static func frameName(of window: NSWindow) -> String? {
        guard let id = window.identifier?.rawValue, id.hasPrefix(RunaApp.mainWindow) else { return nil }
        return "frame.main"
    }

    // MARK: Saving

    /// Saves once the drag or live resize pauses.
    private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.flushPendingSaves()
        }
    }

    private func flushPendingSaves() {
        pendingSave?.cancel()
        pendingSave = nil
        // Only for the setup the values were measured in. Checked live: macOS can move windows before it reports
        // the screen change.
        if isSettled, DisplaySetup.current == setup {
            for (column, width) in pendingWidths {
                widths[column] = width
                memory.setNumber(Double(width), column.memoryName, for: setup)
            }
            for (name, frame) in pendingFrames { memory.setText(NSStringFromRect(frame), name, for: setup) }
            if let pendingHeight { memory.setNumber(pendingHeight, "terminalHeight", for: setup) }
        }
        pendingWidths = [:]
        pendingFrames = [:]
        pendingHeight = nil
    }

    // MARK: Screen changes

    /// The applied setup is still the connected one (false while macOS rearranges after a change).
    private var isSettled: Bool { connected == setup }

    private func screensChanged() {
        connected = DisplaySetup.current
        // Values measured while macOS rearranges belong to no setup.
        pendingWidths = [:]
        pendingFrames = [:]
        pendingHeight = nil
        pendingChange?.cancel()
        // macOS sends several notifications for one change. Act once the screens are stable.
        pendingChange = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.apply(DisplaySetup.current)
        }
    }

    private func apply(_ new: DisplaySetup) {
        connected = new
        guard new != setup else { return }
        setup = new
        ignoreWidths(for: 2)
        load()
        restoredWindows = []
        for window in NSApplication.shared.windows where window.isVisible {
            if let name = Self.frameName(of: window) {
                restoredWindows.insert(name)
                restoreFrame(of: window, name: name)
            }
        }
        // After the new frames, so that the columns fit into them. Again a moment later: a panel that this setup
        // opens is still collapsed on the first pass.
        DispatchQueue.main.async { [weak self] in self?.applyWidths() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.applyWidths() }
    }

    /// Sets the columns of the open windows to the widths of this setup. Only the split view changes: a new
    /// identity for the SwiftUI views would lose the editor's undo, the focus and the state of the panels.
    private func applyWidths() {
        for window in NSApplication.shared.windows where window.isVisible {
            guard let content = window.contentView else { continue }
            let controllers = Self.splitControllers(in: content)
            // SwiftUI does not promise these split views. Without them, the widths stay as they are.
            if controllers.isEmpty, Self.frameName(of: window) != nil {
                Self.logger.error("The main window has no split view: the column widths are not applied")
            }
            for controller in controllers {
                let split = controller.splitView
                for (index, item) in controller.splitViewItems.enumerated() where !item.isCollapsed {
                    switch item.behavior {
                    case .sidebar where index < controller.splitViewItems.count - 1:
                        split.setPosition(width(.sidebar), ofDividerAt: index)
                    case .inspector where index > 0:
                        let position = split.bounds.width - width(.inspector)
                        split.setPosition(position, ofDividerAt: index - 1)
                    default: break
                    }
                }
            }
        }
    }

    private static func splitControllers(in view: NSView) -> [NSSplitViewController] {
        var found: [NSSplitViewController] = []
        if let split = view as? NSSplitView, let controller = split.delegate as? NSSplitViewController {
            found.append(controller)
        }
        for subview in view.subviews { found += splitControllers(in: subview) }
        return found
    }
}

extension View {
    /// A column that starts with its width remembered for these screens and reports its width while the user drags.
    /// Feeding the width back while dragging would fight the split view.
    @ViewBuilder func rememberedColumn(_ column: DisplaySetupMonitor.Column) -> some View {
        let monitor = DisplaySetupMonitor.shared
        let ideal = monitor.width(column)
        let range = column.range
        let measured = frame(minWidth: 0, idealWidth: ideal, maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width
            } action: { width in
                monitor.saveWidth(width, for: column)
            }
        switch column {
        case .sidebar:
            measured.navigationSplitViewColumnWidth(min: range.lowerBound, ideal: ideal, max: range.upperBound)
        case .inspector:
            measured.inspectorColumnWidth(min: range.lowerBound, ideal: ideal, max: range.upperBound)
        }
    }
}
