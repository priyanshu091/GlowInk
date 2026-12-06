import AppKit
import Testing
@testable import GlowInk

@Suite(.serialized)
@MainActor
struct InkLifetimeTests {
    @Test
    func strokesRestartOneDeadlineAndStaleCallbacksCannotClearNewInk() {
        let clock = ScheduleProbe()
        let timer = InkLifetime(schedule: clock.schedule, now: { clock.now })
        var opacity: [Double?] = []
        var expirations = 0
        timer.onOpacity = { opacity.append($0) }
        timer.onExpire = { expirations += 1; timer.cancel() }

        let preferences = DrawingPreferences()
        timer.restart(preferences, hasInk: true, drawing: false)
        #expect(clock.delays == [3.5])
        timer.cancel()
        timer.restart(preferences, hasInk: true, drawing: true)
        clock.fire(0)
        #expect(!timer.isFading && clock.active == 0)
        timer.restart(preferences, hasInk: true, drawing: false)
        #expect(clock.delays == [3.5, 3.5])
        clock.fire(1)
        #expect(timer.isFading && clock.delays == [3.5, 3.5, 1.5])

        timer.cancel()
        #expect(opacity == [1.5, nil])
        timer.restart(preferences, hasInk: true, drawing: false)
        clock.fire(2)
        #expect(expirations == 0)
        clock.fire(3)
        clock.fire(4)
        #expect(expirations == 1 && !timer.isFading)
        timer.onExpire = nil
    }

    @Test
    func finiteUnlimitedAndImmediateErase() {
        let clock = ScheduleProbe()
        let timer = InkLifetime(schedule: clock.schedule, now: { clock.now })
        var expired = false
        timer.onExpire = { expired = true }
        var preferences = DrawingPreferences(seconds: 15)
        timer.restart(preferences, hasInk: true, drawing: false)
        preferences.unlimited = true
        timer.restart(preferences, hasInk: true, drawing: false)
        clock.fire(0)
        #expect(!expired && clock.active == 0)
        preferences.unlimited = false
        preferences.seconds = 3
        preferences.animate = false
        timer.restart(preferences, hasInk: true, drawing: false)
        #expect(clock.delays == [13.5, 3])
        clock.fire(1)
        #expect(expired && !timer.isFading)
    }

    @Test
    func overlayFadesAcrossDisplaysKeepsHistoryWhileDrawingAndClearsOnExit() throws {
        _ = NSApplication.shared
        let clock = ScheduleProbe()
        let timer = InkLifetime(schedule: clock.schedule, now: { clock.now })
        let suite = "GlowInk.Lifetime.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = DrawingSettings(defaults: defaults)
        let overlay = OverlayController(settings: PenSettings(), drawingSettings: settings, lifetime: timer)
        defer { overlay.synchronizeDisplays([]) }
        overlay.synchronizeDisplays([
            .init(id: 901, frame: CGRect(x: 0, y: 0, width: 220, height: 140), scale: 2),
            .init(id: 902, frame: CGRect(x: 220, y: 0, width: 220, height: 140), scale: 2)
        ])
        let layers = try [901, 902].map { id in
            try #require(overlay.panel(for: UInt32(id))?.contentView?.layer)
        }

        overlay.setDrawingMode(true)
        overlay.beginStroke(at: CGPoint(x: 90, y: 75))
        overlay.finishStroke()
        overlay.beginStroke(at: CGPoint(x: 290, y: 75))
        #expect(overlay.hasInk && clock.active == 0)
        settings.selectTimeout(15)
        overlay.continueStroke(to: CGPoint(x: 310, y: 75))
        #expect(overlay.hasInk && clock.active == 0)
        overlay.finishStroke()
        #expect(clock.delays == [3.5, 13.5])
        clock.fire(1)
        #expect(layers.allSatisfy { $0.opacity == 0 && $0.animation(forKey: "inkFade") != nil })
        let panel = try #require(overlay.panel(for: 901))
        let surface = try #require(panel.contentView as? LaserSurfaceView)
        let point = CGPoint(x: 150, y: 90)
        let hover = try #require(NSEvent.mouseEvent(with: .mouseMoved, location: point, modifierFlags: [],
                                                   timestamp: 0, windowNumber: panel.windowNumber,
                                                   context: nil, eventNumber: 1, clickCount: 0, pressure: 0))
        surface.mouseMoved(with: hover)
        #expect(timer.isFading && clock.active == 1)
        let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [],
                                                  timestamp: 0, windowNumber: panel.windowNumber,
                                                  context: nil, eventNumber: 2, clickCount: 1, pressure: 1))
        surface.mouseDown(with: down)
        #expect(surface.renderer.isDrawing && clock.active == 0)
        #expect(layers.allSatisfy { $0.opacity == 1 && $0.animation(forKey: "inkFade") == nil })
        clock.fire(2)
        #expect(overlay.hasInk)
        overlay.finishStroke()
        clock.fire(3)
        clock.fire(4)
        #expect(!overlay.hasInk && !overlay.canUndo && !overlay.canRedo && overlay.isDrawingMode)

        overlay.beginStroke(at: CGPoint(x: 90, y: 75))
        overlay.finishStroke()
        overlay.undo()
        #expect(!overlay.hasInk && overlay.canRedo && clock.active == 0)
        overlay.redo()
        #expect(overlay.hasInk && clock.active == 1)
        overlay.setDrawingMode(false)
        #expect(!overlay.hasInk && !overlay.canRedo && clock.active == 0)
        #expect(overlay.panel(for: 901)?.ignoresMouseEvents == true)

        overlay.setDrawingMode(true)
        overlay.beginStroke(at: CGPoint(x: 90, y: 75))
        overlay.finishStroke()
        settings.preferences.exitAfterTimeout = true
        clock.fire(clock.delays.count - 1)
        clock.fire(clock.delays.count - 1)
        #expect(!overlay.isDrawingMode && !overlay.hasInk)
    }

    @Test
    func overlayFadesAcrossDisplaysAndRecoversOnColourSelection() throws {
        _ = NSApplication.shared
        let clock = ScheduleProbe()
        let timer = InkLifetime(schedule: clock.schedule, now: { clock.now })
        let suite = "GlowInk.ColourActivity.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let drawing = DrawingSettings(defaults: defaults)
        let pen = PenSettings(preferences: AppearancePreferences(defaults: defaults))
        let overlay = OverlayController(settings: pen, drawingSettings: drawing, lifetime: timer)
        defer { overlay.synchronizeDisplays([]) }
        overlay.synchronizeDisplays([
            .init(id: 911, frame: CGRect(x: 0, y: 0, width: 220, height: 140), scale: 2),
            .init(id: 912, frame: CGRect(x: 220, y: 0, width: 220, height: 140), scale: 2)
        ])
        let layers = try [911, 912].map { id in
            try #require(overlay.panel(for: UInt32(id))?.contentView?.layer)
        }
        pen.selectColour(.laserRed)
        #expect(!overlay.isDrawingMode && clock.active == 0)
        overlay.setDrawingMode(true)
        overlay.beginStroke(at: CGPoint(x: 90, y: 70))
        overlay.finishStroke()
        clock.fire(0)
        #expect(timer.isFading && layers.allSatisfy { $0.opacity == 0 })
        pen.appearance.color = LaserColor(0x518262)
        #expect(timer.isFading && clock.delays.count == 2)
        pen.selectColour(pen.appearance.color)
        #expect(overlay.hasInk && !timer.isFading && clock.active == 1 && clock.delays.last == 3.5)
        #expect(layers.allSatisfy { $0.opacity == 1 && $0.animation(forKey: "inkFade") == nil })
        clock.fire(1)
        #expect(overlay.hasInk && clock.active == 1)

        let blue = try #require(LaserColor(native: NSColor(srgbRed: 0.12, green: 0.45, blue: 0.90, alpha: 1)))
        pen.selectColour(blue)
        pen.selectColour(.white)
        #expect(clock.active == 1)
        overlay.beginStroke(at: CGPoint(x: 290, y: 70))
        pen.selectColour(blue)
        #expect(clock.active == 0)
        overlay.finishStroke()
        #expect(clock.active == 1 && clock.delays.last == 3.5)
        clock.fire(clock.delays.count - 1)
        clock.fire(clock.delays.count - 1)
        #expect(!overlay.hasInk && clock.active == 0 && overlay.isDrawingMode)
        pen.selectColour(.laserRed)
        #expect(!overlay.hasInk && clock.active == 0)
        drawing.selectTimeout(nil)
        overlay.beginStroke(at: CGPoint(x: 90, y: 90))
        overlay.finishStroke()
        pen.selectColour(blue)
        #expect(overlay.hasInk && clock.active == 0)
    }

    @Test
    func shortTimeoutCapsFadeAndLateCallbacksUseOriginalDeadline() {
        let scheduler = ScheduleProbe()
        let timer = InkLifetime(schedule: scheduler.schedule, now: { scheduler.now })
        var fade: Double?
        var erasedAt: Double?
        timer.onOpacity = { fade = $0 }
        timer.onExpire = { erasedAt = scheduler.now }
        let preferences = DrawingPreferences(seconds: 1, fadeDuration: 5)
        timer.restart(preferences, hasInk: true, drawing: false)
        #expect(scheduler.delays == [0.5])
        scheduler.fire(0, at: 0.75)
        #expect(fade == 0.25)
        #expect(scheduler.delays == [0.5, 0.25])
        scheduler.fire(1)
        #expect(erasedAt == 1)
    }

    @Test
    func overdueInkCannotBeRecoveredBeforeDelayedCallbackRuns() {
        let clock = ScheduleProbe()
        let timer = InkLifetime(schedule: clock.schedule, now: { clock.now })
        var expirations = 0
        timer.onExpire = { expirations += 1 }
        timer.restart(DrawingPreferences(), hasInk: true, drawing: false)
        clock.fire(0)
        clock.advance(to: 5)
        timer.expireIfDue()
        clock.fire(1)
        #expect(expirations == 1)
    }

    @Test(arguments: [0.35, 0.8, 2.0])
    func migratesLegacyDefaultAndPreservesOtherFadeValues(legacyFade: Double) throws {
        let suite = "GlowInk.Migration.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let original = DrawingPreferences(seconds: 12, fadeDuration: legacyFade)
        defaults.set(try PropertyListEncoder().encode(original), forKey: "drawingPreferences.v1")
        let settings = DrawingSettings(defaults: defaults)
        #expect(settings.preferences.fadeDuration == (legacyFade == 0.35 ? 1.5 : legacyFade))
        #expect(settings.preferences.seconds == 12)
        settings.preferences.fadeDuration = 0.35
        #expect(DrawingSettings(defaults: defaults).preferences.fadeDuration == 0.35)
    }

    @Test
    func preferencesAndToolbarPositionPersist() throws {
        let suite = "GlowInk.Settings.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = DrawingSettings(defaults: defaults)
        settings.selectTimeout(27)
        settings.selectTimeout(nil)
        settings.preferences.animate = false
        settings.preferences.fadeDuration = 1.7
        settings.preferences.clearOnExit = false
        settings.preferences.exitAfterTimeout = true
        settings.toolbarPosition = CGPoint(x: -200, y: 500)
        settings.toolbarVisible = false
        let reopened = DrawingSettings(defaults: try #require(UserDefaults(suiteName: suite)))
        #expect(reopened.preferences == settings.preferences)
        #expect(reopened.toolbarPosition == settings.toolbarPosition)
        #expect(!reopened.toolbarVisible)
    }
}

@MainActor
private final class ScheduleProbe {
    private var actions: [@MainActor () -> Void] = []
    private var pending: Set<Int> = []
    private var deadlines: [Double] = []
    private(set) var now: Double = 0
    private(set) var delays: [Double] = []
    var active: Int { pending.count }

    func schedule(_ delay: Double, _ action: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
        let index = actions.count
        actions.append(action)
        delays.append(delay)
        deadlines.append(now + delay)
        pending.insert(index)
        return { [weak self] in self?.pending.remove(index) }
    }

    func advance(to time: Double) { now = max(now, time) }

    func fire(_ index: Int, at time: Double? = nil) {
        if pending.remove(index) != nil { advance(to: time ?? deadlines[index]) }
        actions[index]()
    }
}
