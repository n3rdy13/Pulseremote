import SwiftUI

struct XToysView: View {
    @EnvironmentObject var xtoys: XToysBridge
    @State private var showToken = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    StatusBar()
                    StopButton()
                }

                Section {
                    Toggle("Let XToys control the device", isOn: $xtoys.enabled)
                    LabeledContent("Connection") {
                        HStack(spacing: 6) {
                            Circle().fill(color).frame(width: 9, height: 9)
                            Text(stateText).multilineTextAlignment(.trailing)
                        }
                    }
                    LabeledContent("Device level", value: xtoys.lastLevel.map { $0 == 0 ? "Stopped" : "F\($0)" } ?? "—")
                } footer: {
                    Text(xtoys.stoppedByButton
                         ? "Stopped with the Stop button. Turn it back on to let XToys continue."
                         : "Keep this app open with the screen on. The device stops when you leave the app, press Stop, lose the connection, or after 30 minutes with no command.")
                }

                Section {
                    TextField("Address (webhook ID)", text: $xtoys.address)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .font(.body.monospaced())
                    HStack {
                        Group {
                            if showToken { TextField("Token", text: $xtoys.token) }
                            else { SecureField("Token", text: $xtoys.token) }
                        }
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .font(.body.monospaced())
                        Button { showToken.toggle() } label: { Image(systemName: showToken ? "eye.slash" : "eye") }
                            .buttonStyle(.borderless)
                    }
                    Button("Reconnect") { xtoys.connect() }
                        .disabled(!xtoys.enabled)
                } header: {
                    Text("Webhook toy")
                } footer: {
                    Text("In XToys: your profile › Custom Toys › + › Create a new webhook toy › Generate websocket info. Paste the address and token here. Give the toy a vibrate action that sends a 0–100 value.")
                }

                Section {
                    Stepper("XToys 100% = F\(xtoys.maxLevel)", value: $xtoys.maxLevel, in: 1...DeviceProtocol.confirmedMax)
                } footer: {
                    Text("XToys strength 1–100 is spread over F1 up to this level. Lower it to cap how strong XToys can go.")
                }

                Section("Last message from XToys") {
                    Text(xtoys.lastMessage)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            .navigationTitle("XToys")
        }
    }

    private var stateText: String {
        switch xtoys.state {
        case .off: return "Off"
        case .connecting: return "Connecting…"
        case .connected: return "Connected"
        case .failed(let reason): return reason
        }
    }

    private var color: Color {
        switch xtoys.state {
        case .off: return .gray
        case .connecting: return .orange
        case .connected: return .green
        case .failed: return .red
        }
    }
}
