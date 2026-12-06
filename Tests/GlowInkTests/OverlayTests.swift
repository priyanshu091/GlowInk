import AppKit
import Carbon
import Testing
@testable import GlowInk

@Suite(.serialized)
@MainActor
struct OverlayTests {
    @Test
    func normalAndDrawingModesUseNativeWindowHitTesting() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        let screen = try #require(NSScreen.main)
        let center = CGPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY)
        let frame = CGRect(x: center.x - 130, y: center.y - 100, width: 260, height: 200)
        let behind = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        behind.isReleasedWhenClosed = false
        behind.backgroundColor = .white
        behind.level = .floating
        behind.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        behind.orderFrontRegardless()
        behind.display()
        defer { behind.close() }
        #expect(window(at: center, settlesOn: behind.windowNumber) == behind.windowNumber)

        let overlay = OverlayController(settings: PenSettings())
        defer { overlay.synchronizeDisplays([]) }
        overlay.synchronizeDisplays([.init(id: 1, frame: frame, scale: screen.backingScaleFactor)])
        let panel = try #require(overlay.panel(for: 1))
        #expect(panel.ignoresMouseEvents && !panel.isVisible && !panel.canBecomeKey)
        #expect(panel.backgroundColor == .clear && !panel.isOpaque && !panel.hasShadow)
        #expect(panel.collectionBehavior.contains([.canJoinAllSpaces, .fullScreenAuxiliary]))

        overlay.setDrawingMode(true)
        panel.displayIfNeeded()
        CATransaction.flush()
        #expect(panel.isVisible && !panel.ignoresMouseEvents)
        #expect(window(at: center, settlesOn: panel.windowNumber) == panel.windowNumber)

        let surface = try #require(panel.contentView as? LaserSurfaceView)
        for (type, point) in [(NSEvent.EventType.leftMouseDown, CGPoint(x: 105, y: 100)),
                              (.leftMouseDragged, CGPoint(x: 130, y: 100)),
                              (.leftMouseUp, CGPoint(x: 155, y: 100))] {
            let event = try #require(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1
            ))
            panel.sendEvent(event)
        }
        #expect(surface.renderer.hasInk)
        overlay.setDrawingMode(false)
        #expect(!panel.isVisible && panel.ignoresMouseEvents)
        #expect(!surface.renderer.hasInk && !overlay.canUndo)
        #expect(window(at: center, settlesOn: behind.windowNumber) == behind.windowNumber)
        overlay.clear()
        #expect(!panel.isVisible && !overlay.hasInk)
    }

    @Test
    func crossDisplayStrokeAndChangesKeepInputSafe() throws {
        _ = NSApplication.shared
        let suite = "GlowInk.Layout.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let drawing = DrawingSettings(defaults: defaults)
        drawing.preferences.clearOnExit = false
        let overlay = OverlayController(settings: PenSettings(), drawingSettings: drawing)
        defer { overlay.synchronizeDisplays([]) }
        let left = OverlayController.Display(id: 10, frame: CGRect(x: -220, y: 0, width: 220, height: 160), scale: 1)
        let right = OverlayController.Display(id: 20, frame: CGRect(x: 0, y: -60, width: 240, height: 170), scale: 2)
        overlay.synchronizeDisplays([left, right])
        let leftPanel = try #require(overlay.panel(for: 10))
        let rightPanel = try #require(overlay.panel(for: 20))
        #expect(leftPanel.frame == left.frame && rightPanel.frame == right.frame)
        let leftRenderer = try #require((leftPanel.contentView as? LaserSurfaceView)?.renderer)
        let rightRenderer = try #require((rightPanel.contentView as? LaserSurfaceView)?.renderer)

        overlay.setDrawingMode(true)
        overlay.beginStroke(at: CGPoint(x: -90, y: 40))
        overlay.continueStroke(to: CGPoint(x: 85, y: 40))
        overlay.finishStroke()
        #expect(leftRenderer.hasInk && rightRenderer.hasInk && overlay.canUndo)

        overlay.beginStroke(at: CGPoint(x: 160, y: 35))
        overlay.finishStroke()
        overlay.undo()
        #expect(leftRenderer.hasInk && rightRenderer.hasInk)
        overlay.undo()
        #expect(!leftRenderer.hasInk && !rightRenderer.hasInk && !overlay.canUndo)
        #expect(overlay.canRedo)
        overlay.redo()
        #expect(leftRenderer.hasInk && rightRenderer.hasInk)
        overlay.redo()
        #expect(!overlay.canRedo)

        overlay.beginStroke(at: CGPoint(x: 60, y: 30))
        let resized = OverlayController.Display(id: 20, frame: CGRect(x: 10, y: 0, width: 270, height: 190), scale: 1)
        overlay.synchronizeDisplays([resized])
        #expect(!overlay.isDrawingMode && rightPanel.ignoresMouseEvents && rightRenderer.hasInk)
        #expect(overlay.panel(for: 10) == nil && rightPanel.frame == resized.frame)
    }

    @Test
    func escapeIsRegisteredOnlyDuringDrawing() throws {
        _ = NSApplication.shared
        let shortcuts = GlobalShortcuts()
        defer { shortcuts.stop() }
        var commands: [GlobalShortcuts.Command] = []
        shortcuts.onCommand = { commands.append($0) }
        shortcuts.start()
        #expect(shortcuts.failedCommands.isEmpty)
        #expect(!shortcuts.isRegistered(.exit))
        try send(.draw, kind: UInt32(kEventHotKeyPressed))
        try send(.draw, kind: UInt32(kEventHotKeyPressed))
        try send(.draw, kind: UInt32(kEventHotKeyReleased))
        try send(.clear, kind: UInt32(kEventHotKeyPressed))
        try send(.undo, kind: UInt32(kEventHotKeyPressed))
        try send(.redo, kind: UInt32(kEventHotKeyPressed))
        try send(.toolbar, kind: UInt32(kEventHotKeyPressed))
        #expect(commands == [.draw, .clear, .undo, .redo, .toolbar])
        shortcuts.captureEscape(true)
        #expect(shortcuts.isRegistered(.exit))
        try send(.exit, kind: UInt32(kEventHotKeyPressed))
        #expect(commands.last == .exit)
        shortcuts.captureEscape(false)
        #expect(!shortcuts.isRegistered(.exit))
    }

    @Test
    func menuAndRegisteredCommandsSwitchTheApplicationMode() throws {
        _ = NSApplication.shared
        let delegate = AppDelegate()
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let menu = try #require(delegate.statusMenu)
        let mode = try #require(menu.item(at: 0))
        #expect(mode.state == .off)
        #expect(NSApp.windows.allSatisfy { !$0.isVisible || $0.title != "GlowInk Pen Settings" })
        menu.performActionForItem(at: 0)
        #expect(mode.state == .on)
        try send(.exit, kind: UInt32(kEventHotKeyPressed))
        #expect(mode.state == .off)
        try send(.draw, kind: UInt32(kEventHotKeyPressed))
        try send(.draw, kind: UInt32(kEventHotKeyReleased))
        #expect(mode.state == .on)
        menu.performActionForItem(at: 0)
        #expect(mode.state == .off)
    }

    @Test
    func floatingToolbarReceivesPointerAboveOverlayAndClampsPosition() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        let suite = "GlowInk.Toolbar.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = DrawingSettings(defaults: defaults)
        let screen = try #require(NSScreen.main)
        settings.toolbarPosition = CGPoint(x: screen.visibleFrame.midX - 250, y: screen.visibleFrame.midY)
        let overlay = OverlayController(settings: PenSettings(), drawingSettings: settings)
        overlay.synchronizeDisplays()
        defer { overlay.synchronizeDisplays([]) }
        let toolbar = FloatingToolbar(drawing: settings)
        toolbar.install(pen: PenSettings()) { _ in }
        defer { toolbar.close() }
        let panel = try #require(toolbar.panel)
        #expect(panel.isVisible && panel.frame.width > 350 && (30...60).contains(panel.frame.height))
        overlay.setDrawingMode(true)
        panel.displayIfNeeded()
        let point = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
        #expect(window(at: point, settlesOn: panel.windowNumber) == panel.windowNumber)
        let display = try #require(OverlayController.Display.connected().first { $0.frame.contains(point) })
        let drawingPanel = try #require(overlay.panel(for: display.id))
        let drawingPoint = CGPoint(x: point.x, y: point.y - 75)
        #expect(window(at: drawingPoint, settlesOn: drawingPanel.windowNumber) == drawingPanel.windowNumber)
        let local = drawingPanel.convertPoint(fromScreen: drawingPoint)
        let move = try #require(NSEvent.mouseEvent(with: .mouseMoved, location: local, modifierFlags: [],
                                                  timestamp: 0, windowNumber: drawingPanel.windowNumber,
                                                  context: nil, eventNumber: 1, clickCount: 0, pressure: 0))
        let drag = try #require(NSEvent.mouseEvent(with: .leftMouseDragged, location: local, modifierFlags: [],
                                                  timestamp: 0, windowNumber: drawingPanel.windowNumber,
                                                  context: nil, eventNumber: 2, clickCount: 1, pressure: 1))
        #expect(drawingPanel.acceptsMouseMovedEvents && !drawingPanel.canBecomeKey)
        NSCursor.arrow.set()
        drawingPanel.sendEvent(move)
        #expect(NSCursor.current == .crosshair)
        NSCursor.arrow.set()
        drawingPanel.sendEvent(drag)
        #expect(NSCursor.current == .crosshair)
        overlay.refreshCursor(at: point)
        #expect(NSCursor.current == .arrow)
        overlay.refreshCursor(at: drawingPoint)
        #expect(NSCursor.current == .crosshair)
        overlay.setDrawingMode(false)
        #expect(NSCursor.current == .arrow && !drawingPanel.acceptsMouseMovedEvents)
        overlay.setDrawingMode(true)
        toolbar.drag(to: CGPoint(x: screen.visibleFrame.maxX + 100, y: screen.visibleFrame.maxY + 100),
                     persist: true)
        #expect(settings.toolbarPosition == panel.frame.origin)
        #expect(NSScreen.screens.contains { $0.visibleFrame.contains(panel.frame) })
        #expect(!overlay.hasInk)
        if let output = ProcessInfo.processInfo.environment["GLOWINK_TOOLBAR_PROOF"],
           let view = panel.contentView, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: image)
            try image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: output))
        }
        toolbar.show(false)
        #expect(!panel.isVisible && !settings.toolbarVisible)
        toolbar.show(true)
        #expect(panel.isVisible && settings.toolbarVisible)
    }

    @Test
    func nativeColourPanelDispatchesSelectionAndIgnoresSynchronization() throws {
        _ = NSApplication.shared
        let suite = "GlowInk.NativePanel.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let pen = PenSettings(preferences: AppearancePreferences(defaults: defaults))
        let picker = pen.colourPicker
        var selections = 0
        pen.onColourSelection = { selections += 1 }
        picker.open()
        let panel = NSColorPanel.shared
        defer {
            panel.close()
            panel.setTarget(nil)
            panel.setAction(nil)
            panel.delegate = nil
        }
        #expect(panel.isVisible && panel.isContinuous && !panel.showsAlpha)
        #expect(selections == 0)
        panel.color = NSColor(displayP3Red: 0.16, green: 0.74, blue: 0.38, alpha: 1)
        let selected = try #require(LaserColor(native: panel.color))
        let beforeAction = selections
        #expect(NSApp.sendAction(#selector(PenColourPicker.colourSelected(_:)), to: picker, from: panel))
        #expect(selections == beforeAction + 1 && pen.appearance.color == selected)
        pen.appearance.color = .white
        #expect(selections == beforeAction + 1 && LaserColor(native: panel.color) == .white)
    }

    private func window(at point: CGPoint, settlesOn expected: Int) -> Int {
        let deadline = Date(timeIntervalSinceNow: 0.5)
        var hit = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
        while hit != expected, Date() < deadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
            hit = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
        }
        return hit
    }

    private func send(_ command: GlobalShortcuts.Command, kind: UInt32) throws {
        var reference: EventRef?
        let result = CreateEvent(nil, OSType(kEventClassKeyboard), kind, GetCurrentEventTime(),
                                 OptionBits(kEventAttributeNone), &reference)
        #expect(result == noErr)
        let event = try #require(reference)
        defer { ReleaseEvent(event) }
        var id = EventHotKeyID(signature: GlobalShortcuts.signature, id: command.rawValue)
        #expect(SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  MemoryLayout<EventHotKeyID>.size, &id) == noErr)
        #expect(SendEventToEventTarget(event, GetApplicationEventTarget()) == noErr)
    }
}
