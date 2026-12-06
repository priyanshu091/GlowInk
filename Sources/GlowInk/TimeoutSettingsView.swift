import SwiftUI

struct TimeoutSettingsView: View {
    @ObservedObject var drawing: DrawingSettings
    @State private var exact = ""

    var body: some View {
        Form {
            Section("Inactivity timeout") {
                Toggle("Unlimited ∞", isOn: $drawing.preferences.unlimited)
                HStack {
                    Slider(value: Binding(
                        get: { Double(drawing.preferences.seconds) },
                        set: { drawing.selectTimeout(Int($0)) }
                    ), in: 1...60, step: 1) { Text("Seconds") }
                    TextField("Seconds", text: $exact)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 46)
                        .onSubmit(commitExact)
                        .onChange(of: exact) { _, value in
                            if let seconds = Int(value), (1...60).contains(seconds),
                               seconds != drawing.preferences.seconds {
                                drawing.selectTimeout(seconds)
                            }
                        }
                    Text("sec").foregroundStyle(.secondary)
                }
                .disabled(drawing.preferences.unlimited)
                HStack {
                    ForEach([3, 5, 10, 15, 30, 60], id: \.self) { seconds in
                        Button("\(seconds)s") { drawing.selectTimeout(seconds) }
                    }
                }
            }
            Section("Disappearance") {
                Toggle("Animate disappearance", isOn: $drawing.preferences.animate)
                LabeledContent("Fade duration") {
                    Slider(value: $drawing.preferences.fadeDuration, in: DrawingPreferences.fadeRange, step: 0.05) {
                        Text("Fade duration")
                    }
                    .labelsHidden()
                    .frame(width: 150)
                    Text(drawing.preferences.fadeDuration.formatted(.number.precision(.fractionLength(2))) + " s")
                        .monospacedDigit()
                }
                .disabled(!drawing.preferences.animate)
                Toggle("Clear drawings when exiting drawing mode", isOn: $drawing.preferences.clearOnExit)
                Toggle("Automatically exit drawing mode after timeout", isOn: $drawing.preferences.exitAfterTimeout)
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { exact = String(drawing.preferences.seconds) }
        .onChange(of: drawing.preferences.seconds) { _, seconds in exact = String(seconds) }
    }

    private func commitExact() {
        if let seconds = Int(exact) { drawing.selectTimeout(seconds) }
        exact = String(drawing.preferences.seconds)
    }
}
