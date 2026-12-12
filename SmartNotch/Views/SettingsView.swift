import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var notificationManager = NotificationManager.shared

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        return "v\(version)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Cabecera: Ícono + Título + Estado + Switch para fijar la isla
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(0.18))
                        .frame(width: 34, height: 34)
                    Image(systemName: "inset.filled.tophalf.rectangle")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("SmartNotch")
                        .font(.system(size: 13, weight: .semibold))
                    HStack(spacing: 5) {
                        Circle()
                            .fill(viewModel.isPinned ? Color.green : Color.secondary.opacity(0.6))
                            .frame(width: 6, height: 6)
                        Text(viewModel.isPinned ? "Isla fijada" : "Automático")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Toggle(
                    "Fijar Isla",
                    isOn: Binding(
                        get: { viewModel.isPinned },
                        set: { _ in viewModel.togglePin() }
                    )
                )
                .toggleStyle(.switch)
                .labelsHidden()
                .help("Fijar o desfijar la isla abierta (⌘⇧I)")
            }

            Divider()

            // Módulos de la Isla
            VStack(alignment: .leading, spacing: 8) {
                Text("Módulos de la Isla")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)

                ForEach(NotchModuleID.allCases) { module in
                    HStack(spacing: 8) {
                        Image(systemName: module.systemImage)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .frame(width: 16)
                        Text(module.title)
                            .font(.system(size: 12))
                        Spacer()
                        Toggle(
                            module.title,
                            isOn: Binding(
                                get: { viewModel.isModuleEnabled(module) },
                                set: { viewModel.setModule(module, enabled: $0) }
                            )
                        )
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                        .disabled(viewModel.enabledModules.count == 1 && viewModel.isModuleEnabled(module))
                    }
                }
            }

            Divider()

            // Pantalla, Hover e Inicio de sesión
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "display")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(width: 16)
                    Text("Mostrar en")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Picker("", selection: $viewModel.screenDisplayMode) {
                        ForEach(ScreenDisplayMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 155)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: "cursorarrow.motionlines")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .frame(width: 16)
                        Text("Sensibilidad del hover")
                            .font(.system(size: 12))
                        Spacer()
                        Text("\(Int(viewModel.hoverDelay * 1000)) ms")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $viewModel.hoverDelay, in: 0.05...0.50, step: 0.05)
                        .controlSize(.small)
                }

                HStack(spacing: 8) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(width: 16)
                    Text("Memoria portapapeles")
                        .font(.system(size: 12))
                    Spacer()
                    Stepper(
                        value: Binding(
                            get: { viewModel.clipboardManager.maxItems },
                            set: { viewModel.clipboardManager.maxItems = $0 }
                        ),
                        in: 1...50
                    ) {
                        Text("\(viewModel.clipboardManager.maxItems)")
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .frame(minWidth: 22, alignment: .trailing)
                    }
                    .controlSize(.small)
                }

                HStack(spacing: 8) {
                    Image(systemName: "power")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(width: 16)
                    Text("Abrir al iniciar sesión")
                        .font(.system(size: 12))
                    Spacer()
                    Toggle(
                        "Abrir al iniciar sesión",
                        isOn: Binding(
                            get: { viewModel.launchAtLogin },
                            set: { viewModel.setLaunchAtLogin($0) }
                        )
                    )
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
                }
            }

            Divider()

            // Notificaciones
            notificationsSection

            Divider()

            // Pie del popover
            HStack {
                Text(appVersion)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    Label("Salir", systemImage: "power.circle")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(width: 320)
    }

    private var notificationsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: notificationManager.isSystemNotificationsEnabled ? "bell.badge" : "bell.slash")
                    .font(.system(size: 12))
                    .foregroundStyle(notificationManager.isSystemNotificationsEnabled ? Color.accentColor : .secondary)
                    .frame(width: 16)
                Text("Notificaciones de macOS")
                    .font(.system(size: 12))

                Spacer()

                Button("Test") {
                    notificationManager.sendTestNotification()
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Toggle(
                    "Notificaciones de macOS",
                    isOn: $notificationManager.isSystemNotificationsEnabled
                )
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
            }

            if notificationManager.authorizationStatus == .denied {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                    Text("Permiso denegado en macOS.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Abrir Ajustes") {
                        notificationManager.openSystemNotificationSettings()
                    }
                    .buttonStyle(.link)
                    .font(.system(size: 10.5, weight: .medium))
                }
            }
        }
    }
}
