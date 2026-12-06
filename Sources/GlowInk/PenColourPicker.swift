import AppKit
import SwiftUI

@MainActor
final class PenColourPicker: NSObject, NSWindowDelegate {
    private weak var settings: PenSettings?
    private var synchronizing = false
    private var selecting = false

    init(settings: PenSettings) { self.settings = settings }

    func open() {
        guard let settings else { return }
        let panel = NSColorPanel.shared
        panel.delegate = self
        panel.setTarget(self)
        panel.setAction(#selector(colourSelected(_:)))
        panel.isContinuous = true
        panel.showsAlpha = false
        panel.collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary]
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 2)
        synchronize(settings.appearance.color, in: panel)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        settings.onColourPanelWindowChange?()
    }

    func synchronizeIfVisible(_ colour: LaserColor) {
        guard !selecting, NSColorPanel.sharedColorPanelExists,
              NSColorPanel.shared.isVisible, NSColorPanel.shared.delegate === self else { return }
        synchronize(colour, in: NSColorPanel.shared)
    }

    private func synchronize(_ colour: LaserColor, in panel: NSColorPanel) {
        guard LaserColor(native: panel.color) != colour else { return }
        synchronizing = true
        defer { synchronizing = false }
        panel.color = NSColor(srgbRed: colour.red, green: colour.green, blue: colour.blue, alpha: 1)
    }

    @objc func colourSelected(_ panel: NSColorPanel) {
        guard !synchronizing, let colour = LaserColor(native: panel.color) else { return }
        selecting = true
        defer { selecting = false }
        settings?.selectColour(colour)
    }

    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in self?.settings?.onColourPanelWindowChange?() }
    }
}

extension LaserColor {
    init?(native colour: NSColor) {
        // Convert greyscale and wide-gamut input before accessing RGB components.
        // The renderer uses sRGB, so clip components outside its supported gamut.
        guard let rgb = colour.usingColorSpace(.extendedSRGB) else { return nil }
        let components = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent]
        guard components.allSatisfy(\.isFinite) else { return nil }
        self = LaserColor(red: components[0], green: components[1], blue: components[2]).normalized
    }
}

struct CustomPenColourButton: View {
    @ObservedObject var settings: PenSettings

    var body: some View {
        let colour = settings.appearance.color
        Button {
            settings.colourPicker.open()
        } label: {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(.sRGB, red: colour.red, green: colour.green, blue: colour.blue))
                .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(.primary.opacity(0.45)) }
                .frame(width: 29, height: 13)
        }
        .help("Choose a custom colour")
        .accessibilityLabel("Custom laser colour")
    }
}
