import Foundation
import Testing
@testable import DitdahCore

@Suite struct MorseTests {
    @Test func parisIsFiftyUnits() {
        #expect(Morse.totalUnits(Morse.timeline("PARIS ")) == 50)
    }

    @Test func gaps() {
        #expect(Morse.timeline("E").map(\.units) == [1])
        #expect(Morse.timeline("EE").map(\.units) == [1, 3, 1])
        #expect(Morse.timeline("E E").map(\.units) == [1, 7, 1])
        #expect(Morse.timeline("A").map(\.units) == [1, 1, 3])
    }

    @Test func characterIndexesPointIntoText() {
        let on = Morse.timeline("HI YO").filter(\.isOn).map(\.characterIndex)
        #expect(Set(on) == [0, 1, 3, 4])
    }

    @Test func normalizeAndValidate() {
        #expect(Morse.normalize("  ship   it ") == "SHIP IT")
        #expect(Morse.isSendable("Ship it 2"))
        #expect(!Morse.isSendable("   "))
        #expect(!Morse.isSendable("café"))
    }

    @Test func roundTrip() {
        for (character, code) in Morse.table {
            #expect(Morse.decode(code) == character)
        }
    }

    @Test func unitLength() {
        #expect(abs(Morse.unitSeconds(wpm: 20) - 0.06) < 1e-9)
    }
}

final class RecordingDriver: LogoDriver, @unchecked Sendable {
    private let lock = NSLock()
    private var _log: [String] = []
    var log: [String] { lock.withLock { _log } }
    var isHardware: Bool { true }
    private func record(_ entry: String) { lock.withLock { _log.append(entry) } }
    func takeOver() { record("take") }
    func setLit(_ isLit: Bool, brightness: Double) { record(isLit ? "on" : "off") }
    func restore() { record("restore") }
}

@Suite struct TransmitterTests {
    private func waitFor(_ condition: () -> Bool, timeout: TimeInterval = 3) async {
        let end = Date().addingTimeInterval(timeout)
        while !condition() && Date() < end { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func sendTakesOverBlinksAndHandsBack() async {
        let driver = RecordingDriver()
        let transmitter = Transmitter(driver: driver, releaseDelay: 0.05)
        transmitter.wpm = 40
        transmitter.send("ee")
        await waitFor { driver.log.last == "restore" }
        #expect(driver.log == ["take", "on", "off", "on", "off", "restore"])
    }

    @Test func timingMatchesWPM() async {
        let driver = RecordingDriver()
        let transmitter = Transmitter(driver: driver, releaseDelay: 10)
        transmitter.wpm = 20 // 60 ms units; "PARIS" without trailing gap = 43 units = 2.58 s
        let finished = Finished()
        var callbacks = Transmitter.Callbacks()
        callbacks.onFinished = { finished.mark() }
        transmitter.callbacks = callbacks
        let start = Date()
        transmitter.send("PARIS")
        await waitFor({ finished.done }, timeout: 5)
        let elapsed = Date().timeIntervalSince(start)
        // Shared CI runners can stall for a moment; local runs land within a few ms.
        let tolerance = ProcessInfo.processInfo.environment["CI"] == nil ? 0.12 : 0.6
        #expect(abs(elapsed - 2.58) < tolerance)
        transmitter.shutdown()
        #expect(driver.log.last == "restore")
    }

    @Test func loopTurnsLEDOffForTheWordGap() async {
        let driver = RecordingDriver()
        let transmitter = Transmitter(driver: driver, releaseDelay: 10)
        transmitter.wpm = 40 // 30 ms units: "E" + 7-unit gap repeats every 240 ms
        transmitter.loop = true
        transmitter.send("E")
        try? await Task.sleep(for: .milliseconds(700))
        transmitter.shutdown()
        let lit = driver.log.filter { $0 == "on" || $0 == "off" }
        #expect(lit.filter { $0 == "on" }.count >= 2)
        // Every "on" must be followed by an "off" before the next "on".
        #expect(!zip(lit, lit.dropFirst()).contains { $0 == "on" && $1 == "on" })
    }

    @Test func newSendReplacesOldAndStopLeavesLEDOff() async {
        let driver = RecordingDriver()
        let transmitter = Transmitter(driver: driver, releaseDelay: 10)
        transmitter.wpm = 5
        transmitter.send("TTTT")
        try? await Task.sleep(for: .milliseconds(100))
        transmitter.stop()
        transmitter.shutdown()
        #expect(driver.log.filter { $0 == "take" }.count == 1)
        #expect(driver.log.suffix(2) == ["off", "restore"])
    }
}

final class Finished: @unchecked Sendable {
    private let lock = NSLock()
    private var _done = false
    var done: Bool { lock.withLock { _done } }
    func mark() { lock.withLock { _done = true } }
}
