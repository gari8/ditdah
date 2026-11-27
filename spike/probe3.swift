import Foundation
_ = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW)
let c = (NSClassFromString("KeyboardBrightnessClient") as! NSObject.Type).init()
typealias BoolFn = @convention(c) (AnyObject, Selector, UInt64) -> Bool
typealias FloatFn = @convention(c) (AnyObject, Selector, UInt64) -> Float
func call<T>(_ s: String, _ t: T.Type) -> T { unsafeBitCast(c.method(for: NSSelectorFromString(s)), to: t) }
let ids = c.perform(NSSelectorFromString("copyKeyboardBacklightIDs"))!.takeRetainedValue() as! [NSNumber]
for id in ids.map({ $0.uint64Value }) {
    let b = call("isKeyboardBuiltIn:", BoolFn.self)(c, NSSelectorFromString("isKeyboardBuiltIn:"), id)
    let br = call("brightnessForKeyboard:", FloatFn.self)(c, NSSelectorFromString("brightnessForKeyboard:"), id)
    let auto = call("isAutoBrightnessEnabledForKeyboard:", BoolFn.self)(c, NSSelectorFromString("isAutoBrightnessEnabledForKeyboard:"), id)
    print(String(format: "id=%llu (0x%llx) builtIn=%@ brightness=%.3f auto=%@", id, id, b ? "Y":"N", br, auto ? "Y":"N"))
}
