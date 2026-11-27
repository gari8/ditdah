import Foundation
import ObjectiveC

let path = "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
guard dlopen(path, RTLD_NOW) != nil else { print("dlopen failed: \(String(cString: dlerror()))"); exit(1) }

// Find the loaded image name objc knows about
var ic: UInt32 = 0
let imgs = objc_copyImageNames(&ic)
var img: UnsafePointer<CChar>? = nil
for k in 0..<Int(ic) { let s = String(cString: imgs[k]); if s.contains("CoreBrightness") { print("image:", s); img = imgs[k] } }
guard let img else { print("CoreBrightness image not registered with objc"); exit(1) }
var count: UInt32 = 0
guard let names = objc_copyClassNamesForImage(img, &count) else { print("no classes"); exit(1) }
print("CoreBrightness classes: \(count)")
let pattern = try! NSRegularExpression(pattern: "logo|emblem|glow|lid|rear|apple|halo|keyboard|kbd|led|light", options: .caseInsensitive)
func match(_ s: String) -> Bool { pattern.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }

for i in 0..<Int(count) {
    let name = String(cString: names[i])
    guard let cls = objc_getClass(name) as? AnyClass else { continue }
    var mc: UInt32 = 0
    var hits: [String] = []
    for c in [cls, object_getClass(cls)!] {
        if let ms = class_copyMethodList(c, &mc) {
            for j in 0..<Int(mc) {
                let sel = NSStringFromSelector(method_getName(ms[j]))
                if match(sel) { hits.append((c === cls ? "-" : "+") + sel) }
            }
            free(ms)
        }
    }
    if match(name) || !hits.isEmpty {
        print("\n[\(name)]")
        hits.prefix(40).forEach { print("   \($0)") }
    }
}
