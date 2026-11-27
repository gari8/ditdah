import SwiftUI

// MARK: Knob

/// Machined aluminum knob. Turn it by dragging around it (the dot follows the pointer),
/// with the scroll wheel or trackpad while hovering, or with the arrow keys when focused.
/// The highlight stays put while the indicator dot turns, like light on a real knob.
struct KnobView: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 5...25

    /// Unrounded position while turning, so the dot moves smoothly and the value snaps to whole WPM.
    @State private var raw: Double?
    @State private var lastPointerAngle: Double?
    @State private var hovering = false
    @State private var scrollMonitor: Any?
    @State private var scrollRemainder: Double = 0

    private let size: CGFloat = 124
    private var span: Double { range.upperBound - range.lowerBound }

    private var angle: Double {
        -135 + ((raw ?? value) - range.lowerBound) / span * 270
    }

    var body: some View {
        ZStack {
            ticks.frame(width: 124, height: 124)
            ZStack {
                Circle().fill(Palette.keySkirt).frame(width: 104, height: 104)
                Circle().fill(Palette.keyTop).frame(width: 102, height: 102)
                Circle()
                    .fill(AngularGradient(
                        colors: [
                            Color(hex: 0xF7F7F5), Color(hex: 0xC9C9C4), Color(hex: 0xF1F1EE), Color(hex: 0xBDBDB8),
                            Color(hex: 0xF7F7F5), Color(hex: 0xC9C9C4), Color(hex: 0xEFEFEC), Color(hex: 0xC2C2BD),
                            Color(hex: 0xF7F7F5),
                        ],
                        center: .center, angle: .degrees(210)
                    ))
                    .overlay(Circle().stroke(Color(hex: 0x8E8E89), lineWidth: 1))
                    .overlay(Circle().stroke(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .center), lineWidth: 1).padding(1))
                    .frame(width: 92, height: 92)
                Circle()
                    .fill(Palette.orange)
                    .frame(width: 7, height: 7)
                    .offset(y: -36)
                    .rotationEffect(.degrees(angle))
            }
            .shadow(color: .black.opacity(0.45), radius: 7, y: 6)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { turn(to: $0.location) }
                .onEnded { _ in
                    lastPointerAngle = nil
                    raw = nil
                }
        )
        .onHover { hovering = $0 }
        .onAppear(perform: installScrollMonitor)
        .onDisappear {
            if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
            scrollMonitor = nil
        }
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.upArrow) { set(value + 1); return .handled }
        .onKeyPress(.rightArrow) { set(value + 1); return .handled }
        .onKeyPress(.downArrow) { set(value - 1); return .handled }
        .onKeyPress(.leftArrow) { set(value - 1); return .handled }
        .accessibilityElement()
        .accessibilityLabel("Speed")
        .accessibilityValue("\(Int(value)) words per minute")
        .accessibilityAdjustableAction { direction in
            set(value + (direction == .increment ? 1 : -1))
        }
    }

    private func set(_ newValue: Double) {
        value = min(range.upperBound, max(range.lowerBound, newValue.rounded()))
    }

    /// Rotates by however far the pointer has travelled around the center since the last event.
    private func turn(to location: CGPoint) {
        let dx = location.x - size / 2, dy = location.y - size / 2
        guard hypot(dx, dy) > 10 else { return } // too close to the center to read an angle
        let pointer = atan2(dx, -dy) * 180 / .pi  // 0° at 12 o'clock, clockwise positive
        defer { lastPointerAngle = pointer }
        guard let last = lastPointerAngle else { return }
        var delta = pointer - last
        if delta > 180 { delta -= 360 }
        if delta < -180 { delta += 360 }
        let next = min(range.upperBound, max(range.lowerBound, (raw ?? value) + delta / 270 * span))
        raw = next
        if next.rounded() != value { value = next.rounded() }
    }

    /// Scroll wheel: one notch per WPM. Trackpad: about 12 points of scrolling per WPM.
    private func installScrollMonitor() {
        guard scrollMonitor == nil else { return }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard hovering else { return event }
            if event.hasPreciseScrollingDeltas {
                scrollRemainder += event.scrollingDeltaY / 12
                let steps = scrollRemainder.rounded(.towardZero)
                scrollRemainder -= steps
                if steps != 0 { set(value + steps) }
            } else if event.scrollingDeltaY != 0 {
                set(value + (event.scrollingDeltaY > 0 ? 1 : -1))
            }
            return nil
        }
    }

    private var ticks: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            for step in 0...20 {
                let major = step % 5 == 0
                let path = Self.tickPath(step: step, center: center, inner: major ? 53 : 56, outer: 61)
                let color: Color = major ? Palette.ink2 : Color(hex: 0x9A9A95)
                let style = StrokeStyle(lineWidth: major ? 1.4 : 0.8, lineCap: .round)
                context.stroke(path, with: .color(color), style: style)
            }
        }
    }

    /// Split out (with explicit CGFloat math) so older Swift compilers type-check it quickly.
    private static func tickPath(step: Int, center: CGPoint, inner: CGFloat, outer: CGFloat) -> Path {
        let degrees: CGFloat = -135 + CGFloat(step) / 20 * 270
        let radians: CGFloat = degrees * .pi / 180
        let dx: CGFloat = sin(radians)
        let dy: CGFloat = cos(radians)
        var path = Path()
        path.move(to: CGPoint(x: center.x + inner * dx, y: center.y - inner * dy))
        path.addLine(to: CGPoint(x: center.x + outer * dx, y: center.y - outer * dy))
        return path
    }
}

// MARK: Keys

struct GadgetKeyStyle: ButtonStyle {
    var isActive = false
    var height: CGFloat = 74
    var radius: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed || isActive
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        configuration.label
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(shape.fill(LinearGradient(colors: [Palette.keyTop, Palette.key], startPoint: .top, endPoint: .bottom)))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.14), .clear], startPoint: .top, endPoint: .center), lineWidth: 1))
            .overlay(shape.stroke(Color.black.opacity(0.55), lineWidth: 1))
            .offset(y: down ? 2 : 0)
            .background(shape.fill(Palette.keySkirt).offset(y: down ? 3 : 3))
            .shadow(color: .black.opacity(0.38), radius: down ? 2 : 4, y: down ? 2 : 5)
            .contentShape(shape)
            .animation(.easeOut(duration: 0.05), value: down)
    }
}

struct SignalKeyButton: View {
    let key: SignalKey
    let isActive: Bool
    let isEditing: Bool
    var action: () -> Void
    var onRemove: () -> Void
    @State private var jiggle = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: key.symbol)
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(isActive ? Palette.accent : Palette.keyInk)
                Text(key.word)
                    .font(.engraved)
                    .tracking(1.6)
                    .foregroundStyle(Palette.keyLabel)
                    .lineLimit(1)
            }
        }
        .buttonStyle(GadgetKeyStyle(isActive: isActive))
        .overlay(alignment: .topTrailing) {
            if isActive {
                Circle().fill(Palette.orange).frame(width: 5, height: 5).padding(9).offset(y: 2)
            }
        }
        .overlay(alignment: .topTrailing) {
            if isEditing {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Palette.orange))
                        .shadow(color: .black.opacity(0.4), radius: 1, y: 1)
                }
                .buttonStyle(.plain)
                .offset(x: 6, y: -6)
                .accessibilityLabel("Remove \(key.word)")
            }
        }
        .rotationEffect(.degrees(isEditing ? (jiggle ? 1 : -1) : 0))
        .animation(isEditing ? .easeInOut(duration: 0.13).repeatForever(autoreverses: true) : .default, value: jiggle)
        .onChange(of: isEditing) { _, editing in jiggle = editing }
        .accessibilityLabel("Send \(key.word)")
    }
}

struct AddKeyTile: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: "plus").font(.system(size: 20, weight: .light)).foregroundStyle(Palette.ink2)
                EngravedLabel("Add key")
            }
            .frame(maxWidth: .infinity)
            .frame(height: 74)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.black.opacity(0.18), lineWidth: 1)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.025)))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: Small parts

struct PillButton: View {
    var title: String
    var isOn = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title.uppercased())
                .font(.engraved)
                .tracking(2)
                .foregroundStyle(isOn ? Palette.keyInk : Palette.ink2)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(isOn ? Palette.key : .clear))
                .overlay(Capsule().stroke(Color.black.opacity(isOn ? 0 : 0.2), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct AccentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 9.5, weight: .semibold))
            .tracking(2)
            .foregroundStyle(Palette.accentInk)
            .padding(.horizontal, 16)
            .frame(height: 30)
            .background(Capsule().fill(LinearGradient(colors: [Color(hex: 0xF1C63A), Palette.accent], startPoint: .top, endPoint: .bottom)))
            .overlay(Capsule().stroke(Color.black.opacity(0.25), lineWidth: 1))
            .offset(y: configuration.isPressed ? 1 : 0)
            .background(Capsule().fill(Palette.accentDeep).offset(y: 2))
            .contentShape(Capsule())
    }
}

/// Recessed slot for text, like a label window on a cassette deck.
struct Slot<Content: View>: View {
    var height: CGFloat = 42
    @ViewBuilder var content: Content
    var body: some View {
        HStack(spacing: 8) { content }
            .padding(.leading, 16)
            .padding(.trailing, 6)
            .frame(height: height)
            .background(Capsule().fill(LinearGradient(colors: [Palette.slotTop, Palette.slotBottom], startPoint: .top, endPoint: .bottom)))
            .overlay(Capsule().stroke(LinearGradient(colors: [.black.opacity(0.3), .white.opacity(0.8)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}

/// Slide switch with a brushed thumb and an orange "on" dot (Loop, Tone).
struct LoopSwitch: View {
    @Binding var isOn: Bool
    var label = "Loop"
    var body: some View {
        Button { withAnimation(.easeOut(duration: 0.14)) { isOn.toggle() } } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(Color(hex: 0xC5C5C1))
                    .overlay(Capsule().stroke(LinearGradient(colors: [.black.opacity(0.35), .white.opacity(0.8)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                    .overlay(alignment: .leading) {
                        Circle().fill(Palette.orange).frame(width: 6, height: 6).padding(.leading, 9).opacity(isOn ? 1 : 0)
                    }
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: 0xE4E4E0), Color(hex: 0xBDBDB8)], startPoint: .top, endPoint: .bottom))
                    .overlay(BrushedTexture().clipShape(Capsule()))
                    .frame(width: 30, height: 18)
                    .shadow(color: .black.opacity(0.45), radius: 1, y: 1)
                    .padding(3)
            }
            .frame(width: 64, height: 24)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

struct SpeakerGrille: View {
    var body: some View {
        Grid(horizontalSpacing: 5, verticalSpacing: 5) {
            ForEach(0..<3, id: \.self) { _ in
                GridRow {
                    ForEach(0..<6, id: \.self) { _ in
                        Circle()
                            .fill(Color(hex: 0x2A2A28))
                            .overlay(Circle().stroke(.white.opacity(0.6), lineWidth: 0.5).offset(y: 0.5).mask(Circle()))
                            .frame(width: 6, height: 6)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct LED: View {
    var isOn: Bool
    var body: some View {
        Circle()
            .fill(isOn ? Palette.orange : Palette.ledOff)
            .frame(width: 9, height: 9)
            .overlay(Circle().stroke(Color.black.opacity(0.35), lineWidth: 0.5))
            .background(Circle().fill(Palette.orange.opacity(isOn ? 0.25 : 0)).frame(width: 15, height: 15))
    }
}

/// The straight key: hold with the mouse, or hold the space bar anywhere in the window.
struct TelegraphKey: View {
    var isDown: Bool
    var onDown: () -> Void
    var onUp: () -> Void
    @State private var pressing = false

    var body: some View {
        Text("HOLD TO KEY · SPACE")
            .font(.engraved)
            .tracking(2.5)
            .foregroundStyle(isDown ? Palette.accent : Palette.keyLabel)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(Capsule().fill(LinearGradient(colors: [Palette.keyTop, Palette.key], startPoint: .top, endPoint: .bottom)))
            .overlay(Capsule().stroke(Color.black.opacity(0.55), lineWidth: 1))
            .offset(y: isDown ? 2 : 0)
            .background(Capsule().fill(Palette.keySkirt).offset(y: 3))
            .shadow(color: .black.opacity(0.38), radius: isDown ? 2 : 4, y: isDown ? 2 : 5)
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !pressing { pressing = true; onDown() }
                    }
                    .onEnded { _ in
                        pressing = false
                        onUp()
                    }
            )
            .accessibilityLabel("Telegraph key")
            .accessibilityHint("Hold to light the logo")
    }
}
