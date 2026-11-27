// Ditdah spike v2: blink the lid logo (bklb-backlight PWM) in Morse.
// Mechanism (same undocumented path as the MIT-licensed LogoLight/LogoCore):
//   1. CoreBrightness BrightnessSystemClient: LEBacklightMode = 0  -> CoreBrightness stops driving the logo
//   2. IOKit AppleARMPWMDevice "bklb-backlight": set-enabled / set-hz / set-duty-cycle
//   3. Restore: LEBacklightMode 0 -> 2 (macOS follows the display again)
// Usage: ./logoblink [TEXT] [WPM] [DUTY%]      e.g. ./logoblink SOS 8 40
//        ./logoblink restore                   (put the logo back under macOS control)
import Foundation
import IOKit

// ---- CoreBrightness ----
guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY) != nil,
      let bscls = NSClassFromString("BrightnessSystemClient") as? NSObject.Type else {
    print("CoreBrightness unavailable"); exit(1)
}
let bs = bscls.init()
func cbGet(_ k: String) -> Any? { bs.perform(NSSelectorFromString("copyPropertyForKey:"), with: k)?.takeRetainedValue() }
func cbSet(_ v: Any, _ k: String) { _ = bs.perform(NSSelectorFromString("setProperty:forKey:"), with: v, with: k) }

// ---- PWM device ----
var it: io_iterator_t = 0
IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleARMPWMDevice"), &it)
var pwm: io_service_t = 0
while case let s = IOIteratorNext(it), s != 0 {
    var name = [CChar](repeating: 0, count: 128)
    IORegistryEntryGetName(s, &name)
    if String(cString: name) == "bklb-backlight" { pwm = s; break }
    IOObjectRelease(s)
}
guard pwm != 0 else { print("bklb-backlight not found: this Mac has no controllable logo (simulator mode)"); exit(1) }

func prop(_ k: String) -> Any? { IORegistryEntryCreateCFProperty(pwm, k as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() }
var writeTimes: [Double] = []
@discardableResult func pwmSet(_ d: [String: Any]) -> kern_return_t {
    let t = Date(); let kr = IORegistryEntrySetCFProperties(pwm, d as CFDictionary)
    writeTimes.append(Date().timeIntervalSince(t)); return kr
}
func setDuty(_ frac: Double) -> kern_return_t {
    if frac <= 0 { return pwmSet(["set-enabled": false]) }   // duty 0 is rejected (kIOReturnBadArgument)
    return pwmSet(["set-enabled": true, "set-hz": 25_000, "set-duty-cycle": UInt64(frac * 4_294_967_296.0)])
}

func restore() {
    cbSet(NSNumber(value: 0), "LEBacklightMode"); Thread.sleep(forTimeInterval: 0.3)
    cbSet(NSNumber(value: 2), "LEBacklightMode")
    print("restored: LEBacklightMode=\(cbGet("LEBacklightMode") ?? "nil")")
}

let args = CommandLine.arguments
if args.count > 1 && args[1] == "restore" { restore(); exit(0) }
let text = (args.count > 1 ? args[1] : "SOS").uppercased()
let wpm = args.count > 2 ? Double(args[2]) ?? 8 : 8
let duty = min(77, max(1, args.count > 3 ? Double(args[3]) ?? 40 : 40)) / 100
let unit = 1.2 / wpm

signal(SIGINT, SIG_IGN)
let sig = DispatchSource.makeSignalSource(signal: SIGINT, queue: .global())
sig.setEventHandler { restore(); exit(130) }
sig.resume()

print("before: mode=\(cbGet("LEBacklightMode") ?? "nil") high=\(prop("high-period") ?? "?") low=\(prop("low-period") ?? "?")")
cbSet(NSNumber(value: 0), "LEBacklightMode")
// wait for CoreBrightness to let go of the channel
for _ in 0..<20 { if (prop("enabled") as? Bool) == false { break }; Thread.sleep(forTimeInterval: 0.05) }
print("taken over: mode=\(cbGet("LEBacklightMode") ?? "nil") enabled=\(prop("enabled") ?? "?")")

// verify writes really land (readback of high-period, 960 ticks per period)
var kr = setDuty(duty); Thread.sleep(forTimeInterval: 0.05)
print("ON  write kr=\(kr) high=\(prop("high-period") ?? "?") low=\(prop("low-period") ?? "?") (expect high≈\(Int(duty*960)))")
kr = setDuty(0); Thread.sleep(forTimeInterval: 0.05)
print("OFF write kr=\(kr) high=\(prop("high-period") ?? "?") low=\(prop("low-period") ?? "?")")
Thread.sleep(forTimeInterval: 1)

let table: [Character: String] = [
    "A":".-","B":"-...","C":"-.-.","D":"-..","E":".","F":"..-.","G":"--.","H":"....","I":"..","J":".---",
    "K":"-.-","L":".-..","M":"--","N":"-.","O":"---","P":".--.","Q":"--.-","R":".-.","S":"...","T":"-",
    "U":"..-","V":"...-","W":".--","X":"-..-","Y":"-.--","Z":"--..","0":"-----","1":".----","2":"..---",
    "3":"...--","4":"....-","5":".....","6":"-....","7":"--...","8":"---..","9":"----."]
func wait(_ u: Double) { Thread.sleep(forTimeInterval: u * unit) }

print("sending \"\(text)\" at \(Int(wpm)) WPM, duty \(Int(duty*100))%")
let t0 = Date()
for (wi, word) in text.split(separator: " ").enumerated() {
    if wi > 0 { wait(7) }
    for (ci, ch) in word.enumerated() {
        if ci > 0 { wait(3) }
        guard let code = table[ch] else { continue }
        for (si, sym) in code.enumerated() {
            if si > 0 { wait(1) }
            _ = setDuty(duty); wait(sym == "." ? 1 : 3); _ = setDuty(0)
            print(sym, terminator: ""); fflush(stdout)
        }
        print(" ", terminator: "")
    }
}
let ms = writeTimes.map { $0 * 1000 }
print(String(format: "\ndone in %.2fs; PWM write latency avg %.2f ms, max %.2f ms (%d writes)",
             Date().timeIntervalSince(t0), ms.reduce(0, +) / Double(ms.count), ms.max() ?? 0, ms.count))
Thread.sleep(forTimeInterval: 0.5)
restore()
print("after: high=\(prop("high-period") ?? "?") low=\(prop("low-period") ?? "?") enabled=\(prop("enabled") ?? "?")")
