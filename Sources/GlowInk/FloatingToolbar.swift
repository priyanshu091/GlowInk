import AppKit
import SwiftUI

@MainActor
final class FloatingToolbar: ObservableObject {
    struct State: Equatable {
        var drawing = false
        var undo = false
        var redo = false
        var ink = false
    }

    @Published var state = State()
    private let drawing: DrawingSettings
    private(set) var panel: NSPanel?

    init(drawing: DrawingSettings) { self.drawing = drawing }

    func install(pen: PenSettings, shortcuts: GlobalShortcuts = GlobalShortcuts(), perform: @escaping (ToolbarAction) -> Void) {
        let window = ToolbarPanel(contentRect: CGRect(x: 0, y: 0, width: 520, height: 48),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.title = "GlowInk Toolbar"
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.hidesOnDeactivate = false
        window.becomesKeyOnlyIfNeeded = true
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary,
                                     .stationary, .ignoresCycle]
        let root = ToolbarContents(toolbar: self, pen: pen, drawing: drawing, shortcuts: shortcuts, perform: perform)
        let host = ToolbarHost(rootView: root)
        window.contentView = host
        window.setContentSize(host.fittingSize)
        panel = window
        reposition()
        show(drawing.toolbarVisible)
    }

    func show(_ visible: Bool) {
        if drawing.toolbarVisible != visible { drawing.toolbarVisible = visible }
        if visible {
            reposition()
            if panel?.isVisible == false { panel?.orderFrontRegardless() }
            panel?.ignoresMouseEvents = false
        } else {
            panel?.orderOut(nil)
        }
    }

    func close() { panel?.orderOut(nil) }

    func reposition() {
        guard let panel,
              let screen = preferredScreen(for: drawing.toolbarPosition.map { CGRect(origin: $0, size: panel.frame.size) })
        else { return }
        let initial = CGPoint(x: screen.visibleFrame.midX - panel.frame.width / 2,
                              y: screen.visibleFrame.maxY - panel.frame.height - 14)
        move(to: drawing.toolbarPosition ?? initial, screen: screen, persist: true)
    }

    func drag(to point: CGPoint, persist: Bool) {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
            ?? preferredScreen(for: panel?.frame)
        if let screen { move(to: point, screen: screen, persist: persist) }
    }

    private func preferredScreen(for desired: CGRect?) -> NSScreen? {
        if let desired {
            let overlap = NSScreen.screens.map { screen -> (NSScreen, CGFloat) in
                let intersection = screen.visibleFrame.intersection(desired)
                return (screen, intersection.isNull ? 0 : intersection.width * intersection.height)
            }
            if let best = overlap.max(by: { $0.1 < $1.1 }), best.1 > 0 { return best.0 }
        }
        return NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
    }

    private func move(to point: CGPoint, screen: NSScreen, persist: Bool) {
        guard let panel else { return }
        let frame = screen.visibleFrame.insetBy(dx: 5, dy: 5)
        let position = CGPoint(
            x: max(frame.minX, min(point.x, frame.maxX - panel.frame.width)),
            y: max(frame.minY, min(point.y, frame.maxY - panel.frame.height))
        )
        panel.setFrameOrigin(position)
        if persist, drawing.toolbarPosition != position { drawing.toolbarPosition = position }
    }
}

private final class ToolbarHost: NSHostingView<ToolbarContents> {
    private var pointerTracking: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let pointerTracking { removeTrackingArea(pointerTracking) }
        let area = NSTrackingArea(rect: .zero,
                                  options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect,
                                            .enabledDuringMouseDrag],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        pointerTracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        NSCursor.arrow.set()
    }
}

private final class ToolbarPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

enum ToolbarAction {
    case toggleDrawing, undo, redo, clear, settings, timeout, hide

    var shortcut: GlobalShortcuts.Command? {
        switch self {
        case .toggleDrawing: .draw
        case .undo: .undo
        case .redo: .redo
        case .clear: .clear
        case .hide: .toolbar
        default: nil
        }
    }
}

private struct ToolbarContents: View {
    @ObservedObject var toolbar: FloatingToolbar
    @ObservedObject var pen: PenSettings
    @ObservedObject var drawing: DrawingSettings
    @ObservedObject var shortcuts: GlobalShortcuts
    let perform: (ToolbarAction) -> Void

    private let presets: [(String, LaserColor)] = [
        ("Red", .laserRed), ("Green", LaserColor(0x18DB65)),
        ("Blue", LaserColor(0x2A87FF)), ("Yellow", LaserColor(0xFFD324))
    ]

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.secondary)
                .frame(width: 17, height: 29)
                .overlay { ToolbarDragHandle(toolbar: toolbar).help("Move toolbar") }

            Button { perform(.toggleDrawing) } label: {
                Label(toolbar.state.drawing ? "On" : "Off", systemImage: "pencil.tip")
                    .padding(.horizontal, 6)
                    .frame(height: 27)
                    .background(toolbar.state.drawing ? Color.accentColor : Color.secondary.opacity(0.16),
                                in: RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(toolbar.state.drawing ? "Disable Drawing Mode" : "Enable Drawing Mode")
            .help(shortcuts.tooltip(for: .draw))

            divider
            ForEach(presets, id: \.0) { name, color in
                Button { pen.appearance.color = color } label: {
                    Circle().fill(Color(.sRGB, red: color.red, green: color.green, blue: color.blue))
                        .frame(width: 12, height: 12)
                        .padding(3)
                        .overlay {
                            Circle().strokeBorder(.primary.opacity(pen.appearance.color == color ? 0.9 : 0),
                                                  lineWidth: 1.4)
                        }
                }
                .buttonStyle(.plain)
                .help(name)
                .accessibilityLabel(name)
                .accessibilityAddTraits(pen.appearance.color == color ? .isSelected : [])
            }
            ColorPicker("Custom laser colour", selection: customColor, supportsOpacity: false)
                .labelsHidden()
                .help("Custom laser colour")

            Menu {
                ForEach([1.0, 2, 4.5, 6, 9, 12, 15], id: \.self) { width in
                    Button {
                        pen.appearance.thickness = width
                    } label: {
                        if pen.appearance.thickness == width {
                            Label(widthLabel(width), systemImage: "checkmark")
                        } else {
                            Text(widthLabel(width))
                        }
                    }
                }
                Divider()
                Button("Custom Thickness…") { perform(.settings) }
            } label: {
                Text(widthLabel(pen.appearance.thickness)).monospacedDigit()
            }
            .fixedSize()
            .help("Pen thickness")

            divider
            icon("arrow.uturn.backward", "Undo", .undo, enabled: toolbar.state.undo)
            icon("arrow.uturn.forward", "Redo", .redo, enabled: toolbar.state.redo)
            icon("trash", "Clear All", .clear, enabled: toolbar.state.ink)

            divider
            Menu {
                Button("Unlimited ∞") { drawing.selectTimeout(nil) }
                ForEach([3, 5, 10, 15, 30, 60], id: \.self) { time in
                    Button("\(time) seconds") { drawing.selectTimeout(time) }
                }
                Divider()
                Button("Custom Timeout…") { perform(.timeout) }
            } label: {
                Label(drawing.preferences.unlimited ? "∞" : "\(drawing.preferences.seconds)s",
                      systemImage: "timer")
                    .monospacedDigit()
            }
            .fixedSize()
            .help("Automatic erase timeout")
            icon("gearshape", "Settings", .settings)
            icon("xmark", "Hide Toolbar", .hide)
        }
        .controlSize(.small)
        .padding(.horizontal, 10)
        .frame(height: 42)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.18)) }
        .preferredColorScheme(.dark)
        .fixedSize()
    }

    private var divider: some View { Divider().frame(height: 17) }

    private func widthLabel(_ width: Double) -> String {
        width.formatted(.number.precision(.fractionLength(0...1))) + " pt"
    }

    private func icon(_ symbol: String, _ label: String, _ action: ToolbarAction, enabled: Bool = true) -> some View {
        Button { perform(action) } label: {
            Image(systemName: symbol).frame(width: 19, height: 27).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .help(action.shortcut.map { shortcuts.tooltip(for: $0, title: label) } ?? label)
        .accessibilityLabel(label)
    }

    private var customColor: Binding<Color> {
        Binding {
            let color = pen.appearance.color
            return Color(.sRGB, red: color.red, green: color.green, blue: color.blue)
        } set: { value in
            guard let rgb = NSColor(value).usingColorSpace(.sRGB) else { return }
            pen.appearance.color = LaserColor(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent)
                .normalized
        }
    }
}

private struct ToolbarDragHandle: NSViewRepresentable {
    let toolbar: FloatingToolbar
    func makeNSView(context: Context) -> Handle { Handle(toolbar: toolbar) }
    func updateNSView(_ view: Handle, context: Context) {}

    final class Handle: NSView {
        weak var toolbar: FloatingToolbar?
        private var offset: CGPoint?

        init(toolbar: FloatingToolbar) {
            self.toolbar = toolbar
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Programmatic view") }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

        override func mouseDown(with event: NSEvent) {
            guard let origin = window?.frame.origin else { return }
            let cursor = NSEvent.mouseLocation
            offset = CGPoint(x: cursor.x - origin.x, y: cursor.y - origin.y)
        }

        override func mouseDragged(with event: NSEvent) { move(persist: false) }

        override func mouseUp(with event: NSEvent) {
            move(persist: true)
            offset = nil
        }

        private func move(persist: Bool) {
            guard let offset else { return }
            let cursor = NSEvent.mouseLocation
            toolbar?.drag(to: CGPoint(x: cursor.x - offset.x, y: cursor.y - offset.y), persist: persist)
        }
    }
}
