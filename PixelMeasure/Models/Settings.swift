import AppKit
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    // A letter, not a symbol: symbol keys move around between keyboard layouts.
    static let measure = Self("measure", initial: .init(.m, modifiers: [.control, .option, .command]))
}

enum MeasureUnit: String, CaseIterable, Identifiable {
    case points, pixels

    var id: String { rawValue }
    var title: String { self == .points ? "Points (pt)" : "Pixels (px)" }
    var suffix: String { self == .points ? "pt" : "px" }

    func format(_ pixels: Int, scale: CGFloat) -> String {
        switch self {
        case .pixels:
            return String(pixels)
        case .points:
            let value = Double(pixels) / Double(scale)
            return value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
        }
    }
}

// Read straight from UserDefaults, so the overlay and the @AppStorage in the settings stay in sync.
enum Prefs {
    static let unitKey = "unit"
    static let toleranceKey = "tolerance"
    static let toleranceDefault = 8

    static let lineWidthKey = "lineWidth"
    static let lineWidthDefault = 1
    static let guideColorKey = "guideColor"
    static let measureColorKey = "measureColor"
    static let guideColorDefault = "#2F6BDB"
    static let measureColorDefault = "#D6245A"

    static var lineWidth: CGFloat {
        guard let value = UserDefaults.standard.object(forKey: lineWidthKey) as? Int else { return CGFloat(lineWidthDefault) }
        return CGFloat(min(max(value, 1), 6))
    }

    static func color(forKey key: String, default fallback: String) -> NSColor {
        NSColor(hex: UserDefaults.standard.string(forKey: key) ?? fallback) ?? NSColor(hex: fallback) ?? .systemRed
    }

    static var unit: MeasureUnit {
        get { UserDefaults.standard.string(forKey: unitKey).flatMap(MeasureUnit.init(rawValue:)) ?? .points }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: unitKey) }
    }

    static var tolerance: Int {
        get {
            guard let value = UserDefaults.standard.object(forKey: toleranceKey) as? Int else { return toleranceDefault }
            return min(max(value, 0), 255)
        }
        set { UserDefaults.standard.set(min(max(newValue, 0), 255), forKey: toleranceKey) }
    }
}

extension NSColor {
    convenience init?(hex: String) {
        var string = hex.trimmingCharacters(in: .whitespaces)
        if string.hasPrefix("#") { string.removeFirst() }
        guard string.count == 6, let value = UInt32(string, radix: 16) else { return nil }
        self.init(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }

    var hexString: String {
        let c = usingColorSpace(.sRGB) ?? self
        return String(
            format: "#%02X%02X%02X",
            Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded())
        )
    }
}
