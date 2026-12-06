import AppKit
import SwiftUI

struct ShortcutSettingsView: View {
    @ObservedObject var shortcuts: GlobalShortcuts

    var body: some View {
        Form {
            Section("Global Shortcuts") {
                ForEach(GlobalShortcuts.Command.configurable, id: \.self) { command in
                    LabeledContent(command.title) {
                        if shortcuts.failedCommands.contains(command) {
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                                .help("This shortcut could not be registered. Try a different combination.")
                                .accessibilityLabel("Shortcut unavailable")
                        }
                        ShortcutRecorder(shortcuts: shortcuts, command: command)
                            .frame(width: 142, height: 24)
                        Button("Restore Default", systemImage: "arrow.counterclockwise") {
                            shortcuts.restore(command)
                        }
                        .labelStyle(.iconOnly)
                        .help("Restore \(command.title) to \(command.defaultBinding.label)")
                    }
                }
                LabeledContent("Exit Drawing Mode", value: shortcuts.label(for: .exit))
                Text("Esc is reserved while Drawing Mode is active. Use two or more modifiers, including Control or Command, with a letter, number or symbol.")
                    .foregroundStyle(.secondary)
                if !shortcuts.failedCommands.isEmpty {
                    Text("Unavailable: " + shortcuts.failedCommands.map { shortcuts.label(for: $0) }.joined(separator: ", "))
                        .foregroundStyle(.orange)
                }
                if let message = shortcuts.message {
                    Text(message).foregroundStyle(.orange)
                }
                if shortcuts.recording != nil { Button("Cancel Recording") { shortcuts.cancelRecording() } }
                Button("Restore Default Shortcuts") { shortcuts.restoreAll() }
            }
            Section("GlowInk Menu") {
                LabeledContent("Quit GlowInk", value: "⌘Q")
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: 660)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onDisappear { shortcuts.cancelRecording() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { note in
            if (note.object as? NSWindow)?.title == "GlowInk Pen Settings" { shortcuts.cancelRecording() }
        }
    }
}

private struct ShortcutRecorder: NSViewRepresentable {
    @ObservedObject var shortcuts: GlobalShortcuts
    let command: GlobalShortcuts.Command

    func makeNSView(context: Context) -> RecorderButton {
        let button = RecorderButton()
        button.bezelStyle = .rounded
        button.shortcuts = shortcuts
        button.command = command
        button.target = button
        button.action = #selector(RecorderButton.toggleRecording)
        button.setAccessibilityLabel("Record shortcut for \(command.title)")
        return button
    }

    func updateNSView(_ button: RecorderButton, context: Context) {
        button.title = shortcuts.recording == command ? "Press shortcut…" : shortcuts.label(for: command)
        button.setAccessibilityValue(button.title)
    }

    final class RecorderButton: NSButton {
        weak var shortcuts: GlobalShortcuts?
        var command: GlobalShortcuts.Command = .draw

        override var acceptsFirstResponder: Bool { true }

        @objc func toggleRecording() {
            if shortcuts?.recording == command { shortcuts?.cancelRecording() }
            else if window?.makeFirstResponder(self) == true { shortcuts?.beginRecording(command) }
        }

        override func keyDown(with event: NSEvent) {
            if shortcuts?.recording == command { shortcuts?.record(event) }
            else { super.keyDown(with: event) }
        }

        override func resignFirstResponder() -> Bool {
            if shortcuts?.recording == command { shortcuts?.cancelRecording() }
            return super.resignFirstResponder()
        }
    }
}
