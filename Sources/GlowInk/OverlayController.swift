import AppKit

@MainActor
final class OverlayController {
    struct Display: Equatable {
        let id: CGDirectDisplayID
        let frame: CGRect
        let scale: CGFloat

        static func connected() -> [Self] {
            NSScreen.screens.compactMap { screen in
                let key = NSDeviceDescriptionKey("NSScreenNumber")
                guard let number = screen.deviceDescription[key] as? NSNumber else { return nil }
                return Display(id: number.uint32Value, frame: screen.frame, scale: screen.backingScaleFactor)
            }
        }
    }

    private final class Surface {
        let panel: OverlayPanel
        let view: OverlayView

        @MainActor
        init(display: Display, controller: OverlayController) {
            view = OverlayView(controller: controller)
            panel = OverlayPanel(frame: display.frame)
            panel.contentView = view
            update(display)
        }

        @MainActor
        func update(_ display: Display) {
            panel.setFrame(display.frame, display: false)
            view.renderer.drawingBounds = CGRect(origin: .zero, size: display.frame.size)
            view.renderer.setBackingScale(display.scale)
            view.needsDisplay = true
        }

        @MainActor
        func localPoint(_ screenPoint: CGPoint) -> CGPoint {
            view.convert(panel.convertPoint(fromScreen: screenPoint), from: nil)
        }

        @MainActor
        func show(drawing: Bool) {
            if drawing || view.renderer.hasInk {
                if !panel.isVisible { panel.orderFrontRegardless() }
                panel.ignoresMouseEvents = !drawing
            } else {
                panel.ignoresMouseEvents = true
                if panel.isVisible { panel.orderOut(nil) }
            }
        }
    }

    private let settings: PenSettings
    private let drawingSettings: DrawingSettings
    private let lifetime: InkLifetime
    var onStateChange: (() -> Void)?
    private var surfaces: [CGDirectDisplayID: Surface] = [:]
    private var displays: [Display] = []
    private var gestureInProgress = false
    private var sequence: UInt64 = 0
    private var undoFloor: UInt64 = 0
    private var ownsCrosshair = false

    private(set) var isDrawingMode = false
    var canUndo: Bool { lastUndoSequence != nil }
    var canRedo: Bool { nextRedoSequence != nil }
    private var nextRedoSequence: UInt64? { surfaces.values.compactMap { $0.view.renderer.nextRedoSequence }.min() }
    var hasInk: Bool { surfaces.values.contains { $0.view.renderer.hasInk } }
    var hasDisplays: Bool { !surfaces.isEmpty }

    init(settings: PenSettings, drawingSettings: DrawingSettings = DrawingSettings(),
         lifetime: InkLifetime = InkLifetime()) {
        self.settings = settings
        self.drawingSettings = drawingSettings
        self.lifetime = lifetime
        drawingSettings.onChange = { [weak self] in self?.restartTimeout() }
        lifetime.onOpacity = { [weak self] duration in self?.setInkFade(duration) }
        lifetime.onExpire = { [weak self] in
            guard let self else { return }
            clear()
            if drawingSettings.preferences.exitAfterTimeout { setDrawingMode(false) }
        }
    }

    func synchronizeDisplays(_ current: [Display] = Display.connected()) {
        guard current != displays else { return }
        setDrawingMode(false)
        displays = current

        let connected = Set(current.map(\.id))
        for id in Set(surfaces.keys).subtracting(connected) {
            surfaces.removeValue(forKey: id)?.panel.close()
        }
        for display in current {
            if let existing = surfaces[display.id] {
                existing.update(display)
            } else {
                surfaces[display.id] = Surface(display: display, controller: self)
            }
        }
        refreshWindows()
    }

    func setDrawingMode(_ enabled: Bool) {
        let enabled = enabled && hasDisplays
        guard isDrawingMode != enabled else { return }
        isDrawingMode = enabled
        if !enabled {
            // Restore click-through before finishing a gesture.
            for surface in surfaces.values { surface.panel.ignoresMouseEvents = true }
            if drawingSettings.preferences.clearOnExit {
                clear()
            } else {
                finishStroke()
                restartTimeout()
            }
        }
        refreshWindows()
        if enabled { CATransaction.flush() }
        refreshCursorAfterWindowChange()
        onStateChange?()
    }

    func refreshCursorAfterWindowChange() {
        refreshCursor()
        if isDrawingMode {
            // WindowServer can apply a panel ordering change on the next turn.
            DispatchQueue.main.async { [weak self] in self?.refreshCursor() }
        }
    }

    func refreshCursor(at point: CGPoint = NSEvent.mouseLocation) {
        if isDrawingMode {
            let hit = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
            if surfaces.values.contains(where: { $0.panel.windowNumber == hit }) {
                if !ownsCrosshair || NSCursor.current != .crosshair { NSCursor.crosshair.set() }
                ownsCrosshair = true
                return
            }
        }
        if ownsCrosshair, NSCursor.current == .crosshair { NSCursor.arrow.set() }
        ownsCrosshair = false
    }

    func beginStroke(at screenPoint: CGPoint) {
        guard isDrawingMode else { return }
        lifetime.expireIfDue()
        guard isDrawingMode else { return }
        finishStroke()
        lifetime.cancel()
        gestureInProgress = true
        let appearance = settings.appearance
        for surface in surfaces.values {
            surface.view.invalidate(surface.view.renderer.begin(at: surface.localPoint(screenPoint), appearance: appearance))
        }
        onStateChange?()
    }

    func continueStroke(to screenPoint: CGPoint) {
        guard isDrawingMode, gestureInProgress else { return }
        for surface in surfaces.values {
            surface.view.invalidate(surface.view.renderer.append(surface.localPoint(screenPoint)))
        }
    }

    func finishStroke() {
        guard gestureInProgress else { return }
        gestureInProgress = false
        sequence += 1
        for surface in surfaces.values {
            let renderer = surface.view.renderer
            surface.view.invalidate(renderer.finish(sequence: sequence))
            undoFloor = max(undoFloor, renderer.retiredSequence)
        }
        restartTimeout()
        onStateChange?()
    }

    func undo() {
        finishStroke()
        guard let latest = lastUndoSequence else { return }
        for surface in surfaces.values where surface.view.renderer.latestSequence == latest {
            surface.view.invalidate(surface.view.renderer.undo())
        }
        refreshWindows()
        if !hasInk || lifetime.isFading { restartTimeout() }
        onStateChange?()
    }

    func redo() {
        guard !gestureInProgress, let next = nextRedoSequence else { return }
        for surface in surfaces.values where surface.view.renderer.nextRedoSequence == next {
            surface.view.invalidate(surface.view.renderer.redo())
        }
        refreshWindows()
        restartTimeout()
        onStateChange?()
    }

    private func restartTimeout() {
        lifetime.restart(drawingSettings.preferences, hasInk: hasInk, drawing: gestureInProgress)
    }

    private func setInkFade(_ duration: Double?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let start = CACurrentMediaTime()
        for surface in surfaces.values {
            guard let layer = surface.view.layer else { continue }
            layer.removeAnimation(forKey: "inkFade")
            layer.opacity = duration == nil ? 1 : 0
            if let duration {
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = 1
                fade.toValue = 0
                fade.duration = duration
                fade.beginTime = layer.convertTime(start, from: nil)
                fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                layer.add(fade, forKey: "inkFade")
            }
        }
        CATransaction.commit()
    }

    func clear() {
        lifetime.cancel()
        gestureInProgress = false
        for surface in surfaces.values {
            surface.view.invalidate(surface.view.renderer.clear())
        }
        sequence = 0
        undoFloor = 0
        refreshWindows()
        onStateChange?()
    }

    func panel(for display: CGDirectDisplayID) -> NSPanel? {
        surfaces[display]?.panel
    }

    private var lastUndoSequence: UInt64? {
        let latest = surfaces.values.compactMap { $0.view.renderer.latestSequence }.max()
        guard let latest, latest > undoFloor else { return nil }
        return latest
    }

    private func refreshWindows() {
        for surface in surfaces.values { surface.show(drawing: isDrawingMode) }
    }
}

private final class OverlayPanel: NSPanel {
    init(frame: CGRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        title = "GlowInk Overlay"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        // Keep the menu bar reachable even where a display has an overlay.
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) - 1)
        collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        ignoresMouseEvents = true
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class OverlayView: LaserSurfaceView {
    private weak var controller: OverlayController?
    private var cursorTracking: NSTrackingArea?

    init(controller: OverlayController) {
        self.controller = controller
        super.init(renderer: LaserRenderer())
        setAccessibilityLabel("GlowInk drawing overlay")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let cursorTracking { removeTrackingArea(cursorTracking) }
        // AppKit suppresses cursorUpdate for activeAlways areas. The overlay
        // is nonactivating, so use tracking events that also work out of focus.
        let area = NSTrackingArea(rect: .zero,
                                  options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways,
                                            .inVisibleRect, .enabledDuringMouseDrag],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        cursorTracking = area
    }

    override func mouseEntered(with event: NSEvent) { controller?.refreshCursor() }

    override func mouseExited(with event: NSEvent) { controller?.refreshCursor() }

    override func mouseMoved(with event: NSEvent) {
        if NSCursor.current != .crosshair { controller?.refreshCursor() }
    }

    override func mouseDown(with event: NSEvent) {
        guard let point = window?.convertPoint(toScreen: event.locationInWindow) else { return }
        controller?.refreshCursor(at: point)
        controller?.beginStroke(at: point)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let point = window?.convertPoint(toScreen: event.locationInWindow) else { return }
        controller?.continueStroke(to: point)
    }

    override func mouseUp(with event: NSEvent) {
        if let point = window?.convertPoint(toScreen: event.locationInWindow) {
            controller?.continueStroke(to: point)
        }
        controller?.finishStroke()
    }
}
