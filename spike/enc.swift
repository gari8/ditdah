import Foundation
import ObjectiveC
_ = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW)
let cls: AnyClass = NSClassFromString("KeyboardBrightnessClient")!
for s in ["setBrightness:fadeSpeed:commit:forKeyboard:","setBrightness:forKeyboard:","enableAutoBrightness:forKeyboard:","suspendIdleDimming:forKeyboard:","brightnessForKeyboard:","isAutoBrightnessEnabledForKeyboard:"] {
  let m = class_getInstanceMethod(cls, NSSelectorFromString(s))!
  print(s, String(cString: method_getTypeEncoding(m)!))
}
