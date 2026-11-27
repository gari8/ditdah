import Foundation
import ObjectiveC
_ = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW)
func dump(_ name: String) {
    guard let cls = objc_getClass(name) as? AnyClass else { print("no \(name)"); return }
    print("\n[\(name)] super=\(class_getSuperclass(cls).map{NSStringFromClass($0)} ?? "-")")
    for c in [cls, object_getClass(cls)!] {
        var n: UInt32 = 0
        if let ms = class_copyMethodList(c, &n) { for j in 0..<Int(n) { print("  " + (c === cls ? "-" : "+") + NSStringFromSelector(method_getName(ms[j]))) }; free(ms) }
    }
}
["CBIndicatorBrightnessModule","PILController"].forEach(dump)

// Keyboard backlight IDs
if let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type {
    let c = cls.init()
    let ids = c.perform(NSSelectorFromString("copyKeyboardBacklightIDs"))?.takeRetainedValue()
    print("\nKeyboard backlight IDs:", ids ?? "nil")
}
