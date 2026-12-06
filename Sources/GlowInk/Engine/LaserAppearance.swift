import Foundation

struct LaserColor: Codable, Equatable, Sendable {
    var red: Double
    var green: Double
    var blue: Double

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(_ hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 255) / 255,
            green: Double((hex >> 8) & 255) / 255,
            blue: Double(hex & 255) / 255
        )
    }

    static let laserRed = LaserColor(0xFF2929)
    static let white = LaserColor(0xFFFFFF)

    func mixed(with other: Self, amount: Double) -> Self {
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * amount }
        return Self(
            red: mix(red, other.red),
            green: mix(green, other.green),
            blue: mix(blue, other.blue)
        )
    }

    var normalized: Self {
        Self(
            red: red.limited(to: 0...1, fallback: 1),
            green: green.limited(to: 0...1, fallback: 0),
            blue: blue.limited(to: 0...1, fallback: 0)
        )
    }
}

struct LaserAppearance: Codable, Equatable, Sendable {
    var thickness = 4.5
    var glowIntensity = 1.0
    var glowRadius = 5.0
    var coreThickness = 1.5
    var coreBrightness = 191.0 / 214.0
    var opacity = 1.0
    var color = LaserColor.laserRed

    static let standard = Self()

    var maximumCoreThickness: Double { min(6, thickness * 0.82) }
    var effectiveCoreThickness: Double { min(coreThickness, maximumCoreThickness) }
    var coreColor: LaserColor { color.mixed(with: .white, amount: coreBrightness) }

    var glowColor: LaserColor {
        if color == .laserRed { return LaserColor(0xFF1515) }
        let neutralBrightness = min(color.red, color.green, color.blue)
        if neutralBrightness > 0.88 {
            return color.mixed(with: LaserColor(0x6B96F0), amount: (neutralBrightness - 0.88) / 0.12)
        }
        let peak = max(color.red, color.green, color.blue)
        let lift = peak > 0 ? max(1, 0.78 / peak) : 1
        return LaserColor(red: color.red * lift, green: color.green * lift, blue: color.blue * lift)
    }

    var haloWidth: Double { thickness + 7.5 }
    var spread: Double {
        let radius = glowIntensity > 0 ? haloWidth / 2 + glowRadius * 2.4 : thickness / 2
        return radius + 1
    }

    var normalized: Self {
        var result = self
        result.thickness = thickness.limited(to: 1...15, fallback: Self.standard.thickness)
        result.glowIntensity = glowIntensity.limited(to: 0...1, fallback: Self.standard.glowIntensity)
        result.glowRadius = glowRadius.limited(to: 0...20, fallback: Self.standard.glowRadius)
        result.coreThickness = coreThickness.limited(to: 0...6, fallback: Self.standard.coreThickness)
        result.coreBrightness = coreBrightness.limited(to: 0...1, fallback: Self.standard.coreBrightness)
        result.opacity = opacity.limited(to: 0...1, fallback: Self.standard.opacity)
        result.color = color.normalized
        return result
    }
}

struct AppearancePreferences {
    private let defaults: UserDefaults
    private let key = "laserAppearance.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> LaserAppearance {
        guard let data = defaults.data(forKey: key),
              let appearance = try? PropertyListDecoder().decode(LaserAppearance.self, from: data)
        else { return .standard }
        return appearance.normalized
    }

    func save(_ appearance: LaserAppearance) {
        if let data = try? PropertyListEncoder().encode(appearance.normalized) {
            defaults.set(data, forKey: key)
        }
    }
}

private extension Double {
    func limited(to range: ClosedRange<Double>, fallback: Double) -> Double {
        isFinite ? min(max(self, range.lowerBound), range.upperBound) : fallback
    }
}
