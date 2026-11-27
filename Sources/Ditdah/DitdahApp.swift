import AppKit
import DitdahCore
import SwiftUI

@main
struct DitdahApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() {
        // `Ditdah --snapshot out.png` renders the device (simulated, no hardware access) and exits.
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            Snapshot.render(to: URL(fileURLWithPath: args[i + 1]))
            exit(0)
        }
    }

    var body: some Scene {
        Window("Ditdah", id: "device") {
            DeviceView(model: delegate.model, onStash: delegate.stash.stash)
                .padding(24) // room for the window shadow around the case
                .background(WindowConfigurator { delegate.stash.window = $0 })
                .ignoresSafeArea()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = DeviceModel(driver: LogoDrivers.makeDefault(
        forceSimulated: CommandLine.arguments.contains("--simulate")
    ))
    lazy var stash = StashController(model: model)
    private var signalSources: [DispatchSourceSignal] = []
    private var keyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        installSignalHandlers()
        installSpaceKeyer()
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.model.shutdown() }
        }
        // `--send TEXT [--delay SECONDS]` sends on launch (demos and testing). Text matching a key presses that key.
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--send"), i + 1 < args.count {
            let text = args[i + 1]
            let delay = args.firstIndex(of: "--delay").flatMap { $0 + 1 < args.count ? Double(args[$0 + 1]) : nil } ?? 0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let model = self?.model else { return }
                if let key = model.keys.first(where: { $0.word == Morse.normalize(text) }) {
                    model.press(key)
                } else {
                    model.message = text
                    model.sendMessage()
                }
            }
        }
        // `--stash` starts tucked away at the screen edge.
        if args.contains("--stash") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.stash.stash() }
        }
    }

    /// Quit when the device is closed, but not when it's only tucked away (its window is hidden then).
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { !stash.isStashed }

    /// Clicking the Dock icon while tucked away brings the device back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if stash.isStashed { stash.unstash() }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.shutdown()
    }

    /// Never leave the logo dark: hand it back on Ctrl-C, kill, or logout too.
    private func installSignalHandlers() {
        for sig in [SIGINT, SIGTERM, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated { self?.model.shutdown() }
                exit(0)
            }
            source.resume()
            signalSources.append(source)
        }
    }

    /// Space bar is the straight key, unless a text field is being edited.
    private func installSpaceKeyer() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self, event.keyCode == 49,
                  event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty,
                  !self.model.isAddingKey,
                  !(event.window?.firstResponder is NSTextView) else { return event }
            if event.type == .keyDown {
                if !event.isARepeat { self.model.keyDown() }
            } else {
                self.model.keyUp()
            }
            return nil
        }
    }
}

/// Close and minimize, drawn on the case in the usual macOS colors. The window has a fixed size.
struct WindowButtons: View {
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            button(color: Color(hex: 0xFF5F57), edge: Color(hex: 0xE0443E), glyph: "xmark", label: "Close") {
                NSApp.keyWindow?.performClose(nil)
            }
            button(color: Color(hex: 0xFEBC2E), edge: Color(hex: 0xDEA123), glyph: "minus", label: "Minimize") {
                NSApp.keyWindow?.miniaturize(nil)
            }
        }
        .onHover { hovering = $0 }
    }

    private func button(color: Color, edge: Color, glyph: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle()
                .fill(color)
                .overlay(Circle().stroke(edge, lineWidth: 0.5))
                .overlay(
                    Image(systemName: glyph)
                        .font(.system(size: 7, weight: .heavy))
                        .foregroundStyle(Color.black.opacity(0.55))
                        .opacity(hovering ? 1 : 0)
                )
                .frame(width: 12, height: 12)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Drags the window from this area only (the rest of the case is full of controls).
struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }

    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

/// Makes the window itself invisible so only the aluminum case shows.
struct WindowConfigurator: NSViewRepresentable {
    var onWindow: (NSWindow) -> Void = { _ in }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            onWindow(window)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false // the case draws its own soft shadow
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = false
            for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                window.standardWindowButton(button)?.isHidden = true
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

@MainActor
enum Snapshot {
    static func render(to url: URL) {
        let model = DeviceModel(driver: SimulatedLogoDriver())
        let view = DeviceView(model: model).padding(24).background(Color(hex: 0xCFCFCB))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            FileHandle.standardError.write(Data("snapshot failed\n".utf8))
            return
        }
        try? data.write(to: url)
        print("wrote \(url.path)")
    }
}
