// Ditdah feasibility spike: blink one CoreBrightness "keyboard backlight" zone in Morse.
// Usage: ./blink list
//        ./blink <id> [TEXT] [WPM]      e.g. ./blink 13 SOS 8
// Restores the original brightness / auto-brightness on exit (incl. Ctrl-C).
import Foundation

guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW) != nil,
      let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else {
    print("CoreBrightness / KeyboardBrightnessClient unavailable (simulator mode would kick in here)"); exit(1)
}
let client = cls.init()

func imp<T>(_ s: String, _ t: T.Type) -> (Selector, T) {
    let sel = NSSelectorFromString(s); return (sel, unsafeBitCast(client.method(for: sel), to: t))
}
let (sGet, getB)    = imp("brightnessForKeyboard:", (@convention(c) (AnyObject, Selector, UInt64) -> Float).self)
let (sSet, setB)    = imp("setBrightness:fadeSpeed:commit:forKeyboard:", (@convention(c) (AnyObject, Selector, Float, Int32, Bool, UInt64) -> Bool).self)
let (sIsA, isAuto)  = imp("isAutoBrightnessEnabledForKeyboard:", (@convention(c) (AnyObject, Selector, UInt64) -> Bool).self)
let (sA, setAuto)   = imp("enableAutoBrightness:forKeyboard:", (@convention(c) (AnyObject, Selector, Bool, UInt64) -> Bool).self)
let (sDim, suspend) = imp("suspendIdleDimming:forKeyboard:", (@convention(c) (AnyObject, Selector, Bool, UInt64) -> Bool).self)

let ids = (client.perform(NSSelectorFromString("copyKeyboardBacklightIDs"))?.takeRetainedValue() as? [NSNumber])?.map(\.uint64Value) ?? []
let args = CommandLine.arguments
if args.count < 2 || args[1] == "list" {
    for id in ids { print("id \(id): brightness \(getB(client, sGet, id)) auto \(isAuto(client, sIsA, id))") }
    exit(0)
}
guard let id = UInt64(args[1]), ids.contains(id) else { print("unknown id; known: \(ids)"); exit(1) }
let text = (args.count > 2 ? args[2] : "SOS").uppercased()
let wpm = args.count > 3 ? Double(args[3]) ?? 8 : 8
let unit = 1.2 / wpm   // PARIS standard: dit length in seconds

let origB = getB(client, sGet, id), origAuto = isAuto(client, sIsA, id)
func restore() {
    _ = setB(client, sSet, origB, 0, true, id)
    _ = setAuto(client, sA, origAuto, id)
    _ = suspend(client, sDim, false, id)
}
signal(SIGINT, SIG_IGN)
let sigSrc = DispatchSource.makeSignalSource(signal: SIGINT, queue: .global())
sigSrc.setEventHandler { restore(); print("\nrestored"); exit(130) }
sigSrc.resume()

let table: [Character: String] = [
    "A":".-","B":"-...","C":"-.-.","D":"-..","E":".","F":"..-.","G":"--.","H":"....","I":"..","J":".---",
    "K":"-.-","L":".-..","M":"--","N":"-.","O":"---","P":".--.","Q":"--.-","R":".-.","S":"...","T":"-",
    "U":"..-","V":"...-","W":".--","X":"-..-","Y":"-.--","Z":"--..","0":"-----","1":".----","2":"..---",
    "3":"...--","4":"....-","5":".....","6":"-....","7":"--...","8":"---..","9":"----."]

func light(_ on: Bool) { _ = setB(client, sSet, on ? 1.0 : 0.0, 0, false, id) }
func wait(_ units: Double) { Thread.sleep(forTimeInterval: units * unit) }

_ = setAuto(client, sA, false, id)
_ = suspend(client, sDim, true, id)
print("id \(id): sending \"\(text)\" at \(Int(wpm)) WPM (dit \(Int(unit*1000)) ms). Watch the keyboard AND the lid.")
light(false); Thread.sleep(forTimeInterval: 1)
let t0 = Date()
for (wi, word) in text.split(separator: " ").enumerated() {
    if wi > 0 { wait(7) }
    for (ci, ch) in word.enumerated() {
        if ci > 0 { wait(3) }
        guard let code = table[ch] else { continue }
        for (si, sym) in code.enumerated() {
            if si > 0 { wait(1) }
            light(true); wait(sym == "." ? 1 : 3); light(false)
            print(sym, terminator: ""); fflush(stdout)
        }
        print(" ", terminator: "")
    }
}
print(String(format: "\ndone in %.2fs", Date().timeIntervalSince(t0)))
Thread.sleep(forTimeInterval: 0.5)
restore()
