import AppKit
import SwiftUI

/// Tucks the device away to the edge of the built-in (PROLED) display, leaving a small
/// aluminum tab that keeps showing the lid LED. Click the tab to bring the device back.
///
/// The tab is a separate floating panel, so the main window keeps its size and position.
@MainActor
@Observable
final class StashController {
    enum Edge { case left, right }

    private(set) var isStashed = false
    private(set) var edge: Edge = .right

    @ObservationIgnored weak var window: NSWindow?
    @ObservationIgnored private var panel: NSPanel?
    @ObservationIgnored private let model: DeviceModel

    static let tabSize = CGSize(width: 34, height: 132)
    /// Room for the tab's shadow on the three sides away from the screen edge.
    static let shadowPad: CGFloat = 14

    init(model: DeviceModel) { self.model = model }

    func stash() {
        guard !isStashed, let window else { return }
        let screen = Self.builtInScreen ?? window.screen ?? NSScreen.main
        guard let screen else { return }
        edge = Self.freeEdge(of: screen)
        let visible = screen.visibleFrame
        isStashed = true
        model.isEditing = false
        model.isAddingKey = false

        // The device slides into the edge where its tab will appear, fading as it goes.
        let start = window.frame
        let tab = tabFrame(in: visible, centeredOn: start.midY)
        let docked = frameBeside(tab: tab, windowSize: start.size, in: visible)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.24
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            window.animator().alphaValue = 0
            window.animator().setFrame(docked.offsetBy(dx: towardEdge(80), dy: 0), display: false)
        } completionHandler: {
            MainActor.assumeIsolated {
                window.orderOut(nil)
                window.alphaValue = 1
                self.showTab(at: tab)
            }
        }
    }

    func unstash() {
        guard isStashed, let window else { return }
        isStashed = false
        let screen = Self.builtInScreen ?? window.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? window.frame
        // Pull the device out right next to the tab, wherever the tab is.
        let tab = panel?.frame ?? tabFrame(in: visible, centeredOn: window.frame.midY)
        let end = frameBeside(tab: tab, windowSize: window.frame.size, in: visible)

        if let panel {
            let hidden = offscreenFrame(for: panel.frame)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeIn)
                panel.animator().setFrame(hidden, display: true)
            } completionHandler: {
                MainActor.assumeIsolated {
                    panel.orderOut(nil)
                    self.panel = nil
                }
            }
        }

        window.setFrame(end.offsetBy(dx: towardEdge(80), dy: 0), display: false)
        window.alphaValue = 0
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.26
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            window.animator().alphaValue = 1
            window.animator().setFrame(end, display: true)
        }
    }

    // MARK: Geometry

    private func towardEdge(_ distance: CGFloat) -> CGFloat { edge == .right ? distance : -distance }

    /// Tab panel frame flush with the screen edge, level with `centerY`, inside the usable area.
    private func tabFrame(in visible: NSRect, centeredOn centerY: CGFloat) -> NSRect {
        let pad = Self.shadowPad
        let size = CGSize(width: Self.tabSize.width + pad, height: Self.tabSize.height + pad * 2)
        let y = min(max(centerY - size.height / 2, visible.minY), visible.maxY - size.height)
        let x = edge == .right ? visible.maxX - size.width : visible.minX
        return NSRect(origin: CGPoint(x: x, y: y), size: size)
    }

    /// Device window placed with its case just beside the tab, vertically centered on it.
    private func frameBeside(tab: NSRect, windowSize: CGSize, in visible: NSRect) -> NSRect {
        let casePad: CGFloat = 24 // transparent margin around the case (DitdahApp)
        let gap: CGFloat = 6
        let x = edge == .right
            ? tab.minX + Self.shadowPad - gap + casePad - windowSize.width
            : tab.maxX - Self.shadowPad + gap - casePad
        let slack = casePad // the shadow margin may hang past the usable area
        let y = min(max(tab.midY - windowSize.height / 2, visible.minY - slack), visible.maxY + slack - windowSize.height)
        return NSRect(origin: CGPoint(x: x, y: y), size: windowSize)
    }

    // MARK: Tab panel

    private func showTab(at final: NSRect) {
        let panel = NSPanel(contentRect: final, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView:
            StashTabView(model: model, edge: edge, onOpen: { [weak self] in self?.unstash() })
        )
        panel.setFrame(offscreenFrame(for: final), display: false)
        panel.orderFrontRegardless()
        self.panel = panel

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(final, display: true)
        }
    }

    private func offscreenFrame(for frame: NSRect) -> NSRect {
        frame.offsetBy(dx: edge == .right ? frame.width : -frame.width, dy: 0)
    }

    // MARK: Screens

    /// The MacBook's own display. Nil in clamshell mode.
    static var builtInScreen: NSScreen? {
        NSScreen.screens.first { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return false }
            return CGDisplayIsBuiltin(id) != 0
        }
    }

    /// Right edge unless another display sits against it, so the tab never peeks onto a neighbor.
    static func freeEdge(of screen: NSScreen) -> Edge {
        let frame = screen.frame
        let neighbors = NSScreen.screens.filter { $0 != screen }.map(\.frame).filter {
            $0.maxY > frame.minY && $0.minY < frame.maxY // overlaps vertically
        }
        if !neighbors.contains(where: { abs($0.minX - frame.maxX) < 2 }) { return .right }
        if !neighbors.contains(where: { abs($0.maxX - frame.minX) < 2 }) { return .left }
        return .right
    }
}

/// The tab left at the screen edge: aluminum, a grip, the lid LED, and a chevron to pull it back out.
struct StashTabView: View {
    let model: DeviceModel
    let edge: StashController.Edge
    var onOpen: () -> Void
    @State private var hovering = false

    var body: some View {
        let size = StashController.tabSize
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: edge == .right ? 12 : 0,
            bottomLeadingRadius: edge == .right ? 12 : 0,
            bottomTrailingRadius: edge == .left ? 12 : 0,
            topTrailingRadius: edge == .left ? 12 : 0,
            style: .continuous
        )
        Button(action: onOpen) {
            VStack(spacing: 12) {
                Image(systemName: edge == .right ? "chevron.left" : "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(hovering ? Palette.orange : Palette.ink2)
                VStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { _ in
                        Capsule().fill(Color.black.opacity(0.22)).frame(width: 12, height: 1.5)
                            .overlay(Capsule().fill(Color.white.opacity(0.7)).frame(height: 0.5).offset(y: 1))
                    }
                }
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(model.isLit ? Palette.orange : Palette.engrave.opacity(0.6))
                LED(isOn: model.isLit)
            }
            .frame(width: size.width, height: size.height)
            .background {
                ZStack {
                    shape.fill(LinearGradient(colors: [Palette.alu1, Palette.alu2, Palette.alu3], startPoint: .top, endPoint: .bottom))
                        .shadow(color: .black.opacity(0.3), radius: 6, x: edge == .right ? -2 : 2, y: 3)
                    BrushedTexture().clipShape(shape)
                    shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.95), .black.opacity(0.2)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Show Ditdah")
        .accessibilityLabel("Show Ditdah")
        .padding(.vertical, StashController.shadowPad)
        .padding(edge == .right ? .leading : .trailing, StashController.shadowPad)
    }
}
