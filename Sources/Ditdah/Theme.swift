import SwiftUI

enum Palette {
    static let alu1 = Color(hex: 0xE9E9E6)
    static let alu2 = Color(hex: 0xD4D4D0)
    static let alu3 = Color(hex: 0xBDBDB8)
    static let ink = Color(hex: 0x2B2B29)
    static let ink2 = Color(hex: 0x6B6B66)
    static let engrave = Color(hex: 0x8D8D88)
    static let key = Color(hex: 0x2E2D2B)
    static let keyTop = Color(hex: 0x3A3937)
    static let keySkirt = Color(hex: 0x141413)
    static let keyInk = Color(hex: 0xECEBE6)
    static let keyLabel = Color(hex: 0xB8B7B1)
    static let accent = Color(hex: 0xE8B923)   // Braun ET66 yellow
    static let accentDeep = Color(hex: 0x9B7A0E)
    static let accentInk = Color(hex: 0x3D2F00)
    static let orange = Color(hex: 0xE2591B)
    static let ledOff = Color(hex: 0x5D3A2A)
    static let lcd1 = Color(hex: 0xAEB69C)
    static let lcd2 = Color(hex: 0x9FA88C)
    static let lcdInk = Color(hex: 0x1F2419)
    static let bezel = Color(hex: 0x1C1C1B)
    static let slotTop = Color(hex: 0xC9C9C5)
    static let slotBottom = Color(hex: 0xDCDCD8)
    static let error = Color(hex: 0xA3321A)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

extension Font {
    static func lcd(_ size: CGFloat) -> Font { .system(size: size, weight: .regular, design: .monospaced) }
    static let engraved = Font.system(size: 9.5, weight: .medium)
}

/// Small uppercase label printed on the case.
struct EngravedLabel: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .font(.engraved)
            .tracking(2)
            .foregroundStyle(Palette.engrave)
    }
}

/// Deterministic random numbers so the brushed texture looks the same every launch.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
