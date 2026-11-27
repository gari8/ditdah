import SwiftUI

// MARK: Aluminum case

struct AluminumCase<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        content
            .padding(.horizontal, 28)
            .padding(.top, 24)
            .padding(.bottom, 24)
            .background {
                ZStack {
                    shape.fill(LinearGradient(
                        stops: [
                            .init(color: Palette.alu1, location: 0),
                            .init(color: Palette.alu2, location: 0.55),
                            .init(color: Palette.alu3, location: 1),
                        ],
                        startPoint: .top, endPoint: .bottom
                    ))
                    .shadow(color: .black.opacity(0.28), radius: 4, y: 3)
                    .shadow(color: .black.opacity(0.3), radius: 14, y: 12)
                    BrushedTexture().clipShape(shape)
                    // Chamfer: bright top edge, darker bottom edge.
                    shape.strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.2), .black.opacity(0.22)],
                                       startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
                }
            }
    }
}

/// Vertical hairlines with random brightness, like bead-blasted, brushed aluminum.
struct BrushedTexture: View {
    var body: some View {
        Canvas(rendersAsynchronously: false) { context, size in
            var rng = SeededGenerator(state: 42)
            var x: CGFloat = 0
            while x < size.width {
                let width = CGFloat.random(in: 0.5...1.5, using: &rng)
                let light = Bool.random(using: &rng)
                let alpha = Double.random(in: 0...(light ? 0.10 : 0.045), using: &rng)
                context.fill(Path(CGRect(x: x, y: 0, width: width, height: size.height)),
                             with: .color(light ? .white.opacity(alpha) : .black.opacity(alpha)))
                x += width
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: LCD

struct LCDView: View {
    let model: DeviceModel
    private let visibleCharacters = 11

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                segment("TX", on: model.mode == .transmitting)
                segment("LOOP", on: model.isLooping)
                segment("KEY", on: model.mode == .keying)
                if model.isSimulated { segment("SIM", on: true) }
                Spacer()
                Text(String(format: "%02d WPM", Int(model.wpm)))
                Image(systemName: "applelogo")
                    .font(.system(size: 12))
                    .opacity(model.isLit ? 1 : 0.16)
            }
            .font(.lcd(11))
            .tracking(1)

            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    ForEach(0..<visibleCharacters, id: \.self) { _ in Text("8").tracking(4) }
                }
                .foregroundStyle(Palette.lcdInk.opacity(0.06))
                word
            }
            .font(.lcd(32))
            .padding(.top, 10)
            .padding(.bottom, 4)

            Text(model.codeLine)
                .font(.lcd(15))
                .tracking(1.5)
                .lineLimit(1)
                .frame(height: 18, alignment: .leading)

            Spacer(minLength: 2)
            WaveformView(edges: model.edges, isLit: model.isLit)
                .frame(height: 16)
        }
        .foregroundStyle(Palette.lcdInk)
        .padding(.horizontal, 14)
        .padding(.top, 11)
        .padding(.bottom, 8)
        .frame(height: 134)
        .background(
            LinearGradient(colors: [Palette.lcd1, Palette.lcd2], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .overlay {
            // Inner shadow from the bezel.
            RoundedRectangle(cornerRadius: 5)
                .stroke(Color.black.opacity(0.45), lineWidth: 3)
                .blur(radius: 3)
                .clipShape(RoundedRectangle(cornerRadius: 5))
        }
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .padding(7)
        .background(RoundedRectangle(cornerRadius: 10).fill(Palette.bezel))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(LinearGradient(colors: [.black.opacity(0.5), .white.opacity(0.7)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Display")
        .accessibilityValue(model.displayText)
    }

    private func segment(_ text: String, on: Bool) -> some View {
        Text(text).opacity(on ? 1 : 0.16)
    }

    /// Shows up to 11 characters, scrolling so the one being sent stays visible.
    private var word: some View {
        let characters = Array(model.displayText)
        let start = max(0, min((model.highlightIndex ?? 0) - (visibleCharacters - 1), characters.count - visibleCharacters))
        let window = characters.indices.dropFirst(start).prefix(visibleCharacters)
        return HStack(spacing: 0) {
            ForEach(Array(window), id: \.self) { index in
                let isOn = index == model.highlightIndex
                Text(String(characters[index]))
                    .foregroundStyle(isOn ? Palette.lcd1 : Palette.lcdInk)
                    .background(isOn ? Palette.lcdInk : .clear)
                    .tracking(4)
            }
        }
    }
}

/// Square wave of the last few seconds, scrolling right to left.
struct WaveformView: View {
    var edges: [WaveEdge]
    var isLit: Bool
    private let window: TimeInterval = 3

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: edges.isEmpty)) { timeline in
            Canvas { context, size in
                let now = ProcessInfo.processInfo.systemUptime
                let start = now - window
                let high: CGFloat = 2, low = size.height - 2
                func x(_ t: TimeInterval) -> CGFloat { CGFloat((t - start) / window) * size.width }

                var level = edges.last(where: { $0.time <= start })?.isOn ?? false
                var path = Path()
                path.move(to: CGPoint(x: 0, y: level ? high : low))
                for edge in edges where edge.time > start {
                    let ex = x(edge.time)
                    path.addLine(to: CGPoint(x: ex, y: level ? high : low))
                    level = edge.isOn
                    path.addLine(to: CGPoint(x: ex, y: level ? high : low))
                }
                path.addLine(to: CGPoint(x: size.width, y: level ? high : low))
                context.stroke(path, with: .color(Palette.lcdInk), lineWidth: 1.4)
                _ = timeline.date
            }
        }
    }
}
