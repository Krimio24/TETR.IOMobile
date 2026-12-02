import SwiftUI

struct VirtualKeySpec: Identifiable, Codable, Equatable {
    let id: String
    let label: String
    let gamepadName: String
    let gamepadButtonIndex: Int
    var xRatio: Double
    var yRatio: Double
    var visible: Bool

    static let defaults: [VirtualKeySpec] = [
        VirtualKeySpec(id: "left", label: "◀", gamepadName: "D-Pad Left", gamepadButtonIndex: 14, xRatio: 0.04, yRatio: 0.65, visible: true),
        VirtualKeySpec(id: "right", label: "▶", gamepadName: "D-Pad Right", gamepadButtonIndex: 15, xRatio: 0.18, yRatio: 0.65, visible: true),
        VirtualKeySpec(id: "down", label: "▼", gamepadName: "D-Pad Down", gamepadButtonIndex: 13, xRatio: 0.11, yRatio: 0.86, visible: true),
        VirtualKeySpec(id: "hard_drop", label: "⤓", gamepadName: "D-Pad Up", gamepadButtonIndex: 12, xRatio: 0.11, yRatio: 0.44, visible: true),
        VirtualKeySpec(id: "rot_ccw", label: "↺", gamepadName: "Xbox B", gamepadButtonIndex: 1, xRatio: 0.76, yRatio: 0.74, visible: true),
        VirtualKeySpec(id: "rot_cw", label: "↻", gamepadName: "Xbox A", gamepadButtonIndex: 0, xRatio: 0.89, yRatio: 0.68, visible: true),
        VirtualKeySpec(id: "hold", label: "HOLD", gamepadName: "Xbox LB", gamepadButtonIndex: 4, xRatio: 0.86, yRatio: 0.44, visible: true),
        VirtualKeySpec(id: "rot_180", label: "180°", gamepadName: "Xbox X", gamepadButtonIndex: 2, xRatio: 0.65, yRatio: 0.82, visible: false),
        VirtualKeySpec(id: "retry", label: "↻R", gamepadName: "Xbox Back", gamepadButtonIndex: 8, xRatio: 0.03, yRatio: 0.22, visible: false),
        VirtualKeySpec(id: "esc", label: "ESC", gamepadName: "Xbox Start", gamepadButtonIndex: 9, xRatio: 0.03, yRatio: 0.05, visible: true)
    ]
}

final class VirtualGamepadStore: ObservableObject {
    @Published var keys: [VirtualKeySpec]
    @Published var overlayEnabled: Bool {
        didSet { UserDefaults.standard.set(overlayEnabled, forKey: "overlay_enabled") }
    }
    @Published var buttonOpacity: Double {
        didSet { UserDefaults.standard.set(buttonOpacity, forKey: "button_opacity") }
    }
    @Published var buttonScale: Double {
        didSet { UserDefaults.standard.set(buttonScale, forKey: "button_scale") }
    }
    @Published var webZoom: Double {
        didSet { UserDefaults.standard.set(webZoom, forKey: "web_zoom") }
    }
    @Published var editMode: Bool = false

    private let keysStorageKey = "tetrio_virtual_360_v2"

    init() {
        self.overlayEnabled = UserDefaults.standard.object(forKey: "overlay_enabled") as? Bool ?? true
        self.buttonOpacity = UserDefaults.standard.object(forKey: "button_opacity") as? Double ?? 0.65
        self.buttonScale = UserDefaults.standard.object(forKey: "button_scale") as? Double ?? 1.0
        self.webZoom = UserDefaults.standard.object(forKey: "web_zoom") as? Double ?? 0.75

        if let data = UserDefaults.standard.data(forKey: keysStorageKey),
           let decoded = try? JSONDecoder().decode([VirtualKeySpec].self, from: data) {
            self.keys = decoded
        } else {
            self.keys = VirtualKeySpec.defaults
        }
    }

    func saveKeys() {
        if let encoded = try? JSONEncoder().encode(keys) {
            UserDefaults.standard.set(encoded, forKey: keysStorageKey)
        }
    }

    func resetDefaults() {
        keys = VirtualKeySpec.defaults
        saveKeys()
    }
}

struct VirtualGamepadView: View {
    @StateObject private var store = VirtualGamepadStore()
    @State private var showSettings = false

    var lastWebHapticStatus: String = "Esperando señal de la web..."
    let onButtonStateChanged: (_ isPressed: Bool, _ spec: VirtualKeySpec) -> Void
    var onTestVibration: (() -> Void)? = nil
    var onWebZoomChanged: ((_ zoom: Double) -> Void)? = nil

    var body: some View {
        GeometryReader { geo in
            let btnSize = CGFloat(46.0 * store.buttonScale)

            ZStack(alignment: .topTrailing) {
                if store.overlayEnabled {
                    ForEach($store.keys) { $spec in
                        if spec.visible {
                            VirtualKeyButton(
                                spec: $spec,
                                size: btnSize,
                                containerSize: geo.size,
                                opacity: store.editMode ? 0.92 : store.buttonOpacity,
                                editMode: store.editMode,
                                onButtonStateChanged: onButtonStateChanged,
                                onDragEnd: { store.saveKeys() }
                            )
                        }
                    }
                }

                Button {
                    showSettings.toggle()
                } label: {
                    Text("⚙")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 42, height: 42)
                        .background(Color.black.opacity(0.65))
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 1))
                }
                .padding(.top, 14)
                .padding(.trailing, 14)

                if showSettings {
                    settingsPanel
                        .frame(maxWidth: 300, maxHeight: geo.size.height * 0.85)
                        .position(x: geo.size.width / 2, y: geo.size.height / 2)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var settingsPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Controles Táctiles")
                    .font(.headline)
                    .foregroundColor(.white)

                Toggle("Mostrar botones", isOn: $store.overlayEnabled)
                    .foregroundColor(.white)

                Toggle("Modo edición (arrastrar)", isOn: $store.editMode)
                    .foregroundColor(.yellow)

                Text("Opacidad: \(Int(store.buttonOpacity * 100))%")
                    .font(.caption)
                    .foregroundColor(.gray)
                Slider(value: $store.buttonOpacity, in: 0.2...1.0)

                Text("Tamaño botones: \(Int(store.buttonScale * 100))%")
                    .font(.caption)
                    .foregroundColor(.gray)
                Slider(value: $store.buttonScale, in: 0.5...1.5)

                Text("Zoom web: \(Int(store.webZoom * 100))%")
                    .font(.caption)
                    .foregroundColor(.gray)
                Slider(value: $store.webZoom, in: 0.5...1.2)
                    .onChange(of: store.webZoom) { newVal in
                        onWebZoomChanged?(newVal)
                    }

                Divider().background(Color.gray)

                Text("Botones visibles")
                    .font(.subheadline.bold())
                    .foregroundColor(.white)

                ForEach($store.keys) { $spec in
                    Toggle("\(spec.label) (\(spec.gamepadName))", isOn: $spec.visible)
                        .foregroundColor(.white)
                        .onChange(of: spec.visible) { _ in
                            store.saveKeys()
                        }
                }

                Text("Señal web: \(lastWebHapticStatus)")
                    .font(.caption2)
                    .foregroundColor(.green)

                HStack {
                    Button("Probar vibración") {
                        onTestVibration?()
                    }
                    .buttonStyle(.bordered)

                    Spacer()
                }

                HStack {
                    Button("Restaurar") {
                        store.resetDefaults()
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    Button("Cerrar") {
                        showSettings = false
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.top, 6)
            }
            .padding(16)
        }
        .background(Color(red: 0.08, green: 0.1, blue: 0.14).opacity(0.95))
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.white.opacity(0.3), lineWidth: 1)
        )
    }
}

private struct VirtualKeyButton: View {
    @Binding var spec: VirtualKeySpec
    let size: CGFloat
    let containerSize: CGSize
    let opacity: Double
    let editMode: Bool
    var lastWebHapticStatus: String = "Esperando señal de la web..."
    let onButtonStateChanged: (_ isPressed: Bool, _ spec: VirtualKeySpec) -> Void
    var onTestVibration: (() -> Void)? = nil
    let onDragEnd: () -> Void

    @State private var isPressed = false
    @State private var dragStartRatio: CGPoint?

    var body: some View {
        let maxW = max(containerSize.width - size, 1)
        let maxH = max(containerSize.height - size, 1)
        let centerX = CGFloat(spec.xRatio) * maxW + size / 2
        let centerY = CGFloat(spec.yRatio) * maxH + size / 2

        Text(spec.label)
            .font(.system(size: spec.label.count > 2 ? 10 : 16, weight: .bold))
            .foregroundColor(.white)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(
                        isPressed
                        ? Color.blue.opacity(0.8)
                        : (editMode ? Color.orange.opacity(0.65) : Color(white: 0.12).opacity(0.6))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(editMode ? Color.yellow : Color.white.opacity(0.7), lineWidth: 1)
            )
            .opacity(opacity)
            .position(x: centerX, y: centerY)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if editMode {
                            if dragStartRatio == nil {
                                dragStartRatio = CGPoint(x: spec.xRatio, y: spec.yRatio)
                            }
                            if let start = dragStartRatio {
                                let nx = (start.x * maxW + value.translation.width) / maxW
                                let ny = (start.y * maxH + value.translation.height) / maxH
                                spec.xRatio = min(max(Double(nx), 0.0), 1.0)
                                spec.yRatio = min(max(Double(ny), 0.0), 1.0)
                            }
                        } else if !isPressed {
                            isPressed = true
                            onButtonStateChanged(true, spec)
                        }
                    }
                    .onEnded { _ in
                        if editMode {
                            dragStartRatio = nil
                            onDragEnd()
                        } else if isPressed {
                            isPressed = false
                            onButtonStateChanged(false, spec)
                        }
                    }
            )
    }
}
