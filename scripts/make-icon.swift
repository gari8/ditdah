// Renders Resources/AppIcon.icns: a brushed aluminum tile with the DD-01's LCD and knob.
// Usage: swift scripts/make-icon.swift   (run from the repo root; needs iconutil)
import AppKit
import SwiftUI

func hex(_ v: UInt32, _ o: Double = 1) -> Color {
    Color(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255, opacity: o)
}

struct Icon: View {
    var body: some View {
        // macOS icon grid: 1024 canvas, 824 body, ~185 corner radius.
        let tile = RoundedRectangle(cornerRadius: 185, style: .continuous)
        ZStack {
            tile
                .fill(LinearGradient(colors: [hex(0xF0F0ED), hex(0xD4D4D0), hex(0xB5B5B0)], startPoint: .top, endPoint: .bottom))
                .overlay(
                    Canvas { ctx, size in
                        var x: CGFloat = 0, seed: UInt64 = 7
                        while x < size.width {
                            seed = seed &* 6364136223846793005 &+ 1442695040888963407
                            let r = Double(seed >> 33) / Double(1 << 31)
                            ctx.fill(Path(CGRect(x: x, y: 0, width: 2, height: size.height)),
                                     with: .color(r > 0.5 ? .white.opacity((r - 0.5) * 0.22) : .black.opacity(r * 0.06)))
                            x += 2
                        }
                    }
                    .clipShape(tile)
                )
                .overlay(tile.strokeBorder(LinearGradient(colors: [.white, .black.opacity(0.25)], startPoint: .top, endPoint: .bottom), lineWidth: 6))
                .shadow(color: .black.opacity(0.35), radius: 24, y: 18)
                .frame(width: 824, height: 824)

            VStack(spacing: 70) {
                // LCD window with "dit dah"
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(hex(0x1C1C1B))
                    .frame(width: 620, height: 250)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(LinearGradient(colors: [hex(0xB4BCA2), hex(0x9CA589)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .padding(22)
                            .overlay(
                                HStack(spacing: 56) { // "dit dah"
                                    Circle().frame(width: 66, height: 66)
                                    Capsule().frame(width: 230, height: 66)
                                }
                                .foregroundStyle(hex(0x1F2419))
                            )
                    )
                HStack(spacing: 110) {
                    // Knob
                    ZStack {
                        Circle().fill(hex(0x2E2D2B)).frame(width: 236, height: 236)
                        Circle()
                            .fill(AngularGradient(colors: [hex(0xF7F7F5), hex(0xC0C0BB), hex(0xF1F1EE), hex(0xB5B5B0), hex(0xF7F7F5), hex(0xC4C4BF), hex(0xF7F7F5)], center: .center, angle: .degrees(210)))
                            .frame(width: 200, height: 200)
                        Circle().fill(hex(0xE2591B)).frame(width: 28, height: 28).offset(y: -70).rotationEffect(.degrees(40))
                    }
                    .shadow(color: .black.opacity(0.4), radius: 14, y: 12)
                    // LED + grille
                    VStack(spacing: 34) {
                        Circle().fill(hex(0xE2591B)).frame(width: 54, height: 54)
                            .background(Circle().fill(hex(0xE2591B, 0.25)).frame(width: 90, height: 90))
                        Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                            ForEach(0..<3, id: \.self) { _ in
                                GridRow { ForEach(0..<3, id: \.self) { _ in Circle().fill(hex(0x2A2A28)).frame(width: 22, height: 22) } }
                            }
                        }
                    }
                }
            }
        }
        .frame(width: 1024, height: 1024)
    }
}

@MainActor func render() throws {
    let iconset = URL(fileURLWithPath: "build/AppIcon.iconset")
    try? FileManager.default.removeItem(at: iconset)
    try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
    let renderer = ImageRenderer(content: Icon())
    for base in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            renderer.scale = CGFloat(base * scale) / 1024
            guard let image = renderer.cgImage else { throw NSError(domain: "icon", code: 1) }
            let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
                .write(to: iconset.appendingPathComponent(name))
        }
    }
    try FileManager.default.createDirectory(at: URL(fileURLWithPath: "Resources"), withIntermediateDirectories: true)
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    task.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
    try task.run()
    task.waitUntilExit()
    print(task.terminationStatus == 0 ? "wrote Resources/AppIcon.icns" : "iconutil failed")
}

try MainActor.assumeIsolated { try render() }
