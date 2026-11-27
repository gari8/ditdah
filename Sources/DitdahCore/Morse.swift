import Foundation

/// International Morse code (ITU-R M.1677-1): letters, digits, and standard timing.
public enum Morse {
    public static let table: [Character: String] = [
        "A": ".-", "B": "-...", "C": "-.-.", "D": "-..", "E": ".", "F": "..-.", "G": "--.",
        "H": "....", "I": "..", "J": ".---", "K": "-.-", "L": ".-..", "M": "--", "N": "-.",
        "O": "---", "P": ".--.", "Q": "--.-", "R": ".-.", "S": "...", "T": "-", "U": "..-",
        "V": "...-", "W": ".--", "X": "-..-", "Y": "-.--", "Z": "--..",
        "0": "-----", "1": ".----", "2": "..---", "3": "...--", "4": "....-",
        "5": ".....", "6": "-....", "7": "--...", "8": "---..", "9": "----.",
    ]

    private static let reverse: [String: Character] = Dictionary(
        uniqueKeysWithValues: table.map { ($0.value, $0.key) }
    )

    /// Dit length in seconds for a given speed, using the PARIS standard (50 units per word).
    public static func unitSeconds(wpm: Double) -> Double { 1.2 / wpm }

    /// Uppercases and collapses runs of whitespace into single spaces.
    public static func normalize(_ text: String) -> String {
        text.uppercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// True when the text has at least one letter or digit and nothing Morse can't send.
    public static func isSendable(_ text: String) -> Bool {
        let normalized = normalize(text)
        guard !normalized.isEmpty else { return false }
        return normalized.allSatisfy { $0 == " " || table[$0] != nil }
    }

    public static func code(for character: Character) -> String? {
        table[Character(character.uppercased())]
    }

    public static func decode(_ code: String) -> Character? { reverse[code] }

    /// One key-down or key-up span. `characterIndex` points into the normalized text.
    public struct Event: Equatable, Sendable {
        public var isOn: Bool
        public var units: Int
        public var characterIndex: Int
        public var symbol: Character?

        public init(isOn: Bool, units: Int, characterIndex: Int, symbol: Character? = nil) {
            self.isOn = isOn
            self.units = units
            self.characterIndex = characterIndex
            self.symbol = symbol
        }
    }

    /// Timeline for already-normalized text. Gaps: 1 unit inside a letter, 3 between letters,
    /// 7 between words. A trailing space adds a final 7-unit word gap ("PARIS " = 50 units).
    public static func timeline(_ text: String) -> [Event] {
        var events: [Event] = []
        var pendingGap = 0
        for (index, character) in text.enumerated() {
            if character == " " {
                if !events.isEmpty { pendingGap = 7 }
                continue
            }
            guard let code = table[character] else { continue }
            if pendingGap > 0 {
                events.append(Event(isOn: false, units: pendingGap, characterIndex: index))
            }
            for (offset, symbol) in code.enumerated() {
                if offset > 0 { events.append(Event(isOn: false, units: 1, characterIndex: index)) }
                events.append(Event(isOn: true, units: symbol == "." ? 1 : 3, characterIndex: index, symbol: symbol))
            }
            pendingGap = 3
        }
        if pendingGap == 7 {
            events.append(Event(isOn: false, units: 7, characterIndex: max(0, text.count - 1)))
        }
        return events
    }

    public static func totalUnits(_ events: [Event]) -> Int { events.reduce(0) { $0 + $1.units } }
}
