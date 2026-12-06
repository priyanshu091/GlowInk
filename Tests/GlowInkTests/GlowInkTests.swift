import AppKit
import Testing
@testable import GlowInk

@Suite(.serialized)
@MainActor
struct GlowInkTests {
    @Test
    func nativeCustomColoursRenderAndSurviveHistoryAndReload() throws {
        let suite = "GlowInk.CustomColour.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppearancePreferences(defaults: defaults)
        let pen = PenSettings(preferences: preferences)
        let renderer = LaserRenderer()
        renderer.setBackingScale(2)
        let raster = try RasterProbe()
        let red = CGPoint(x: 40, y: 50)
        let custom = CGPoint(x: 110, y: 50)

        _ = renderer.begin(at: red, appearance: pen.appearance)
        let teal = try #require(LaserColor(native: NSColor(srgbRed: 0.18, green: 0.76, blue: 0.58, alpha: 1)))
        pen.selectColour(teal)
        renderer.finish()
        _ = renderer.begin(at: custom, appearance: pen.appearance)
        renderer.finish()
        raster.render(renderer)

        let redCore = raster.pixel(x: 40, y: 50)
        let body = raster.pixel(x: 111.25, y: 50)
        let glow = raster.pixel(x: 115, y: 50)
        let core = raster.pixel(x: 110, y: 50)
        #expect(redCore.red > redCore.green && redCore.red >= 240)
        #expect(body.green > body.blue && body.blue > body.red && body.alpha == 255)
        #expect(glow.alpha > 0 && glow.alpha < body.alpha && glow.green > glow.blue && glow.blue > glow.red)
        #expect(min(core.red, core.green, core.blue) > 215)
        _ = renderer.undo()
        raster.render(renderer)
        #expect(raster.pixel(x: 40, y: 50) == redCore)
        #expect(raster.pixel(x: 110, y: 50).alpha == 0)
        _ = renderer.redo()
        raster.render(renderer)
        #expect(raster.pixel(x: 110, y: 50) == core)
        #expect(raster.pixel(x: 111.25, y: 50) == body)
        #expect(PenSettings(preferences: preferences).appearance.color == teal)

        let gray = try #require(LaserColor(native: NSColor(white: 0.5, alpha: 1)))
        #expect(abs(gray.red - gray.green) < 0.0001 && abs(gray.green - gray.blue) < 0.0001)
        let p3 = try #require(LaserColor(native: NSColor(displayP3Red: 0.1, green: 0.8, blue: 0.3, alpha: 1)))
        #expect(p3.green > p3.blue && p3.blue > p3.red)
        #expect([p3.red, p3.green, p3.blue].allSatisfy { (0...1).contains($0) })
    }

    @Test
    func dotAndThreeLaserLayers() throws {
        let renderer = LaserRenderer()
        renderer.setBackingScale(2)
        let point = CGPoint(x: 62, y: 60)
        _ = renderer.begin(at: point, appearance: .standard)

        let active = try RasterProbe()
        active.render(renderer)
        let core = active.pixel(x: 62, y: 60)
        let body = active.pixel(x: 63.5, y: 60)
        let halo = active.pixel(x: 67, y: 60)
        #expect(core.red == 255 && (218...235).contains(core.green) && core.alpha == 255)
        #expect(body.red >= 245 && body.green <= 70 && body.alpha >= 245)
        #expect((40...140).contains(halo.alpha) && halo.red > halo.green * 5)
        #expect(active.pixel(x: 75, y: 60).alpha < halo.alpha)
        #expect(active.pixel(x: 81, y: 60).alpha == 0)
        #expect(abs(active.pixel(x: 56.5, y: 60).alpha - halo.alpha) <= 1)

        renderer.finish()
        let finished = try RasterProbe()
        finished.render(renderer)
        #expect(finished.pixel(x: 62, y: 60) == core)
        #expect(renderer.canUndo && !renderer.isDrawing)
    }

    @Test
    func straightLineAndRetinaTileBoundaries() throws {
        let renderer = LaserRenderer()
        renderer.setBackingScale(2)
        addStroke(renderer, [CGPoint(x: 18, y: 48), CGPoint(x: 303, y: 48)])
        let raster = try RasterProbe()
        raster.render(renderer)

        let reference = raster.pixel(x: 80, y: 48)
        #expect(reference.green > 215)
        for x in [20.0, 127.5, 128, 128.5, 255.5, 256, 256.5, 300] {
            #expect(raster.pixel(x: x, y: 48) == reference)
        }
        #expect(raster.pixel(x: 14, y: 48).alpha < 150)
        #expect(raster.pixel(x: 305, y: 48).alpha > 80)
    }

    @Test
    func curvesCirclesAndHandwriting() throws {
        let renderer = LaserRenderer()
        renderer.setBackingScale(2)
        let wave = (0...80).map { index in
            CGPoint(x: 16 + Double(index) * 3.5, y: 140 + sin(Double(index) * 0.10) * 16)
        }
        let circle = (0...84).map { index in
            let angle = Double(index) / 84 * .pi * 2
            return CGPoint(x: 83 + cos(angle) * 32, y: 54 + sin(angle) * 32)
        }
        addStroke(renderer, wave)
        addStroke(renderer, circle)
        addStroke(renderer, [CGPoint(x: 172, y: 36), CGPoint(x: 172, y: 78)])
        addStroke(renderer, [CGPoint(x: 200, y: 36), CGPoint(x: 200, y: 78)])
        addStroke(renderer, [CGPoint(x: 173, y: 56), CGPoint(x: 199, y: 56)])
        addStroke(renderer, [CGPoint(x: 230, y: 36), CGPoint(x: 230, y: 60)])
        addStroke(renderer, [CGPoint(x: 230, y: 73)])
        let raster = try RasterProbe()
        raster.render(renderer)

        for point in wave + circle {
            #expect(raster.pixel(x: point.x, y: point.y).alpha > 200)
        }
        #expect(raster.pixel(x: 83, y: 54).alpha == 0)
        #expect(raster.pixel(x: 190, y: 56).alpha == 255)
        #expect(raster.pixel(x: 190, y: 76).alpha < 35)
        #expect(raster.pixel(x: 230, y: 73).green > 215)
    }

    @Test
    func undoAndClearRestoreContent() throws {
        let renderer = LaserRenderer()
        renderer.setBackingScale(2)
        let first = CGPoint(x: 40, y: 50)
        let second = CGPoint(x: 78, y: 55)
        addStroke(renderer, [first, CGPoint(x: 140, y: 50)])
        var blue = LaserAppearance.standard
        blue.color = LaserColor(0x2A87FF)
        addStroke(renderer, [second, CGPoint(x: 78, y: 44)], appearance: blue)

        let raster = try RasterProbe()
        raster.render(renderer)
        #expect(raster.pixel(x: 78, y: 50).blue > raster.pixel(x: 78, y: 50).red)
        #expect(!renderer.undo().isEmpty)
        raster.render(renderer)
        #expect(raster.pixel(x: 78, y: 50).red > raster.pixel(x: 78, y: 50).blue)
        #expect(renderer.canUndo)
        _ = renderer.begin(at: CGPoint(x: 149, y: 125), appearance: .standard)
        #expect(!renderer.clear().isEmpty)
        raster.render(renderer)
        #expect(raster.pixel(x: 40, y: 50).alpha == 0)
        #expect(raster.pixel(x: 149, y: 125).alpha == 0)
        #expect(!renderer.canUndo && !renderer.isDrawing)
    }

    @Test
    func thicknessGlowCoreOpacityAndColorSettings() throws {
        let renderer = LaserRenderer()
        renderer.setBackingScale(2)
        let raster = try RasterProbe()
        var appearance = LaserAppearance.standard
        func drawAppearance() {
            _ = renderer.clear()
            addStroke(renderer, [CGPoint(x: 20, y: 48), CGPoint(x: 170, y: 48)], appearance: appearance)
            raster.render(renderer)
        }

        drawAppearance()
        let originalCore = raster.pixel(x: 64, y: 48)
        let originalHalo = raster.pixel(x: 64, y: 54)
        appearance.glowIntensity = 0.3
        drawAppearance()
        #expect(raster.pixel(x: 64, y: 54).alpha < originalHalo.alpha / 2)
        appearance.glowIntensity = 0
        drawAppearance()
        #expect(raster.pixel(x: 64, y: 54).alpha == 0)

        appearance.glowIntensity = 1
        appearance.glowRadius = 0
        drawAppearance()
        #expect(raster.pixel(x: 64, y: 62).alpha == 0)
        appearance.glowRadius = 20
        drawAppearance()
        #expect(raster.pixel(x: 64, y: 62).alpha > 20)

        appearance.thickness = 12
        drawAppearance()
        #expect(raster.pixel(x: 64, y: 52).alpha == 255)
        #expect(raster.pixel(x: 64, y: 52).green < 65)
        appearance.coreThickness = 5
        drawAppearance()
        #expect(raster.pixel(x: 64, y: 49.5).green > 215)
        appearance.coreBrightness = 0.4
        drawAppearance()
        #expect(raster.pixel(x: 64, y: 48).green < originalCore.green - 80)

        appearance.color = LaserColor(0x18DB65)
        appearance.opacity = 0.5
        drawAppearance()
        let body = raster.pixel(x: 64, y: 52)
        #expect((127...128).contains(body.alpha) && body.green > body.red * 5)
        #expect(raster.pixel(x: 64, y: 59).green > raster.pixel(x: 64, y: 59).red)
        appearance.opacity = 0
        drawAppearance()
        #expect(raster.pixel(x: 64, y: 48).alpha == 0)
    }

    @Test
    func crossingsAndBackingScaleChanges() throws {
        let renderer = LaserRenderer()
        var appearance = LaserAppearance.standard
        appearance.opacity = 0.5
        _ = renderer.begin(at: CGPoint(x: 15, y: 60), appearance: appearance)
        for point in [CGPoint(x: 250, y: 60), CGPoint(x: 80, y: 60), CGPoint(x: 80, y: 120),
                      CGPoint(x: 80, y: 20)] {
            _ = renderer.append(point)
        }
        let standard = try RasterProbe(scale: 1)
        standard.render(renderer)
        #expect((127...128).contains(standard.pixel(x: 80, y: 60).alpha))
        renderer.setBackingScale(2)

        let retina = try RasterProbe()
        retina.render(renderer)
        #expect((127...128).contains(retina.pixel(x: 80, y: 60).alpha))
        renderer.finish()
        renderer.setBackingScale(1)
        standard.render(renderer)
        #expect((127...128).contains(standard.pixel(x: 80, y: 60).alpha))
        #expect(standard.pixel(x: 180, y: 60).alpha == standard.pixel(x: 80, y: 60).alpha)
    }

    @Test
    func lightDarkAndStudyTextCompositing() throws {
        let renderer = LaserRenderer()
        renderer.setBackingScale(2)
        addStroke(renderer, [CGPoint(x: 30, y: 83), CGPoint(x: 260, y: 83)])
        let raster = try RasterProbe()

        raster.render(renderer, background: LaserColor(0xFFFFFF))
        let lightHalo = raster.pixel(x: 70, y: 88)
        #expect(lightHalo.red >= 245 && lightHalo.green < 225)
        raster.render(renderer, background: LaserColor(0x0E1116))
        let darkHalo = raster.pixel(x: 70, y: 88)
        #expect(darkHalo.red > 50 && darkHalo.green < 35)
        #expect(raster.pixel(x: 70, y: 83).green > 215)

        raster.render(renderer, background: .white, text: "Parallel rays meet at the focal point.")
        #expect(raster.pixel(x: 70, y: 83).green > 215)
        #expect(raster.pixel(x: 58, y: 79).green < 225)
    }

    @Test
    func appearancePreferencesSurviveReinitializationAndReset() throws {
        let suite = "GlowInkTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = PenSettings(preferences: AppearancePreferences(defaults: defaults))
        #expect(settings.appearance == .standard)
        let custom = LaserAppearance(thickness: 10, glowIntensity: 0.7, glowRadius: 9,
                                     coreThickness: 3, coreBrightness: 0.7, opacity: 0.68,
                                     color: LaserColor(0xB364FF))
        settings.appearance = custom
        let reopened = try #require(UserDefaults(suiteName: suite))
        let preferences = AppearancePreferences(defaults: reopened)
        #expect(preferences.load() == custom)
        settings.reset()
        #expect(preferences.load() == .standard)
        defaults.set(Data([0, 1]), forKey: "laserAppearance.v1")
        #expect(preferences.load() == .standard)
    }

    @Test
    func appKitMouseEventsReachCanvasAndHistoryControls() throws {
        _ = NSApplication.shared
        let session = InkSession()
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 340, height: 200),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let canvas = InkCanvasView(session: session, appearance: .standard)
        window.contentView = canvas
        session.canvas = canvas
        let events: [(NSEvent.EventType, CGPoint)] = [
            (.leftMouseDown, CGPoint(x: 28, y: 106)),
            (.leftMouseDragged, CGPoint(x: 85, y: 106)),
            (.leftMouseDragged, CGPoint(x: 196, y: 106)),
            (.leftMouseUp, CGPoint(x: 240, y: 106))
        ]
        for (type, point) in events {
            let event = try #require(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1
            ))
            switch type {
            case .leftMouseDown: canvas.mouseDown(with: event)
            case .leftMouseDragged: canvas.mouseDragged(with: event)
            case .leftMouseUp: canvas.mouseUp(with: event)
            default: break
            }
        }
        let raster = try RasterProbe(scale: Int(window.backingScaleFactor))
        raster.render(session.renderer)
        let local = canvas.convert(CGPoint(x: 142, y: 106), from: nil)
        #expect(raster.pixel(x: local.x, y: local.y).alpha == 255)
        #expect(session.canUndo)
        session.undo()
        #expect(!session.canUndo)
        raster.render(session.renderer)
        #expect(raster.pixel(x: local.x, y: local.y).alpha == 0)
        addStroke(session.renderer, [CGPoint(x: 70, y: 50)])
        session.clear()
        raster.render(session.renderer)
        #expect(raster.pixel(x: 70, y: 50).alpha == 0)
        window.close()
    }

    @Test
    func appKitViewRedrawsDamagedArea() {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 400),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let view = DamageProbeView(renderer: LaserRenderer())
        window.contentView = view
        window.orderBack(nil)
        view.displayIfNeeded()
        CATransaction.flush()
        view.drawn.removeAll()

        let damage = CGRect(x: 80, y: 90, width: 40, height: 44)
        view.setNeedsDisplay(damage)
        view.displayIfNeeded()
        CATransaction.flush()
        #expect(view.drawn.contains { $0.contains(damage) })
        #expect(view.drawn.allSatisfy { $0.width < 100 && $0.height < 100 })
        window.close()
    }

    @Test
    func longRapidStrokeBenchmark() throws {
        try benchmark(appearance: .standard, label: "default", events: 3_000)
        var wide = LaserAppearance.standard
        wide.thickness = 15
        wide.glowRadius = 20
        try benchmark(appearance: wide, label: "maximum width and radius", events: 1_000)
    }

    @Test
    func denseHistoryAndInputBurstBenchmark() throws {
        let renderer = LaserRenderer()
        renderer.setBackingScale(2)
        let raster = try RasterProbe(width: 640, height: 360)
        var wide = LaserAppearance.standard
        wide.thickness = 15
        wide.glowRadius = 20
        for row in 0..<240 {
            let points = (0...16).map { sample in
                CGPoint(x: 55 + 7 * Double(sample), y: 111 + sin(Double(sample + row) * 0.3) * 25)
            }
            addStroke(renderer, points, appearance: wide)
        }
        raster.render(renderer)
        let undoStart = DispatchTime.now().uptimeNanoseconds
        raster.renderDirty(renderer, rects: renderer.undo())
        let undo = Double(DispatchTime.now().uptimeNanoseconds - undoStart) / 1_000_000

        print("Dense-history undo and repaint \(undo) ms")
        for burst in [3, 8] {
            _ = renderer.begin(at: CGPoint(x: 35, y: 200), appearance: wide)
            var input: [Double] = []
            var frames: [Double] = []
            for frame in 0..<100 {
                let start = DispatchTime.now().uptimeNanoseconds
                var dirty: [CGRect] = []
                for sample in 0..<burst {
                    let step = Double(frame * burst + sample)
                    dirty += renderer.append(CGPoint(x: 320 + sin(step * 0.032) * 270,
                                                      y: 180 + cos(step * 0.08) * 130))
                }
                input.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
                raster.renderDirty(renderer, rects: dirty)
                frames.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
            }
            renderer.finish()
            print("Burst of \(burst) samples, input p95 \(input.sorted()[95]) ms, " +
                  "frame p95 \(frames.sorted()[95]) ms, worst \(frames.max() ?? 0) ms")
        }
        #expect(renderer.canUndo)
    }

    @Test
    func exhaustedUndoHistoryKeepsOlderInk() throws {
        let renderer = LaserRenderer()
        renderer.setBackingScale(2)
        for sequence in 1...180 {
            _ = renderer.begin(at: CGPoint(x: 65, y: 52), appearance: .standard)
            renderer.finish(sequence: UInt64(sequence))
        }
        var undos = 0
        while renderer.canUndo {
            _ = renderer.undo()
            undos += 1
        }
        #expect((1...128).contains(undos))
        #expect(renderer.retiredSequence == 180 - UInt64(undos))
        let raster = try RasterProbe()
        raster.render(renderer)
        #expect(raster.pixel(x: 65, y: 52).alpha == 255)
        _ = renderer.clear()
        #expect(!renderer.hasInk && renderer.retiredSequence == 0)
    }

    private func benchmark(appearance: LaserAppearance, label: String, events: Int) throws {
        let renderer = LaserRenderer()
        renderer.setBackingScale(2)
        let raster = try RasterProbe(width: 1040, height: 580)
        for row in 0..<30 {
            let y = 14 + Double(row) * 17
            addStroke(renderer, [CGPoint(x: 15, y: y), CGPoint(x: 1025, y: y)])
        }
        raster.render(renderer)

        let start = CGPoint(x: 20, y: 290)
        _ = renderer.begin(at: start, appearance: appearance)
        var times: [Double] = []
        times.reserveCapacity(events)
        for index in 1...events {
            let fraction = Double(index % 180) / 179
            let x = index / 180 % 2 == 0 ? 20 + fraction * 995 : 1015 - fraction * 995
            let y = 286 + sin(Double(index) * 0.05) * 240
            let before = DispatchTime.now().uptimeNanoseconds
            let dirty = renderer.append(CGPoint(x: x, y: y))
            raster.renderDirty(renderer, rects: dirty)
            times.append(Double(DispatchTime.now().uptimeNanoseconds - before) / 1_000_000)
        }
        let beforeCommit = DispatchTime.now().uptimeNanoseconds
        renderer.finish()
        let commit = Double(DispatchTime.now().uptimeNanoseconds - beforeCommit) / 1_000_000
        let sorted = times.sorted()
        let p95 = sorted[events * 95 / 100]
        let p99 = sorted[events * 99 / 100]
        func milliseconds(_ value: Double) -> String {
            value.formatted(.number.precision(.fractionLength(2))) + " ms"
        }
        print("Renderer benchmark (\(label), \(events) updates) " +
              "median \(milliseconds(sorted[events / 2])), p95 \(milliseconds(p95)), " +
              "p99 \(milliseconds(p99)), commit \(milliseconds(commit))")
        #expect(renderer.canUndo && !renderer.isDrawing)
        raster.render(renderer)
        #expect(raster.pixel(x: 20, y: 290).alpha > 180)
    }

    private func addStroke(_ renderer: LaserRenderer, _ points: [CGPoint], appearance: LaserAppearance = .standard) {
        guard let first = points.first else { return }
        _ = renderer.begin(at: first, appearance: appearance)
        for point in points.dropFirst() { _ = renderer.append(point) }
        renderer.finish()
    }
}

private final class DamageProbeView: LaserSurfaceView {
    var drawn: [CGRect] = []

    override func draw(_ dirtyRect: NSRect) {
        drawn.append(dirtyRect)
        super.draw(dirtyRect)
    }
}

@MainActor
private struct RasterProbe {
    struct Pixel: Equatable {
        let red: Int
        let green: Int
        let blue: Int
        let alpha: Int
    }

    private let context: CGContext
    private let width: Int
    private let height: Int
    private let scale: Int

    init(width: Int = 320, height: Int = 180, scale: Int = 2) throws {
        self.width = width
        self.height = height
        self.scale = scale
        context = try #require(CGContext(
            data: nil, width: width * scale, height: height * scale, bitsPerComponent: 8,
            bytesPerRow: width * scale * 4, space: TileRaster.colorSpace, bitmapInfo: TileRaster.bitmapInfo.rawValue
        ))
        context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    }

    func render(_ renderer: LaserRenderer, background: LaserColor? = nil, text: String? = nil) {
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.clear(bounds)
        if let background {
            context.setFillColor(red: background.red, green: background.green, blue: background.blue, alpha: 1)
            context.fill(bounds)
        }
        if let text {
            let font = CTFontCreateWithName("Helvetica" as CFString, 14, nil)
            let attributed = NSAttributedString(
                string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]
            )
            context.textPosition = CGPoint(x: 42, y: 76)
            CTLineDraw(CTLineCreateWithAttributedString(attributed), context)
        }
        renderer.draw(in: context, dirtyRect: bounds)
    }

    func renderDirty(_ renderer: LaserRenderer, rects: [CGRect]) {
        let dirty = rects.reduce(CGRect.null) { $0.union($1) }
        guard !dirty.isNull else { return }
        context.clear(dirty)
        renderer.draw(in: context, dirtyRect: dirty)
    }

    func pixel(x: Double, y: Double) -> Pixel {
        let column = Int(x * Double(scale))
        let row = height * scale - 1 - Int(y * Double(scale))
        let bytes = context.data!.assumingMemoryBound(to: UInt8.self).advanced(by: row * context.bytesPerRow + column * 4)
        return Pixel(red: Int(bytes[2]), green: Int(bytes[1]), blue: Int(bytes[0]), alpha: Int(bytes[3]))
    }
}
