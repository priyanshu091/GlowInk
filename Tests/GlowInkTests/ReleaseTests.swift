import AppKit
import Carbon
import Testing
@testable import GlowInk

@MainActor
extension OverlayTests {
    @Test
    func recordsShortcutsRejectsConflictsAndRestoresDefaults() throws {
        _ = NSApplication.shared
        let name = "GlowInk.Shortcuts.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let blocked = GlobalShortcuts.Binding(keyCode: UInt32(kVK_ANSI_P), modifiers: UInt32(controlKey), key: "p")
        let shortcuts = GlobalShortcuts(defaults: defaults) { binding, id, reference in
            if binding.matches(blocked) { return OSStatus(eventHotKeyExistsErr) }
            return GlobalShortcuts.registerWithSystem(binding, id: id, reference: &reference)
        }
        shortcuts.start()
        defer { shortcuts.stop() }
        #expect(shortcuts.failedCommands.isEmpty)
        #expect(GlobalShortcuts.Command.configurable.map { shortcuts.label(for: $0) } ==
                ["⌃⌥D", "⌃⌥C", "⌃⌥Z", "⌃⌥⇧Z", "⌃⌥T"])
        #expect(shortcuts.label(for: .exit) == "Esc")

        shortcuts.assign(shortcuts.binding(for: .clear), to: .draw)
        #expect(shortcuts.message?.contains("already assigned") == true)
        #expect(shortcuts.isRegistered(.draw))

        shortcuts.beginRecording(.draw)
        #expect(!shortcuts.isRegistered(.draw))
        let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.control, .command],
                                                 timestamp: 0, windowNumber: 0, context: nil, characters: "l",
                                                 charactersIgnoringModifiers: "l", isARepeat: false,
                                                 keyCode: UInt16(kVK_ANSI_L)))
        shortcuts.record(event)
        #expect(shortcuts.label(for: .draw) == "⌃⌘L")
        #expect(shortcuts.tooltip(for: .draw).contains("⌃⌘L"))
        #expect(shortcuts.isRegistered(.draw))
        let reopened = GlobalShortcuts(defaults: try #require(UserDefaults(suiteName: name)))
        #expect(reopened.label(for: .draw) == "⌃⌘L")

        shortcuts.assign(blocked, to: .draw)
        #expect(shortcuts.message?.contains("unavailable") == true)
        #expect(shortcuts.label(for: .draw) == "⌃⌘L" && shortcuts.isRegistered(.draw))
        shortcuts.restore(.draw)
        #expect(shortcuts.label(for: .draw) == "⌃⌥D")
        shortcuts.assign(.init(keyCode: UInt32(kVK_ANSI_L), modifiers: UInt32(controlKey | cmdKey), key: "l"), to: .toolbar)
        shortcuts.restoreAll()
        #expect(shortcuts.label(for: .toolbar) == "⌃⌥T")
    }

    @Test
    func welcomeCompletionHelpAndAboutWorkInAppWindows() throws {
        _ = NSApplication.shared
        let name = "GlowInk.Onboarding.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let delegate = AppDelegate(defaults: defaults)
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let menu = try #require(delegate.statusMenu)
        let drawing = try #require(menu.item(at: 0))
        #expect(drawing.keyEquivalent == "d" && drawing.keyEquivalentModifierMask == [.control, .option])
        delegate.shortcuts.assign(.init(keyCode: UInt32(kVK_ANSI_L), modifiers: UInt32(controlKey | cmdKey), key: "l"),
                                  to: .draw)
        #expect(drawing.keyEquivalent == "l" && drawing.keyEquivalentModifierMask == [.control, .command])

        delegate.showWelcomeIfNeeded()
        let welcome = try #require(NSApp.windows.first { $0.title == "Welcome to GlowInk" && $0.isVisible })
        #expect(welcome.contentView?.bounds.width == 484)
        delegate.completeWelcome()
        delegate.showWelcomeIfNeeded()
        #expect(!welcome.isVisible)
        let help = try #require(menu.item(withTitle: "Help")?.submenu)
        help.performActionForItem(at: 0)
        #expect(welcome.isVisible)
        delegate.completeWelcome()
        help.performActionForItem(at: 1)
        let settings = try #require(NSApp.windows.first { $0.title == "GlowInk Pen Settings" && $0.isVisible })
        let content = try #require(settings.contentView)
        settings.displayIfNeeded()
        content.layoutSubtreeIfNeeded()
        let button = try #require(recorder(in: content, title: "Record shortcut for Toggle Drawing Mode"))
        #expect(button.title == "⌃⌘L")
        button.performClick(nil)
        #expect(delegate.shortcuts.recording == .draw)
        let custom = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.control, .option],
                                                  timestamp: 0, windowNumber: settings.windowNumber, context: nil,
                                                  characters: "b", charactersIgnoringModifiers: "b", isARepeat: false,
                                                  keyCode: UInt16(kVK_ANSI_B)))
        button.keyDown(with: custom)
        #expect(delegate.shortcuts.label(for: .draw) == "⌃⌥B")
        #expect(drawing.keyEquivalent == "b")
        delegate.shortcuts.restore(.draw)
        if let output = ProcessInfo.processInfo.environment["GLOWINK_SHORTCUTS_PROOF"],
           let image = content.bitmapImageRepForCachingDisplay(in: content.bounds) {
            settings.displayIfNeeded()
            content.cacheDisplay(in: content.bounds, to: image)
            try image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: output))
        }
        help.performActionForItem(at: 2)
        #expect(NSApp.windows.contains { $0.title == "About GlowInk" && $0.isVisible })
    }

    private func recorder(in view: NSView, title: String) -> NSButton? {
        if let button = view as? NSButton, button.accessibilityLabel() == title { return button }
        return view.subviews.lazy.compactMap { recorder(in: $0, title: title) }.first
    }

    @Test
    func aboutOnlyAcceptsConfiguredGitHubRepositories() {
        #expect(ReleaseInfo.repository(from: nil) == nil)
        #expect(ReleaseInfo.repository(from: "http://github.com/example/project") == nil)
        #expect(ReleaseInfo.repository(from: "https://github.com.evil.invalid/example/project") == nil)
        #expect(ReleaseInfo.repository(from: "https://github.com/example/project/issues") == nil)
        #expect(ReleaseInfo.repository(from: "https://github.com/example/project") != nil)
    }
}
