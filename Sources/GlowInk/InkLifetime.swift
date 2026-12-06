import SwiftUI

struct DrawingPreferences: Codable, Equatable {
    var seconds = 5
    var unlimited = false
    var animate = true
    static let defaultFadeDuration = 1.5
    static let fadeRange = 0.1...5.0

    var fadeDuration = Self.defaultFadeDuration
    var clearOnExit = true
    var exitAfterTimeout = false
}

@MainActor
final class DrawingSettings: ObservableObject {
    private static let preferencesKey = "drawingPreferences.v2"
    private let defaults: UserDefaults
    var onChange: (() -> Void)?

    @Published var preferences: DrawingPreferences {
        didSet {
            if let data = try? PropertyListEncoder().encode(preferences) {
                defaults.set(data, forKey: Self.preferencesKey)
            }
            if oldValue != preferences { onChange?() }
        }
    }

    @Published var settingsTab = 0

    @Published var toolbarVisible: Bool {
        didSet { defaults.set(toolbarVisible, forKey: "toolbarVisible") }
    }

    var toolbarPosition: CGPoint? {
        get {
            guard let values = defaults.array(forKey: "toolbarPosition") as? [Double],
                  values.count == 2, values.allSatisfy(\.isFinite) else { return nil }
            return CGPoint(x: values[0], y: values[1])
        }
        set {
            if let newValue { defaults.set([newValue.x, newValue.y], forKey: "toolbarPosition") }
            else { defaults.removeObject(forKey: "toolbarPosition") }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let current = defaults.data(forKey: Self.preferencesKey)
        let legacy = defaults.data(forKey: "drawingPreferences.v1")
        var saved = (current ?? legacy)
            .flatMap { try? PropertyListDecoder().decode(DrawingPreferences.self, from: $0) }
            ?? DrawingPreferences()
        if current == nil, saved.fadeDuration == 0.35 {
            saved.fadeDuration = DrawingPreferences.defaultFadeDuration
        }
        saved.seconds = min(60, max(1, saved.seconds))
        let range = DrawingPreferences.fadeRange
        saved.fadeDuration = saved.fadeDuration.isFinite
            ? min(range.upperBound, max(range.lowerBound, saved.fadeDuration))
            : DrawingPreferences.defaultFadeDuration
        preferences = saved
        if current == nil, legacy != nil, let data = try? PropertyListEncoder().encode(saved) {
            defaults.set(data, forKey: Self.preferencesKey)
        }
        toolbarVisible = defaults.object(forKey: "toolbarVisible") as? Bool ?? true
    }

    func selectTimeout(_ seconds: Int?) {
        var value = preferences
        value.unlimited = seconds == nil
        if let seconds { value.seconds = min(60, max(1, seconds)) }
        preferences = value
    }
}

@MainActor
final class InkLifetime {
    typealias Schedule = (Double, @escaping @MainActor () -> Void) -> (@MainActor () -> Void)

    private let schedule: Schedule
    private let now: () -> TimeInterval
    private var deadline: TimeInterval?
    private var cancellation: (@MainActor () -> Void)?
    private var generation = 0
    private(set) var isFading = false
    var onOpacity: ((Double?) -> Void)?
    var onExpire: (() -> Void)?

    init(schedule: @escaping Schedule = InkLifetime.scheduleOnce,
         now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.schedule = schedule
        self.now = now
    }

    func cancel() {
        generation += 1
        cancellation?()
        cancellation = nil
        deadline = nil
        if isFading {
            isFading = false
            onOpacity?(nil)
        }
    }

    func restart(_ preferences: DrawingPreferences, hasInk: Bool, drawing: Bool) {
        cancel()
        guard hasInk, !drawing, !preferences.unlimited else { return }
        let timeout = Double(preferences.seconds)
        let fade = preferences.animate ? min(preferences.fadeDuration, timeout / 2) : 0
        let deadline = now() + timeout
        self.deadline = deadline
        after(max(0, deadline - fade - now())) { [weak self] in
            guard let self else { return }
            let remaining = deadline - now()
            guard fade > 0, remaining > 0 else {
                expire()
                return
            }
            isFading = true
            onOpacity?(min(fade, remaining))
            after(max(0, deadline - now())) { [weak self] in self?.expire() }
        }
    }

    func expireIfDue() {
        if let deadline, now() >= deadline { expire() }
    }

    private func expire() {
        deadline = nil
        generation += 1
        cancellation?()
        cancellation = nil
        let wasFading = isFading
        isFading = false
        onExpire?()
        if wasFading { onOpacity?(nil) }
    }

    private func after(_ delay: Double, action: @escaping @MainActor () -> Void) {
        let token = generation
        cancellation = schedule(delay) { [weak self] in
            guard let self, generation == token else { return }
            generation += 1
            cancellation = nil
            action()
        }
    }

    private static func scheduleOnce(_ delay: Double, action: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(delay))
        let task = Task { @MainActor in
            do { try await clock.sleep(until: deadline, tolerance: .zero) }
            catch { return }
            action()
        }
        return { task.cancel() }
    }
}
