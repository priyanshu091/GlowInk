import Carbon
import AppKit
import Combine

@MainActor
final class GlobalShortcuts: ObservableObject {
    struct Binding: Codable, Equatable {
        let keyCode: UInt32
        let modifiers: UInt32
        let key: String

        var menuModifiers: NSEvent.ModifierFlags {
            var result: NSEvent.ModifierFlags = []
            if modifiers & UInt32(controlKey) != 0 { result.insert(.control) }
            if modifiers & UInt32(optionKey) != 0 { result.insert(.option) }
            if modifiers & UInt32(shiftKey) != 0 { result.insert(.shift) }
            if modifiers & UInt32(cmdKey) != 0 { result.insert(.command) }
            return result
        }

        var label: String {
            let flags = menuModifiers
            return (flags.contains(.control) ? "⌃" : "") + (flags.contains(.option) ? "⌥" : "")
                + (flags.contains(.shift) ? "⇧" : "") + (flags.contains(.command) ? "⌘" : "")
                + key.uppercased()
        }

        func matches(_ other: Self) -> Bool {
            (keyCode == other.keyCode || key == other.key) && modifiers == other.modifiers
        }

        static func recorded(from event: NSEvent) -> Self? {
            let flags = event.modifierFlags
            guard flags.contains(.command) || flags.contains(.control),
                  let key = event.charactersIgnoringModifiers?.lowercased(), key.count == 1,
                  key.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) ||
                                                  CharacterSet.punctuationCharacters.contains($0) ||
                                                  CharacterSet.symbols.contains($0) }),
                  event.keyCode != kVK_Escape else { return nil }
            var modifiers: UInt32 = 0
            for (flag, mask) in [(NSEvent.ModifierFlags.command, cmdKey), (.control, controlKey),
                                 (.option, optionKey), (.shift, shiftKey)] where flags.contains(flag) {
                modifiers |= UInt32(mask)
            }
            guard modifiers.nonzeroBitCount >= 2 else { return nil }
            return Self(keyCode: UInt32(event.keyCode), modifiers: modifiers, key: key)
        }
    }

    enum Command: UInt32, CaseIterable, Codable {
        case draw = 1, clear, undo, exit, redo, toolbar

        var keyCode: UInt32 {
            switch self {
            case .draw: UInt32(kVK_ANSI_D)
            case .clear: UInt32(kVK_ANSI_C)
            case .undo, .redo: UInt32(kVK_ANSI_Z)
            case .toolbar: UInt32(kVK_ANSI_T)
            case .exit: UInt32(kVK_Escape)
            }
        }

        var modifiers: UInt32 {
            switch self {
            case .exit: 0
            case .redo: UInt32(controlKey | optionKey | shiftKey)
            default: UInt32(controlKey | optionKey)
            }
        }

        static let configurable: [Self] = [.draw, .clear, .undo, .redo, .toolbar]

        var title: String {
            switch self {
            case .draw: "Toggle Drawing Mode"
            case .clear: "Clear All Drawings"
            case .undo: "Undo Last Stroke"
            case .redo: "Redo Last Stroke"
            case .toolbar: "Show or Hide Toolbar"
            case .exit: "Exit Drawing Mode"
            }
        }

        var defaultBinding: Binding {
            let key: String
            switch self {
            case .draw: key = "d"
            case .clear: key = "c"
            case .undo, .redo: key = "z"
            case .toolbar: key = "t"
            case .exit: key = "Esc"
            }
            return Binding(keyCode: keyCode, modifiers: modifiers, key: key)
        }
    }

    typealias Registrar = (Binding, EventHotKeyID, inout EventHotKeyRef?) -> OSStatus

    private let defaults: UserDefaults
    private let registrar: Registrar
    private let preferencesKey = "globalShortcuts.v1"
    @Published private(set) var assignments: [Command: Binding]
    @Published private(set) var recording: Command?
    @Published private(set) var message: String?
    var onChange: (() -> Void)?

    init(defaults: UserDefaults = .standard, registrar: @escaping Registrar = GlobalShortcuts.registerWithSystem) {
        self.defaults = defaults
        self.registrar = registrar
        let stored = defaults.data(forKey: preferencesKey)
            .flatMap { try? PropertyListDecoder().decode([Command: Binding].self, from: $0) } ?? [:]
        assignments = Dictionary(uniqueKeysWithValues: Command.configurable.map { ($0, stored[$0] ?? $0.defaultBinding) })
        if duplicates(in: assignments) { assignments = Self.defaultAssignments }
    }

    private static var defaultAssignments: [Command: Binding] {
        Dictionary(uniqueKeysWithValues: Command.configurable.map { ($0, $0.defaultBinding) })
    }

    func binding(for command: Command) -> Binding { assignments[command] ?? command.defaultBinding }

    func label(for command: Command) -> String { command == .exit ? "Esc" : binding(for: command).label }

    func tooltip(for command: Command, title: String? = nil) -> String {
        let title = title ?? command.title
        if recording != nil { return title + " — Shortcuts paused while recording" }
        if failedCommands.contains(command) { return title + " — " + label(for: command) + " unavailable" }
        return title + " — " + label(for: command)
    }

    func beginRecording(_ command: Command) {
        guard command != .exit, recording != command else { return }
        cancelRecording()
        message = nil
        recording = command
        for action in Command.configurable { unregister(action) }
        onChange?()
    }

    func cancelRecording() {
        guard recording != nil else { return }
        recording = nil
        for command in Command.configurable { register(command) }
        onChange?()
    }

    func record(_ event: NSEvent) {
        guard let command = recording else { return }
        if event.keyCode == kVK_Escape {
            cancelRecording()
        } else if let replacement = Binding.recorded(from: event) {
            cancelRecording()
            assign(replacement, to: command)
        } else {
            message = "Use a letter, number, or symbol with two modifiers, including Control or Command."
        }
    }

    func assign(_ replacement: Binding, to command: Command) {
        guard command != .exit else { return }
        var proposed = assignments
        proposed[command] = replacement
        apply(proposed, retry: [command])
    }

    func restore(_ command: Command) { assign(command.defaultBinding, to: command) }

    func restoreAll() { apply(Self.defaultAssignments, retry: Set(Command.configurable)) }

    private func apply(_ proposed: [Command: Binding], retry: Set<Command>) {
        cancelRecording()
        message = nil
        guard !duplicates(in: proposed) else {
            message = "That shortcut is already assigned in GlowInk. Choose a different combination."
            return
        }
        let previous = assignments
        let changed = Command.configurable.filter { proposed[$0] != previous[$0] || (retry.contains($0) && !isRegistered($0)) }
        for command in changed { unregister(command) }
        for command in changed { register(command, using: proposed[command]) }
        if let conflict = changed.first(where: { !isRegistered($0) }) {
            for command in changed { unregister(command) }
            for command in changed { register(command) }
            message = "\(proposed[conflict]?.label ?? "") is unavailable. Check macOS and other apps for conflicts. Your assignments were kept."
        } else {
            assignments = proposed
            if let data = try? PropertyListEncoder().encode(proposed) { defaults.set(data, forKey: preferencesKey) }
        }
        onChange?()
    }

    private func duplicates(in values: [Command: Binding]) -> Bool {
        let combinations = Array(values.values)
        return combinations.enumerated().contains { index, binding in
            combinations.dropFirst(index + 1).contains { binding.matches($0) }
        }
    }

    static let signature: OSType = 0x476C6F77
    private var handler: EventHandlerRef?
    private var references: [Command: EventHotKeyRef] = [:]
    private var pressed: Set<Command> = []
    private var handlerStatus = OSStatus(eventNotHandledErr)
    @Published private var registrationFailures: [Command: OSStatus] = [:]

    var onCommand: ((Command) -> Void)?

    var failedCommands: [Command] {
        Command.allCases.filter { registrationFailures[$0] != nil }
    }

    func start() {
        guard handler == nil else { return }
        let types = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        ]
        handlerStatus = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            // The application Carbon event target runs on the main thread.
            return MainActor.assumeIsolated {
                let shortcuts = Unmanaged<GlobalShortcuts>.fromOpaque(context).takeUnretainedValue()
                return shortcuts.handle(event)
            }
        }, types.count, types, Unmanaged.passUnretained(self).toOpaque(), &handler)

        for command in Command.configurable { register(command) }
    }

    func captureEscape(_ capture: Bool) {
        if capture {
            register(.exit)
        } else {
            unregister(.exit)
        }
    }

    func isRegistered(_ command: Command) -> Bool { references[command] != nil }

    func stop() {
        for command in Command.allCases { unregister(command) }
        if let handler {
            RemoveEventHandler(handler)
            self.handler = nil
        }
        onCommand = nil
    }

    private func register(_ command: Command, using replacement: Binding? = nil) {
        guard references[command] == nil else { return }
        guard handler != nil else {
            registrationFailures[command] = handlerStatus
            return
        }
        var reference: EventHotKeyRef?
        let id = EventHotKeyID(signature: Self.signature, id: command.rawValue)
        let binding = replacement ?? binding(for: command)
        let status = registrar(binding, id, &reference)
        if status == noErr, let reference {
            references[command] = reference
            registrationFailures.removeValue(forKey: command)
        } else {
            registrationFailures[command] = status
            NSLog("GlowInk could not register %@ (OSStatus %d)", binding.label, status)
        }
    }

    static func registerWithSystem(_ binding: Binding, id: EventHotKeyID, reference: inout EventHotKeyRef?) -> OSStatus {
        RegisterEventHotKey(binding.keyCode, binding.modifiers, id, GetApplicationEventTarget(),
                            UInt32(kEventHotKeyExclusive), &reference)
    }

    private func unregister(_ command: Command) {
        if let reference = references.removeValue(forKey: command) { UnregisterEventHotKey(reference) }
        if registrationFailures[command] != nil { registrationFailures.removeValue(forKey: command) }
        pressed.remove(command)
    }

    private func handle(_ event: EventRef) -> OSStatus {
        var id = EventHotKeyID()
        let result = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                       nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
        guard result == noErr, id.signature == Self.signature, let command = Command(rawValue: id.id),
              isRegistered(command) else { return OSStatus(eventNotHandledErr) }
        if GetEventKind(event) == UInt32(kEventHotKeyReleased) {
            pressed.remove(command)
        } else if pressed.insert(command).inserted {
            onCommand?(command)
        }
        return noErr
    }
}
