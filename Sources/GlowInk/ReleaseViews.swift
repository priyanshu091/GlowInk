import AppKit
import ServiceManagement
import SwiftUI

enum ReleaseInfo {
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "" }

    static var repository: URL? {
        repository(from: Bundle.main.object(forInfoDictionaryKey: "GlowInkRepositoryURL") as? String)
    }

    static func repository(from value: String?) -> URL? {
        guard let value, let parts = URLComponents(string: value), parts.scheme == "https",
              parts.host?.lowercased() == "github.com", parts.user == nil,
              parts.password == nil, parts.port == nil, parts.query == nil, parts.fragment == nil,
              parts.path.split(separator: "/").count == 2,
              parts.path.split(separator: "/").allSatisfy({ component in
                  component != "." && component != ".." && !component.contains(where: { $0.isWhitespace })
              }) else { return nil }
        return parts.url
    }
}

struct WelcomeView: View {
    @ObservedObject var shortcuts: GlobalShortcuts
    let complete: () -> Void
    let showShortcuts: () -> Void
    let showSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text("GlowInk").font(.title.bold())
                    Text("Draw anywhere. Leave no trace.").foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                step("pencil.tip", "Draw on your screen",
                     "Turn on Drawing Mode in the floating toolbar or press \(shortcuts.label(for: .draw)).")
                step("timer", "Pause to let ink disappear",
                     "Each finished stroke starts a fresh countdown. Press down during the fade to bring the ink back.")
                step("slider.horizontal.3", "Make it your own",
                     "Adjust colour, thickness and timeout in the toolbar. Find glow and fade controls in Settings.")
                step("cursorarrow", "Return to your apps",
                     "Press \(shortcuts.label(for: .exit)) or turn off Drawing Mode in the toolbar.")
            }
            Divider()
            HStack {
                Button("Keyboard Shortcuts", action: showShortcuts)
                Button("Settings", action: showSettings)
                Spacer()
                Button("Get Started", action: complete).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 484)
    }

    private func step(_ icon: String, _ title: String, _ description: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: icon).foregroundStyle(.tint).frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold)
                Text(description).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct AboutGlowInkView: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 84, height: 84)
            Text("GlowInk").font(.title.bold())
            if !ReleaseInfo.version.isEmpty {
                Text("Version \(ReleaseInfo.version) (\(ReleaseInfo.build))").foregroundStyle(.secondary)
            }
            Text("A native macOS laser pen for temporary screen annotations.")
                .multilineTextAlignment(.center)
            Text("Free and open source under the MIT licence.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center)
            Text("© 2026 Priyanshu Vishwakarma").foregroundStyle(.secondary)
            if let repo = ReleaseInfo.repository {
                HStack {
                    Link("GitHub", destination: repo)
                    Link("View Source Code", destination: repo)
                    Link("Report a Bug", destination: repo.appendingPathComponent("issues/new"))
                }
            }
        }
        .padding(24)
        .frame(width: 380)
    }
}

struct GeneralSettingsView: View {
    let showWelcome: () -> Void
    let showAbout: () -> Void
    let reset: () -> Void
    @State private var confirmReset = false
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Launch at login", isOn: Binding(
                    get: { loginStatus == .enabled || loginStatus == .requiresApproval },
                    set: { enabled in setLogin(enabled) }))
                if loginStatus == .requiresApproval {
                    Button("Open Login Items Settings") { SMAppService.openSystemSettingsLoginItems() }
                }
                if let loginError { Text(loginError).foregroundStyle(.secondary) }
            }
            Section("Help and About") {
                Button("Quick Start Guide", action: showWelcome)
                Button("About GlowInk", action: showAbout)
            }
            Section {
                Button("Restore Default Settings…", role: .destructive) { confirmReset = true }
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginStatus = SMAppService.mainApp.status
        }
        .confirmationDialog("Restore default settings?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Restore Defaults", role: .destructive) {
                reset()
                if loginStatus == .enabled || loginStatus == .requiresApproval { setLogin(false) }
            }
        } message: {
            Text("This restores pen, timeout, toolbar and shortcut preferences. Shortcut conflicts are reported in Keyboard Shortcuts.")
        }
    }

    private func setLogin(_ enabled: Bool) {
        loginError = nil
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            loginError = "macOS could not update the login item. Install GlowInk in Applications and check Login Items in System Settings."
        }
        loginStatus = SMAppService.mainApp.status
    }
}
