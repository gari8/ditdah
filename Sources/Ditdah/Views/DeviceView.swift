import SwiftUI

struct DeviceView: View {
    @Bindable var model: DeviceModel
    /// Tucks the device away to the edge of the built-in display (nil hides the button).
    var onStash: (() -> Void)?
    /// Cleared after sending or pressing a key, so the space bar goes back to being the straight key.
    @FocusState private var messageFocused: Bool
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    var body: some View {
        AluminumCase {
            VStack(spacing: 0) {
                header
                HStack(alignment: .center, spacing: 22) {
                    LCDView(model: model)
                    VStack(spacing: 6) {
                        KnobView(value: $model.wpm)
                        EngravedLabel("Speed · wpm")
                    }
                    .frame(width: 124)
                }

                HStack {
                    EngravedLabel("Keys")
                    Spacer()
                    PillButton(title: model.isEditing ? "Done" : "Edit", isOn: model.isEditing) {
                        model.isEditing.toggle()
                    }
                }
                .padding(.top, 22)
                .padding(.bottom, 10)

                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(model.keys) { key in
                        SignalKeyButton(
                            key: key,
                            isActive: model.activeKeyID == key.id,
                            isEditing: model.isEditing,
                            action: { messageFocused = false; model.press(key) },
                            onRemove: { withAnimation { model.remove(key) } }
                        )
                    }
                    if model.keys.count < SignalKey.maxCount {
                        AddKeyTile { model.isAddingKey = true }
                    }
                }

                messageRow.padding(.top, 22)
                keyerRow.padding(.top, 8)
            }
            .frame(width: 564)
        }
        .overlay {
            if model.isAddingKey {
                AddKeySheet(model: model)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: model.isAddingKey)
    }

    /// Top bar: window buttons, wordmark, and the only place that drags the window.
    private var header: some View {
        HStack(alignment: .center, spacing: 0) {
            WindowButtons()
            Text("ditdah")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .padding(.leading, 14)
            Spacer()
            Text("MORSE BEACON · DD-01")
                .font(.system(size: 10, weight: .medium))
                .tracking(2.5)
                .foregroundStyle(Palette.engrave)
            if let onStash {
                Button(action: onStash) {
                    Image(systemName: "arrow.right.to.line")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Palette.ink2)
                        .frame(width: 26, height: 20)
                        .background(Capsule().fill(Color.black.opacity(0.03)))
                        .overlay(Capsule().stroke(Color.black.opacity(0.2), lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.leading, 12)
                .help("Tuck away to the screen edge")
                .accessibilityLabel("Tuck away to the screen edge")
            }
        }
        .frame(height: 22)
        .padding(.bottom, 16)
        // Extend the drag area to the case's top and side edges.
        .background(WindowDragArea().padding(.horizontal, -28).padding(.top, -24).padding(.bottom, 4))
    }

    private var messageRow: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Slot {
                    TextField("", text: $model.message, prompt: Text("SHIP IT").foregroundStyle(Color(hex: 0x8F8F8A)))
                        .textFieldStyle(.plain)
                        .font(.lcd(16))
                        .foregroundStyle(Palette.ink)
                        .focused($messageFocused)
                        .onSubmit(send)
                        .onChange(of: model.message) { model.messageError = nil }
                        .accessibilityLabel("Message")
                    Button("SEND", action: send)
                        .buttonStyle(AccentButtonStyle())
                        .keyboardShortcut(.return, modifiers: .command)
                }
                Text(model.messageError ?? " ")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.error)
                    .padding(.leading, 16)
            }
            VStack(spacing: 7) {
                LoopSwitch(isOn: $model.isLooping, label: "Loop")
                EngravedLabel("Loop")
            }
            .padding(.top, 9)
            VStack(spacing: 7) {
                LoopSwitch(isOn: $model.isToneOn, label: "Tone")
                EngravedLabel("Tone")
            }
            .padding(.top, 9)
        }
    }

    private func send() {
        model.sendMessage()
        if model.messageError == nil { messageFocused = false }
    }

    private var keyerRow: some View {
        HStack(spacing: 16) {
            SpeakerGrille()
            TelegraphKey(isDown: model.isKeyDown, onDown: model.keyDown, onUp: model.keyUp)
            VStack(spacing: 7) {
                LED(isOn: model.isLit)
                EngravedLabel("Lid")
            }
        }
    }
}

struct AddKeySheet: View {
    @Bindable var model: DeviceModel
    @State private var symbol = SignalKey.pickerSymbols[0]
    @State private var word = ""
    @State private var error: String?
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 8)

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Palette.alu2.opacity(0.35)))
                .onTapGesture { model.isAddingKey = false }

            VStack(alignment: .leading, spacing: 0) {
                EngravedLabel("New key")
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(SignalKey.pickerSymbols, id: \.self) { name in
                        Button { symbol = name } label: {
                            Image(systemName: name)
                                .font(.system(size: 16, weight: .light))
                                .foregroundStyle(symbol == name ? Palette.accent : Palette.keyInk)
                        }
                        .buttonStyle(GadgetKeyStyle(height: 40, radius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.accent, lineWidth: symbol == name ? 2 : 0))
                        .accessibilityLabel(name)
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, 16)

                field("Word to send") {
                    TextField("", text: $word, prompt: Text("PIZZA").foregroundStyle(Color(hex: 0x8F8F8A)))
                        .font(.lcd(15))
                }
                Text(error ?? " ")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.error)
                    .padding(.top, 6)
                HStack {
                    Spacer()
                    PillButton(title: "Cancel") { model.isAddingKey = false }
                        .keyboardShortcut(.cancelAction)
                    Button("ADD KEY", action: add)
                        .buttonStyle(AccentButtonStyle())
                        .keyboardShortcut(.defaultAction)
                }
                .padding(.top, 8)
            }
            .padding(18)
            .frame(width: 440)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [Palette.alu1, Palette.alu2], startPoint: .top, endPoint: .bottom))
                    .overlay(BrushedTexture().clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(LinearGradient(colors: [.white, .black.opacity(0.15)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                    .shadow(color: .black.opacity(0.4), radius: 20, y: 14)
            )
            .onChange(of: word) { error = nil }
        }
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            EngravedLabel(title)
            Slot(height: 36) {
                content()
                    .textFieldStyle(.plain)
                    .foregroundStyle(Palette.ink)
            }
        }
    }

    private func add() {
        if let message = model.addKey(symbol: symbol, word: word) {
            error = message
        } else {
            model.isAddingKey = false
        }
    }
}
