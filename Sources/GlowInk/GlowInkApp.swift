import AppKit
import SwiftUI

@main
struct GlowInkApp {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let settings: PenSettings
    private let drawing: DrawingSettings
    private let toolbar: FloatingToolbar
    private let overlay: OverlayController
    let shortcuts: GlobalShortcuts
    private let defaults: UserDefaults
    private let welcomeKey = "welcomeGuide.v1.completed"
    private var welcomeWindow: NSWindow?
    private var aboutWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?

    private let drawItem = NSMenuItem()
    private let clearItem = NSMenuItem()
    private let undoItem = NSMenuItem()
    private let redoItem = NSMenuItem()
    private let toolbarItem = NSMenuItem()
    private let shortcutNotice = NSMenuItem()

    var statusMenu: NSMenu? { statusItem?.menu }

    override convenience init() { self.init(defaults: .standard) }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        shortcuts = GlobalShortcuts(defaults: defaults)
        let settings = PenSettings(preferences: AppearancePreferences(defaults: defaults))
        self.settings = settings
        let drawing = DrawingSettings(defaults: defaults)
        self.drawing = drawing
        toolbar = FloatingToolbar(drawing: drawing)
        overlay = OverlayController(settings: settings, drawingSettings: drawing)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        overlay.synchronizeDisplays()
        installMenuBarItem()
        shortcuts.onCommand = { [weak self] command in self?.perform(command) }
        shortcuts.start()
        shortcuts.onChange = { [weak self] in self?.updateMenu() }
        toolbar.install(pen: settings, shortcuts: shortcuts) { [weak self] action in self?.perform(action) }
        NSColorPanel.shared.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 1)
        overlay.onStateChange = { [weak self] in
            guard let self else { return }
            if !overlay.isDrawingMode { shortcuts.captureEscape(false) }
            updateMenu()
        }
        updateMenu()
        if Bundle.main.bundleIdentifier == "com.glowink.GlowInk" { showWelcomeIfNeeded() }
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        overlay.synchronizeDisplays()
        shortcuts.captureEscape(overlay.isDrawingMode)
        toolbar.reposition()
        updateMenu()
    }

    func applicationWillTerminate(_ notification: Notification) {
        overlay.setDrawingMode(false)
        overlay.clear()
        toolbar.close()
        shortcuts.stop()
        welcomeWindow?.orderOut(nil)
        aboutWindow?.orderOut(nil)
        settingsWindow?.orderOut(nil)
        if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    func menuWillOpen(_ menu: NSMenu) { updateMenu() }

    private func installMenuBarItem() {
        let menu = NSMenu(title: "GlowInk")
        menu.delegate = self
        menu.autoenablesItems = false
        configure(drawItem, title: "Enable Drawing Mode", action: #selector(toggleDrawing))
        configure(undoItem, title: "Undo Last Stroke", action: #selector(undo))
        configure(clearItem, title: "Clear All Drawings", action: #selector(clear))
        configure(redoItem, title: "Redo Last Stroke", action: #selector(redo))
        configure(toolbarItem, title: "Hide Floating Toolbar", action: #selector(toggleToolbar))
        menu.addItem(drawItem)
        menu.addItem(undoItem)
        menu.addItem(redoItem)
        menu.addItem(clearItem)
        shortcutNotice.isEnabled = false
        menu.addItem(shortcutNotice)
        menu.addItem(toolbarItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: "").target = self
        let help = NSMenu(title: "Help")
        help.addItem(withTitle: "Quick Start Guide", action: #selector(showWelcome), keyEquivalent: "").target = self
        help.addItem(withTitle: "Keyboard Shortcuts…", action: #selector(showShortcuts), keyEquivalent: "").target = self
        help.addItem(withTitle: "About GlowInk", action: #selector(showAbout), keyEquivalent: "").target = self
        let helpItem = NSMenuItem(title: "Help", action: nil, keyEquivalent: "")
        helpItem.submenu = help
        menu.addItem(helpItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit GlowInk", action: #selector(NSApplication.terminate(_:)),
                     keyEquivalent: "q").target = NSApp

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.menu = menu
        item.button?.setAccessibilityLabel("GlowInk")
        statusItem = item
    }

    private func configure(_ item: NSMenuItem, title: String, action: Selector) {
        item.title = title
        item.action = action
        item.target = self
    }

    private func updateMenu() {
        let drawing = overlay.isDrawingMode
        drawItem.title = drawing ? "Disable Drawing Mode" : "Enable Drawing Mode"
        drawItem.isEnabled = overlay.hasDisplays
        drawItem.state = drawing ? .on : .off
        undoItem.isEnabled = overlay.canUndo
        clearItem.isEnabled = overlay.hasInk || drawing
        redoItem.isEnabled = overlay.canRedo
        toolbarItem.title = self.drawing.toolbarVisible ? "Hide Floating Toolbar" : "Show Floating Toolbar"
        let state = FloatingToolbar.State(drawing: drawing, undo: overlay.canUndo, redo: overlay.canRedo,
                                          ink: overlay.hasInk || drawing)
        if toolbar.state != state { toolbar.state = state }
        for (command, item) in [(GlobalShortcuts.Command.draw, drawItem), (.undo, undoItem), (.clear, clearItem),
                                (.redo, redoItem), (.toolbar, toolbarItem)] {
            let binding = shortcuts.binding(for: command)
            item.keyEquivalent = shortcuts.isRegistered(command) ? binding.key : ""
            item.keyEquivalentModifierMask = binding.menuModifiers
        }
        let failures = shortcuts.failedCommands.map { shortcuts.label(for: $0) }
        shortcutNotice.isHidden = failures.isEmpty
        shortcutNotice.title = "Unavailable shortcuts: " + failures.joined(separator: ", ")

        let symbol = drawing ? "pencil.tip.crop.circle.fill" : "pencil.tip"
        let button = statusItem?.button
        button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button?.toolTip = drawing ? "GlowInk, Drawing Mode" : "GlowInk, Normal Mode"
        button?.setAccessibilityValue(drawing ? "Drawing Mode" : "Normal Mode")
    }

    private func setDrawingMode(_ enabled: Bool) {
        // Register Escape before the overlay can intercept a pointer.
        if enabled, overlay.hasDisplays { shortcuts.captureEscape(true) }
        overlay.setDrawingMode(enabled)
        if !overlay.isDrawingMode { shortcuts.captureEscape(false) }
        updateMenu()
    }

    private func perform(_ command: GlobalShortcuts.Command) {
        switch command {
        case .draw: toggleDrawing()
        case .clear: clear()
        case .undo: undo()
        case .redo: redo()
        case .toolbar: toggleToolbar()
        case .exit: setDrawingMode(false)
        }
    }

    private func perform(_ action: ToolbarAction) {
        switch action {
        case .toggleDrawing: toggleDrawing()
        case .undo: undo()
        case .redo: redo()
        case .clear: clear()
        case .settings: showSettings()
        case .timeout:
            drawing.settingsTab = 1
            openSettings()
        case .hide: toggleToolbar()
        }
    }

    @objc private func redo() { overlay.redo() }

    @objc private func toggleToolbar() {
        toolbar.show(!drawing.toolbarVisible)
        overlay.refreshCursorAfterWindowChange()
        updateMenu()
    }

    @objc private func toggleDrawing() { setDrawingMode(!overlay.isDrawingMode) }

    @objc private func undo() {
        overlay.undo()
        updateMenu()
    }

    @objc private func clear() {
        overlay.clear()
        updateMenu()
    }

    @objc private func showSettings() {
        drawing.settingsTab = 3
        openSettings()
    }

    private func openSettings() {
        let window = settingsWindow ?? makeSettingsWindow()
        settingsWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        overlay.refreshCursorAfterWindowChange()
    }

    func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === welcomeWindow { completeWelcome() }
        DispatchQueue.main.async { [weak self] in self?.overlay.refreshCursorAfterWindowChange() }
    }

    func showWelcomeIfNeeded() {
        if !defaults.bool(forKey: welcomeKey) { showWelcome() }
    }

    func completeWelcome() {
        defaults.set(true, forKey: welcomeKey)
        welcomeWindow?.orderOut(nil)
    }

    @objc func showWelcome() {
        if welcomeWindow == nil {
            welcomeWindow = auxiliaryWindow(title: "Welcome to GlowInk", content: WelcomeView(
                shortcuts: shortcuts, complete: { [weak self] in self?.completeWelcome() },
                showShortcuts: { [weak self] in self?.completeWelcome(); self?.showShortcuts() },
                showSettings: { [weak self] in self?.completeWelcome(); self?.showSettings() }))
        }
        present(welcomeWindow)
    }

    @objc func showAbout() {
        if aboutWindow == nil { aboutWindow = auxiliaryWindow(title: "About GlowInk", content: AboutGlowInkView()) }
        present(aboutWindow)
    }

    @objc private func showShortcuts() {
        drawing.settingsTab = 2
        openSettings()
    }

    private func auxiliaryWindow<Content: View>(title: String, content: Content) -> NSWindow {
        let host = NSHostingView(rootView: content)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = title
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)))
        window.collectionBehavior = [.canJoinAllApplications, .fullScreenAuxiliary]
        window.center()
        return window
    }

    private func present(_ window: NSWindow?) {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        overlay.refreshCursorAfterWindowChange()
    }

    private func resetSettings() {
        settings.reset()
        drawing.preferences = DrawingPreferences()
        drawing.toolbarPosition = nil
        toolbar.show(true)
        shortcuts.restoreAll()
        if shortcuts.message != nil { drawing.settingsTab = 2 }
    }

    private func makeSettingsWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1060, height: 680),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "GlowInk Pen Settings"
        window.delegate = self
        window.contentMinSize = NSSize(width: 780, height: 620)
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)))
        window.collectionBehavior = [.canJoinAllApplications, .fullScreenAuxiliary]
        window.contentView = NSHostingView(rootView: SettingsTabs(pen: settings, drawing: drawing, shortcuts: shortcuts,
            welcome: { [weak self] in self?.showWelcome() }, about: { [weak self] in self?.showAbout() },
            reset: { [weak self] in self?.resetSettings() }))
        window.center()
        return window
    }
}

private struct SettingsTabs: View {
    @StateObject private var canvas = InkSession()
    @ObservedObject var pen: PenSettings
    @ObservedObject var drawing: DrawingSettings
    @ObservedObject var shortcuts: GlobalShortcuts
    let welcome: () -> Void
    let about: () -> Void
    let reset: () -> Void

    var body: some View {
        TabView(selection: $drawing.settingsTab) {
            GeneralSettingsView(showWelcome: welcome, showAbout: about, reset: reset)
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(3)
            PrototypeView(session: canvas, settings: pen)
                .tabItem { Label("Pen & Test Canvas", systemImage: "pencil.tip") }
                .tag(0)
            TimeoutSettingsView(drawing: drawing)
                .tabItem { Label("Ink Timeout", systemImage: "timer") }
                .tag(1)
            ShortcutSettingsView(shortcuts: shortcuts)
                .tabItem { Label("Keyboard Shortcuts", systemImage: "keyboard") }
                .tag(2)
        }
        .padding(8)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
