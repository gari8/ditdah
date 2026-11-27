import Foundation

/// Plays Morse on a `LogoDriver` from its own serial queue, so UI work never stretches a dit.
///
/// - Each edge is scheduled against an absolute deadline (no drift from chained sleeps).
/// - The logo is taken over once per send or keying session and handed back to macOS after
///   `releaseDelay` seconds of inactivity.
/// - Every exit path leaves the LED off.
public final class Transmitter: @unchecked Sendable {
    public struct Callbacks: Sendable {
        public var onLit: @Sendable (Bool) -> Void = { _ in }
        public var onCharacter: @Sendable (Int) -> Void = { _ in }
        public var onSymbol: @Sendable (Character) -> Void = { _ in }
        /// Called when a send ends on its own or is stopped (not when a newer send replaces it).
        public var onFinished: @Sendable () -> Void = {}
        public init() {}
    }

    public let driver: LogoDriver
    public let releaseDelay: TimeInterval
    /// Optional audio sidetone, gated on the same edges as the LED.
    public let sidetone: Sidetone?
    public var isHardware: Bool { driver.isHardware }

    private let queue = DispatchQueue(label: "dev.ditdah.signal", qos: .userInteractive)
    private let lock = NSLock()
    private var _wpm: Double = 12
    private var _brightness: Double = 0.8
    private var _loop = false
    private var _generation = 0
    private var _callbacks = Callbacks()

    // Queue-confined state.
    private var armed = false
    private var idleToken = 0
    /// Keeps App Nap from stretching sleeps while the logo is ours (e.g. looping BRB in the background).
    private var activity: NSObjectProtocol?

    public init(driver: LogoDriver, releaseDelay: TimeInterval = 1.5, sidetone: Sidetone? = nil) {
        self.driver = driver
        self.releaseDelay = releaseDelay
        self.sidetone = sidetone
    }

    // MARK: Settings (safe from any thread)

    public var wpm: Double {
        get { lock.withLock { _wpm } }
        set { lock.withLock { _wpm = min(40, max(5, newValue)) } }
    }

    /// 0...1 of the driver's safe maximum.
    public var brightness: Double {
        get { lock.withLock { _brightness } }
        set { lock.withLock { _brightness = min(1, max(0.05, newValue)) } }
    }

    public var loop: Bool {
        get { lock.withLock { _loop } }
        set { lock.withLock { _loop = newValue } }
    }

    public var callbacks: Callbacks {
        get { lock.withLock { _callbacks } }
        set { lock.withLock { _callbacks = newValue } }
    }

    // MARK: Commands

    /// Sends `text` (normalized first). Replaces whatever is playing.
    public func send(_ text: String) {
        let normalized = Morse.normalize(text)
        let generation = bumpGeneration()
        queue.async { self.run(normalized, generation: generation) }
    }

    public func stop() {
        bumpGeneration()
        queue.async {
            self.setLit(false)
            self.callbacks.onFinished()
            self.scheduleRelease()
        }
    }

    /// Manual keying: LED on while held. Cancels any send.
    public func keyDown() {
        let generation = bumpGeneration()
        queue.async {
            self.ensureArmed()
            guard self.isCurrent(generation) else { return }
            self.setLit(true)
        }
    }

    public func keyUp() {
        queue.async {
            self.setLit(false)
            self.scheduleRelease()
        }
    }

    /// Stops everything and hands the logo back to macOS before returning.
    /// Call on quit, on SIGTERM, and before sleep. Don't call from the signal queue.
    public func shutdown() {
        bumpGeneration()
        queue.sync {
            self.setLit(false)
            self.releaseIfArmed()
        }
    }

    // MARK: Queue-confined

    private func run(_ text: String, generation: Int) {
        let events = Morse.timeline(text)
        guard !events.isEmpty else { return }
        ensureArmed()

        var deadline = DispatchTime.now().uptimeNanoseconds
        repeat {
            for event in events {
                guard isCurrent(generation) else { return setLit(false) }
                let callbacks = self.callbacks
                if event.isOn {
                    callbacks.onCharacter(event.characterIndex)
                    if let symbol = event.symbol { callbacks.onSymbol(symbol) }
                }
                setLit(event.isOn)
                deadline += nanoseconds(units: event.units)
                guard wait(until: deadline, generation: generation) else { return setLit(false) }
            }
            if loop, events.last?.isOn == true || events.last?.units != 7 {
                // Word gap before repeating. The last event is usually a dit or dah, so switch
                // the LED off first; otherwise it stays lit through the gap into the next word.
                setLit(false)
                deadline += nanoseconds(units: 7)
                guard wait(until: deadline, generation: generation) else { return setLit(false) }
            }
        } while loop && isCurrent(generation)

        setLit(false)
        if isCurrent(generation) { callbacks.onFinished() }
        scheduleRelease()
    }

    private func setLit(_ isLit: Bool) {
        if armed { driver.setLit(isLit, brightness: brightness) }
        sidetone?.setGate(isLit)
        callbacks.onLit(isLit)
    }

    private func ensureArmed() {
        idleToken &+= 1
        guard !armed else { return }
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .latencyCritical, .idleSystemSleepDisabled],
            reason: "Sending Morse on the logo"
        )
        driver.takeOver()
        armed = true
    }

    private func scheduleRelease() {
        idleToken &+= 1
        let token = idleToken
        queue.asyncAfter(deadline: .now() + releaseDelay) {
            guard token == self.idleToken else { return }
            self.releaseIfArmed()
        }
    }

    private func releaseIfArmed() {
        guard armed else { return }
        driver.restore()
        armed = false
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    private func wait(until deadline: UInt64, generation: Int) -> Bool {
        while true {
            let now = DispatchTime.now().uptimeNanoseconds
            if now >= deadline { return true }
            guard isCurrent(generation) else { return false }
            let remaining = deadline - now
            // Sleep in short slices so stop/replace reacts within a few milliseconds.
            usleep(useconds_t(min(remaining, 4_000_000) / 1_000))
        }
    }

    private func nanoseconds(units: Int) -> UInt64 {
        UInt64(Double(units) * Morse.unitSeconds(wpm: wpm) * 1_000_000_000)
    }

    // MARK: Generation

    @discardableResult
    private func bumpGeneration() -> Int {
        lock.withLock {
            _generation &+= 1
            return _generation
        }
    }

    private func isCurrent(_ generation: Int) -> Bool {
        lock.withLock { _generation == generation }
    }
}
