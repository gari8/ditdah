import Foundation
_ = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)
let c = (NSClassFromString("BrightnessSystemClient") as! NSObject.Type).init()
for k in ["LEBacklightMode","LEPWMState","LEPWMBrightnessNitsMapping","LEPWMFactorFadeDuration"] {
  let v = c.perform(NSSelectorFromString("copyPropertyForKey:"), with: k)?.takeRetainedValue()
  print(k, "=", v.map { "\($0)" } ?? "nil")
}
