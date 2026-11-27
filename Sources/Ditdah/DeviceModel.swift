import AppKit
import DitdahCore
import Observation

struct SignalKey: Codable, Identifiable, Equatable {
    var id = UUID()
    var symbol: String
    /// What the key shows and what it sends are the same word, so nothing is ambiguous.
    var word: String

    static let defaults: [SignalKey] = [
        .init(symbol: "cup.and.saucer", word: "COFFEE"),
        .init(symbol: "door.left.hand.open", word: "BRB"),
        .init(symbol: "headphones", word: "BUSY"),
        .init(symbol: "lifepreserver", word: "SOS"),
        .init(symbol: "checkmark.circle", word: "DONE"),
        .init(symbol: "hand.wave", word: "HI"),
        .init(symbol: "paperplane", word: "SHIP IT"),
        .init(symbol: "ladybug", word: "BUG"),
    ]

    static let pickerSymbols = [
        "fork.knife", "takeoutbag.and.cup.and.straw", "wineglass", "music.note",
        "heart", "moon", "phone", "bicycle",
        "house", "sun.max", "zzz", "flame",
        "gift", "alarm", "chevron.left.forwardslash.chevron.right", "cat",
    ]

    static let maxCount = 12
}

struct WaveEdge {
    var time: TimeInterval
    var isOn: Bool
}

@MainActor
@Observable
final class DeviceModel {
    enum Mode { case idle, transmitting, keying }

    // Persistent settings
    var keys: [SignalKey] { didSet { saveKeys() } }
    var wpm: Double { didSet { transmitter.wpm = wpm; UserDefaults.standard.set(wpm, forKey: "wpm") } }
    var isLooping = false { didSet { transmitter.loop = isLooping } }
    var isToneOn: Bool {
        didSet {
            sidetone.isEnabled = isToneOn
            UserDefaults.standard.set(isToneOn, forKey: "tone")
        }
    }

    // Display
    private(set) var displayText = "READY"
    private(set) var highlightIndex: Int?
    private(set) var codeLine = ""
    private(set) var isLit = false
    private(set) var mode: Mode = .idle
    private(set) var activeKeyID: UUID?
    private(set) var edges: [WaveEdge] = []
    let isSimulated: Bool

    // Editing
    var message = ""
    var messageError: String?
    var isEditing = false
    var isAddingKey = false

    @ObservationIgnored private let transmitter: Transmitter
    @ObservationIgnored private let sidetone = Sidetone()
    private var keyDownAt: TimeInterval?
    var isKeyDown: Bool { keyDownAt != nil }
    @ObservationIgnored private var manualCode = ""
    @ObservationIgnored private var manualText = ""
    @ObservationIgnored private var letterTask: Task<Void, Never>?

    init(driver: LogoDriver = LogoDrivers.makeDefault()) {
        transmitter = Transmitter(driver: driver, sidetone: sidetone)
        isToneOn = UserDefaults.standard.bool(forKey: "tone")
        isSimulated = !driver.isHardware
        let stored = UserDefaults.standard.double(forKey: "wpm")
        wpm = stored == 0 ? 12 : stored
        if let data = UserDefaults.standard.data(forKey: "keys"),
           let saved = try? JSONDecoder().decode([SignalKey].self, from: data) {
            keys = saved
        } else {
            keys = SignalKey.defaults
        }
        transmitter.wpm = wpm
        sidetone.isEnabled = isToneOn

        var callbacks = Transmitter.Callbacks()
        callbacks.onLit = { [weak self] on in Self.onMain { self?.handleLit(on) } }
        callbacks.onCharacter = { [weak self] index in Self.onMain { self?.handleCharacter(index) } }
        callbacks.onSymbol = { [weak self] symbol in Self.onMain { self?.appendSymbol(symbol) } }
        callbacks.onFinished = { [weak self] in Self.onMain { self?.handleFinished() } }
        transmitter.callbacks = callbacks
    }

    /// FIFO hop to the main actor (Task ordering isn't guaranteed; the main queue's is).
    private nonisolated static func onMain(_ work: @escaping @MainActor @Sendable () -> Void) {
        DispatchQueue.main.async { MainActor.assumeIsolated(work) }
    }

    // MARK: Sending

    func press(_ key: SignalKey) {
        guard !isEditing else { return }
        // Pressing the key that's sending again stops it.
        if activeKeyID == key.id {
            stop()
            return
        }
        start(text: key.word, keyID: key.id)
    }

    func sendMessage() {
        let trimmed = message.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { messageError = "Enter a message first"; return }
        guard Morse.isSendable(trimmed) else { messageError = "Use letters, numbers, and spaces only"; return }
        messageError = nil
        start(text: trimmed, keyID: nil)
    }

    func stop() {
        transmitter.stop()
        mode = .idle
        activeKeyID = nil
        highlightIndex = nil
        displayText = ""
        codeLine = ""
    }

    private func start(text: String, keyID: UUID?) {
        letterTask?.cancel()
        displayText = Morse.normalize(text)
        highlightIndex = nil
        codeLine = ""
        mode = .transmitting
        activeKeyID = keyID
        transmitter.send(text)
    }

    // MARK: Manual keying

    func keyDown() {
        guard keyDownAt == nil else { return }
        keyDownAt = ProcessInfo.processInfo.systemUptime
        letterTask?.cancel()
        if mode != .keying {
            mode = .keying
            activeKeyID = nil
            highlightIndex = nil
            displayText = manualText
            codeLine = ""
        }
        transmitter.keyDown()
    }

    func keyUp() {
        guard let start = keyDownAt else { return }
        keyDownAt = nil
        transmitter.keyUp()
        let unit = Morse.unitSeconds(wpm: wpm)
        let held = ProcessInfo.processInfo.systemUptime - start
        let symbol: Character = held < unit * 2 ? "." : "-"
        manualCode.append(symbol)
        appendSymbol(symbol)

        letterTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(unit * 3))
            guard !Task.isCancelled, let self else { return }
            self.manualText = String((self.manualText + String(Morse.decode(self.manualCode) ?? "?")).suffix(11))
            self.displayText = self.manualText
            self.manualCode = ""
            self.codeLine += " "
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            self.mode = .idle
        }
    }

    // MARK: Keys

    func addKey(symbol: String, word: String) -> String? {
        let trimmed = word.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return "Enter a word to send" }
        guard Morse.isSendable(trimmed) else { return "Use letters, numbers, and spaces only" }
        guard keys.count < SignalKey.maxCount else { return "The board is full" }
        keys.append(SignalKey(symbol: symbol, word: Morse.normalize(trimmed)))
        return nil
    }

    func remove(_ key: SignalKey) {
        if activeKeyID == key.id { stop() }
        keys.removeAll { $0.id == key.id }
    }

    // MARK: Lifecycle

    func shutdown() {
        transmitter.shutdown()
        letterTask?.cancel()
        keyDownAt = nil
        mode = .idle
        activeKeyID = nil
        highlightIndex = nil
        isLit = false
    }

    // MARK: Transmitter events

    private func handleLit(_ on: Bool) {
        isLit = on
        let now = ProcessInfo.processInfo.systemUptime
        edges.append(WaveEdge(time: now, isOn: on))
        edges.removeAll { now - $0.time > 6 }
    }

    private func handleCharacter(_ index: Int) {
        guard mode == .transmitting else { return }
        if let previous = highlightIndex, index != previous {
            if index < previous {
                codeLine = "" // loop restarted
            } else {
                let skipped = displayText.dropFirst(previous + 1).prefix(index - previous - 1)
                codeLine += skipped.contains(" ") ? " / " : " "
            }
        }
        highlightIndex = index
    }

    private func appendSymbol(_ symbol: Character) {
        codeLine.append(symbol == "." ? "·" : "–")
        if codeLine.count > 26 { codeLine = String(codeLine.suffix(26)) }
    }

    private func handleFinished() {
        guard mode == .transmitting else { return }
        mode = .idle
        activeKeyID = nil
        highlightIndex = nil
    }

    private func saveKeys() {
        if let data = try? JSONEncoder().encode(keys) {
            UserDefaults.standard.set(data, forKey: "keys")
        }
    }
}
