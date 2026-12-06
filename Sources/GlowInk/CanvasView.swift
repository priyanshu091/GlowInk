import AppKit
import SwiftUI

@MainActor
final class InkSession: ObservableObject {
    @Published private(set) var canUndo = false
    let renderer = LaserRenderer()
    weak var canvas: InkCanvasView?

    func finish() {
        canvas?.invalidate(renderer.finish())
        updateHistory()
    }

    func undo() {
        canvas?.invalidate(renderer.undo())
        updateHistory()
    }

    func clear() {
        canvas?.invalidate(renderer.clear())
        updateHistory()
    }

    private func updateHistory() {
        if canUndo != renderer.canUndo { canUndo = renderer.canUndo }
    }
}

struct InkCanvas: NSViewRepresentable {
    let session: InkSession
    let appearance: LaserAppearance

    func makeNSView(context: Context) -> InkCanvasView {
        let canvas = InkCanvasView(session: session, appearance: appearance)
        session.canvas = canvas
        return canvas
    }

    func updateNSView(_ canvas: InkCanvasView, context: Context) {
        canvas.penAppearance = appearance
    }
}

class LaserSurfaceView: NSView {
    let renderer: LaserRenderer

    init(renderer: LaserRenderer) {
        self.renderer = renderer
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Programmatic view") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateBackingScale()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateBackingScale()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(dirtyRect)
        renderer.draw(in: context, dirtyRect: dirtyRect, includes: needsToDraw)
    }

    func invalidate(_ rects: [CGRect]) {
        for rect in rects {
            let visible = rect.intersection(bounds)
            if !visible.isEmpty { setNeedsDisplay(visible) }
        }
    }

    private func updateBackingScale() {
        renderer.setBackingScale(window?.backingScaleFactor ?? 1)
        needsDisplay = true
    }
}

final class InkCanvasView: LaserSurfaceView {
    private let session: InkSession
    var penAppearance: LaserAppearance

    init(session: InkSession, appearance: LaserAppearance) {
        self.session = session
        penAppearance = appearance
        super.init(renderer: session.renderer)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseDown(with event: NSEvent) {
        invalidate(renderer.begin(at: point(for: event), appearance: penAppearance))
    }

    override func mouseDragged(with event: NSEvent) {
        invalidate(renderer.append(point(for: event)))
    }

    override func mouseUp(with event: NSEvent) {
        invalidate(renderer.append(point(for: event)))
        session.finish()
    }

    private func point(for event: NSEvent) -> CGPoint {
        let point = convert(event.locationInWindow, from: nil)
        return CGPoint(
            x: min(max(bounds.minX, point.x), bounds.maxX),
            y: min(max(bounds.minY, point.y), bounds.maxY)
        )
    }
}

struct PenPreview: NSViewRepresentable {
    let appearance: LaserAppearance

    func makeNSView(context: Context) -> PreviewView {
        PreviewView(appearance: appearance)
    }

    func updateNSView(_ view: PreviewView, context: Context) {
        view.penAppearance = appearance
    }
}

final class PreviewView: LaserSurfaceView {
    var penAppearance: LaserAppearance {
        didSet {
            if penAppearance != oldValue {
                renderedSize = nil
                needsDisplay = true
            }
        }
    }

    private var renderedSize: CGSize?

    init(appearance: LaserAppearance) {
        penAppearance = appearance
        super.init(renderer: LaserRenderer())
    }

    override func draw(_ dirtyRect: NSRect) {
        if bounds.size != renderedSize, bounds.width > 0, bounds.height > 0 {
            renderedSize = bounds.size
            _ = renderer.clear()
            func point(_ fraction: Double) -> CGPoint {
                CGPoint(
                    x: bounds.width * (0.15 + fraction * 0.70),
                    y: bounds.height * (0.50 + sin(fraction * .pi * 2) * 0.19 + fraction * 0.10)
                )
            }
            _ = renderer.begin(at: point(0), appearance: penAppearance)
            for step in 1...48 { _ = renderer.append(point(Double(step) / 48)) }
            renderer.finish()
        }
        super.draw(dirtyRect)
    }
}
