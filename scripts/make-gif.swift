// Turns a clip of a screen recording into a looping GIF for the README.
// Usage: swift scripts/make-gif.swift <input.mov> <output.gif> [start=0] [seconds=6] [width=480] [fps=15]
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count >= 3 else {
    print("usage: make-gif.swift <input.mov> <output.gif> [start] [seconds] [width] [fps]")
    exit(1)
}
let input = URL(fileURLWithPath: args[1])
let output = URL(fileURLWithPath: args[2])
let start = args.count > 3 ? Double(args[3]) ?? 0 : 0
let seconds = args.count > 4 ? Double(args[4]) ?? 6 : 6
let width = args.count > 5 ? Double(args[5]) ?? 480 : 480
let fps = args.count > 6 ? Double(args[6]) ?? 15 : 15

let generator = AVAssetImageGenerator(asset: AVURLAsset(url: input))
generator.appliesPreferredTrackTransform = true
generator.maximumSize = CGSize(width: width, height: width * 4)
generator.requestedTimeToleranceBefore = .zero
generator.requestedTimeToleranceAfter = .zero

let frameCount = Int(seconds * fps)
guard let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.gif.identifier as CFString, frameCount, nil) else {
    print("can't write \(output.path)")
    exit(1)
}
CGImageDestinationSetProperties(destination, [
    kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0],
] as CFDictionary)
let frameProperties = [
    kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFUnclampedDelayTime: 1 / fps],
] as CFDictionary

for i in 0..<frameCount {
    let time = CMTime(seconds: start + Double(i) / fps, preferredTimescale: 600)
    guard let image = try? generator.copyCGImage(at: time, actualTime: nil) else { continue }
    CGImageDestinationAddImage(destination, image, frameProperties)
}
guard CGImageDestinationFinalize(destination) else {
    print("GIF encoding failed")
    exit(1)
}
let bytes = (try? FileManager.default.attributesOfItem(atPath: output.path)[.size] as? Int) ?? 0
print("wrote \(output.path): \(frameCount) frames, \(bytes / 1024) KB")
