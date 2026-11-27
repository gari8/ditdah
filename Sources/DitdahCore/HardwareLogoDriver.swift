import Foundation
import IOKit

/// Drives the illuminated Apple logo on MacBook Pro with PROLED XDR display.
///
/// Undocumented interfaces, verified on M5 Pro / macOS 27.2 (same approach as the
/// MIT-licensed LogoLight/LogoCore project):
/// 1. CoreBrightness `BrightnessSystemClient`: `LEBacklightMode = 0` makes macOS stop driving the logo.
/// 2. IOKit `AppleARMPWMDevice` named `bklb-backlight`: write `set-enabled`, `set-hz`, `set-duty-cycle`.
/// 3. Put `LEBacklightMode` back to the value it had before, so macOS takes over again.
///
/// Mode 0 survives the process, so the original mode is saved in user defaults while the
/// logo is held, and `healIfNeeded()` restores it on the next launch after a crash.
public final class HardwareLogoDriver: LogoDriver, @unchecked Sendable {
    public static let maxDuty = 0.77
    static let minDuty = 0.005
    static let heldModeKey = "DitdahHeldLogoOriginalMode"

    private typealias CopyFn = @convention(c) (AnyObject, Selector, AnyObject) -> Unmanaged<AnyObject>?
    private typealias SetFn = @convention(c) (AnyObject, Selector, AnyObject, AnyObject) -> Void

    private let client: NSObject
    private let copySel = NSSelectorFromString("copyPropertyForKey:")
    private let setSel = NSSelectorFromString("setProperty:forKey:")
    private let pwm: io_service_t
    private let defaults: UserDefaults

    public var isHardware: Bool { true }

    /// One fixed defaults suite, so the app, `swift run`, and a future CLI all see the same marker.
    public static var sharedDefaults: UserDefaults { UserDefaults(suiteName: "dev.ditdah.logo") ?? .standard }

    public init?(defaults: UserDefaults = HardwareLogoDriver.sharedDefaults) {
        let path = "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
        guard dlopen(path, RTLD_LAZY) != nil,
              let cls = NSClassFromString("BrightnessSystemClient") as? NSObject.Type else { return nil }
        let client = cls.init()
        guard client.responds(to: copySel), client.responds(to: setSel),
              let pwm = Self.findLogoPWM() else { return nil }
        self.client = client
        self.pwm = pwm
        self.defaults = defaults
        guard mode() != nil else { return nil } // deinit releases pwm
    }

    deinit { IOObjectRelease(pwm) }

    // MARK: LogoDriver

    public func takeOver() {
        if defaults.object(forKey: Self.heldModeKey) == nil {
            defaults.set(mode() ?? 2, forKey: Self.heldModeKey)
        }
        setMode(0)
        // CoreBrightness turns the PWM channel off once it lets go.
        for _ in 0..<40 where pwmState().enabled {
            Thread.sleep(forTimeInterval: 0.025)
        }
    }

    public func setLit(_ isLit: Bool, brightness: Double) {
        guard isLit else {
            // A duty cycle of 0 is rejected (kIOReturnBadArgument), so switch the channel off.
            IORegistryEntrySetCFProperties(pwm, ["set-enabled": false] as CFDictionary)
            return
        }
        let duty = min(Self.maxDuty, max(Self.minDuty, brightness * Self.maxDuty))
        let props: [String: Any] = [
            "set-enabled": true,
            "set-hz": 25_000,
            "set-duty-cycle": UInt64(duty * 4_294_967_296.0),
        ]
        IORegistryEntrySetCFProperties(pwm, props as CFDictionary)
    }

    public func restore() {
        setLit(false, brightness: 0)
        let original = defaults.object(forKey: Self.heldModeKey) as? Int ?? 2
        setMode(0)
        Thread.sleep(forTimeInterval: 0.3)
        setMode(original)
        defaults.removeObject(forKey: Self.heldModeKey)
    }

    /// If a previous run died while holding the logo, give it back to macOS now.
    public func healIfNeeded() {
        guard defaults.object(forKey: Self.heldModeKey) != nil else { return }
        restore()
    }

    // MARK: Inspection

    public func mode() -> Int? {
        (copyProperty("LEBacklightMode") as? NSNumber)?.intValue
    }

    /// Raw PWM registers, for diagnostics: `high + low` ticks make one 25 kHz period.
    public func pwmState() -> (enabled: Bool, high: Int, low: Int) {
        func int(_ key: String) -> Int {
            (IORegistryEntryCreateCFProperty(pwm, key as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? NSNumber)?.intValue ?? -1
        }
        let enabled = (IORegistryEntryCreateCFProperty(pwm, "enabled" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? NSNumber)?.boolValue ?? false
        return (enabled, int("high-period"), int("low-period"))
    }

    // MARK: Private

    private func copyProperty(_ key: String) -> Any? {
        let fn = unsafeBitCast(client.method(for: copySel), to: CopyFn.self)
        return fn(client, copySel, key as NSString)?.takeRetainedValue()
    }

    private func setMode(_ value: Int) {
        let fn = unsafeBitCast(client.method(for: setSel), to: SetFn.self)
        fn(client, setSel, NSNumber(value: value), "LEBacklightMode" as NSString)
    }

    private static func findLogoPWM() -> io_service_t? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleARMPWMDevice"), &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }
        while case let service = IOIteratorNext(iterator), service != 0 {
            var name = [CChar](repeating: 0, count: 128)
            IORegistryEntryGetName(service, &name)
            let bytes = name.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
            if String(decoding: bytes, as: UTF8.self) == "bklb-backlight" { return service }
            IOObjectRelease(service)
        }
        return nil
    }
}
