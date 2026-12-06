import AppKit
import SwiftUI

enum CanvasBackground: String, CaseIterable {
    case white = "White"
    case dark = "Dark"
    case document = "Document"

    var color: Color {
        switch self {
        case .white: .white
        case .dark: Color(red: 0.055, green: 0.065, blue: 0.085)
        case .document: Color(red: 0.86, green: 0.88, blue: 0.91)
        }
    }
}

@MainActor
final class PenSettings: ObservableObject {
    @Published var appearance: LaserAppearance {
        didSet {
            guard appearance != oldValue else { return }
            preferences.save(appearance)
            if appearance.color != oldValue.color { activeColourPicker?.synchronizeIfVisible(appearance.color) }
        }
    }

    private let preferences: AppearancePreferences
    private var activeColourPicker: PenColourPicker?
    var onColourSelection: (() -> Void)?
    var onColourPanelWindowChange: (() -> Void)?

    var colourPicker: PenColourPicker {
        if let activeColourPicker { return activeColourPicker }
        let picker = PenColourPicker(settings: self)
        activeColourPicker = picker
        return picker
    }

    init(preferences: AppearancePreferences = AppearancePreferences()) {
        self.preferences = preferences
        appearance = preferences.load()
    }

    func reset() { appearance = .standard }

    func selectColour(_ colour: LaserColor) {
        let colour = colour.normalized
        if appearance.color != colour { appearance.color = colour }
        onColourSelection?()
    }
}

struct PrototypeView: View {
    @ObservedObject var session: InkSession
    @ObservedObject var settings: PenSettings
    @State private var background: CanvasBackground = .white

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack {
                    Text("Canvas")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Picker("Canvas background", selection: $background) {
                        ForEach(CanvasBackground.allCases, id: \.self) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 268)
                }
                .padding(.horizontal, 18)
                .frame(height: 48)
                .background(.bar)

                Divider()
                ZStack {
                    background.color
                    if background == .document {
                        SampleDocumentView()
                            .allowsHitTesting(false)
                    }
                    InkCanvas(session: session, appearance: settings.appearance)
                        .accessibilityLabel("Laser drawing canvas")
                }
                .clipped()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()
            settingsPanel
                .frame(width: 270)
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(minWidth: 780, minHeight: 620)
    }

    private var settingsPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    Text("Laser pen")
                        .font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)

                    PenPreview(appearance: settings.appearance)
                        .frame(height: 62)
                        .background(background == .dark ? background.color : .white)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .overlay {
                            RoundedRectangle(cornerRadius: 9)
                                .strokeBorder(.quaternary, lineWidth: 1)
                        }
                        .accessibilityLabel("Live pen appearance preview")

                    colorControls
                    Divider()
                    appearanceSliders
                }
                .padding(17)
            }

            Divider()
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Button(action: session.undo) {
                        Label("Undo", systemImage: "arrow.uturn.backward")
                            .frame(maxWidth: .infinity)
                    }
                    .keyboardShortcut("z", modifiers: .command)
                    .help("Undo the last stroke")
                    .disabled(!session.canUndo)

                    Button(action: session.clear) {
                        Label("Clear", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .help("Clear the canvas")
                    .disabled(!session.canUndo)
                }
                Button("Reset to Defaults", action: settings.reset)
                    .buttonStyle(.link)
            }
            .controlSize(.regular)
            .padding(17)
        }
    }

    private var colorControls: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Laser colour")
                .font(.subheadline.weight(.semibold))
            HStack(spacing: 5) {
                ForEach(ColorPreset.allCases, id: \.self) { preset in
                    Button {
                        settings.selectColour(preset.color)
                    } label: {
                        Circle()
                            .fill(preset.color.swiftUIColor)
                            .frame(width: 17, height: 17)
                            .overlay { Circle().strokeBorder(.black.opacity(0.22), lineWidth: 1) }
                            .frame(width: 24, height: 26)
                            .background {
                                if settings.appearance.color == preset.color {
                                    Circle().strokeBorder(.primary.opacity(0.65), lineWidth: 1.5)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(preset.rawValue)
                    .accessibilityAddTraits(settings.appearance.color == preset.color ? .isSelected : [])
                    .help(preset.rawValue)
                }
                Spacer(minLength: 0)
                CustomPenColourButton(settings: settings)
            }
        }
    }

    private var appearanceSliders: some View {
        let coreLimit = settings.appearance.maximumCoreThickness
        let core = Binding(
            get: { settings.appearance.effectiveCoreThickness },
            set: { settings.appearance.coreThickness = $0 }
        )
        return VStack(spacing: 8) {
            slider("Pen thickness", $settings.appearance.thickness, in: 1...15, unit: .points)
            slider("Glow intensity", $settings.appearance.glowIntensity, in: 0...1, unit: .percent)
            slider("Glow radius", $settings.appearance.glowRadius, in: 0...20, unit: .points)
            slider("Inner-core thickness", core, in: 0...coreLimit, unit: .points)
            slider("Inner-core brightness", $settings.appearance.coreBrightness, in: 0...1, unit: .percent)
            slider("Pen opacity", $settings.appearance.opacity, in: 0...1, unit: .percent)
        }
    }

    private enum SliderUnit {
        case points
        case percent

        func label(_ value: Double) -> String {
            switch self {
            case .points: value.formatted(.number.precision(.fractionLength(0...1))) + " pt"
            case .percent: value.formatted(.percent.precision(.fractionLength(0)))
            }
        }
    }

    private func slider(_ title: String, _ value: Binding<Double>, in range: ClosedRange<Double>,
                        unit: SliderUnit) -> some View {
        VStack(spacing: 1) {
            HStack {
                Text(title)
                Spacer()
                Text(unit.label(value.wrappedValue))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .font(.subheadline)
            Slider(value: value, in: range) { Text(title) }
                .labelsHidden()
                .controlSize(.small)
                .accessibilityValue(unit.label(value.wrappedValue))
        }
    }

    private enum ColorPreset: String, CaseIterable {
        case red = "Red", green = "Green", blue = "Blue", yellow = "Yellow",
             purple = "Purple", white = "White"

        var color: LaserColor {
            switch self {
            case .red: .laserRed
            case .green: LaserColor(0x18DB65)
            case .blue: LaserColor(0x2A87FF)
            case .yellow: LaserColor(0xFFD324)
            case .purple: LaserColor(0xAC55FF)
            case .white: .white
            }
        }
    }
}

private extension LaserColor {
    var swiftUIColor: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: 1) }
}
