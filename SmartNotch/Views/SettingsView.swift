import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: NotchViewModel

    var body: some View {
        Form {
            Section("Módulos de la Isla") {
                ForEach(NotchModuleID.allCases) { module in
                    Toggle(isOn: Binding(
                        get: { viewModel.isModuleEnabled(module) },
                        set: { viewModel.setModule(module, enabled: $0) }
                    )) {
                        Label(module.title, systemImage: module.systemImage)
                    }
                    .disabled(viewModel.enabledModules.count == 1 && viewModel.isModuleEnabled(module))
                }
            }

            Section("Pantalla y Posición") {
                Picker("Mostrar en", selection: $viewModel.screenDisplayMode) {
                    ForEach(ScreenDisplayMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
            }

            Section("Interacción") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Sensibilidad del hover")
                        Spacer()
                        Text("\(Int(viewModel.hoverDelay * 1000)) ms")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Slider(value: $viewModel.hoverDelay, in: 0.05...0.50, step: 0.05)
                }

                Toggle("Abrir al iniciar sesión", isOn: Binding(
                    get: { viewModel.launchAtLogin },
                    set: { viewModel.setLaunchAtLogin($0) }
                ))
            }

            Section {
                HStack {
                    Button(viewModel.isPinned ? "Desfijar Isla" : "Fijar Isla Abierta") {
                        viewModel.togglePin()
                    }
                    Spacer()
                    Button("Salir de SmartNotch", role: .destructive) {
                        NSApplication.shared.terminate(nil)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 400, height: 420)
    }
}
