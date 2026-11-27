import Foundation

/// Something that can light the lid logo. All calls come from one serial queue
/// (see `Transmitter`), so implementations don't need their own locking.
public protocol LogoDriver: AnyObject, Sendable {
    /// False for the on-screen simulator used on Macs without a controllable logo.
    var isHardware: Bool { get }
    /// Take the logo away from macOS. May block for up to about a second.
    func takeOver()
    /// Brightness is 0...1 of the driver's safe maximum.
    func setLit(_ isLit: Bool, brightness: Double)
    /// Hand the logo back to macOS in the state it was in before `takeOver()`.
    func restore()
}

/// No hardware: the app still runs and shows the signal on screen.
public final class SimulatedLogoDriver: LogoDriver, @unchecked Sendable {
    public init() {}
    public var isHardware: Bool { false }
    public func takeOver() {}
    public func setLit(_ isLit: Bool, brightness: Double) {}
    public func restore() {}
}

public enum LogoDrivers {
    /// Hardware driver when this Mac has a controllable logo, otherwise the simulator.
    /// Also repairs a logo left dark by a previous crash.
    public static func makeDefault(forceSimulated: Bool = false) -> LogoDriver {
        if forceSimulated { return SimulatedLogoDriver() }
        guard let hardware = HardwareLogoDriver() else { return SimulatedLogoDriver() }
        hardware.healIfNeeded()
        return hardware
    }
}
