import SwiftUI

@MainActor
private final class SystemMonitorViewState: ObservableObject {
    @Published var showingSettings: Bool = false
}

/// Vista simple de monitoreo del sistema (CPU, RAM/Swap, SSD, temperatura y alertas).
struct SystemMonitorView: View {
    @ObservedObject var monitor: SystemMonitorManager
    @StateObject private var viewState = SystemMonitorViewState()

    var body: some View {
        VStack(spacing: 8) {
            headerBar

            if viewState.showingSettings {
                settingsGrid
            } else {
                metricsGrid
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Cabecera
    private var headerBar: some View {
        HStack(spacing: 8) {
            // Pill de temperatura y estado térmico
            HStack(spacing: 5) {
                Image(systemName: thermalIcon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(thermalColor)

                if let temp = monitor.temperatureCelsius {
                    Text(String(format: "%.0f°C", temp))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                }

                Text("· \(thermalLabel)")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(thermalColor)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))

            if monitor.hasActiveAlert {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                    Text(monitor.activeAlerts.map(\.title).sorted().first ?? "Exceso")
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.red)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(Capsule(style: .continuous).fill(Color.red.opacity(0.16)))
            }

            Spacer()

            // Botón rápido para silenciar/activar alertas
            Button {
                monitor.alertsEnabled.toggle()
            } label: {
                Image(systemName: monitor.alertsEnabled ? "bell.fill" : "bell.slash")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(monitor.alertsEnabled ? .white.opacity(0.85) : .white.opacity(0.4))
                    .frame(width: 24, height: 22)
                    .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help(monitor.alertsEnabled ? "Alertas activas (clic para pausar)" : "Alertas pausadas (clic para activar)")

            // Botón para configurar umbrales y sonido/notificaciones
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    viewState.showingSettings.toggle()
                }
            } label: {
                Image(systemName: viewState.showingSettings ? "xmark" : "slider.horizontal.3")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(viewState.showingSettings ? Color.accentColor : .white.opacity(0.8))
                    .frame(width: 24, height: 22)
                    .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help(viewState.showingSettings ? "Volver al monitor" : "Configurar alertas y umbrales")
        }
    }

    // MARK: - Tarjetas de Métricas
    private var metricsGrid: some View {
        HStack(spacing: 8) {
            // CPU
            MetricCard(
                title: "CPU",
                systemImage: "cpu",
                percent: monitor.cpuUsage,
                threshold: monitor.cpuThreshold,
                isAlerting: monitor.activeAlerts.contains(.cpu)
            ) {
                SparklineView(
                    values: monitor.cpuHistory,
                    tint: colorFor(percent: monitor.cpuUsage, threshold: monitor.cpuThreshold)
                )
                .frame(height: 18)
            }

            // RAM + Swap
            MetricCard(
                title: "RAM",
                systemImage: "memorychip",
                percent: monitor.ramUsagePercent,
                threshold: monitor.ramThreshold,
                isAlerting: monitor.activeAlerts.contains(.ram)
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%.1f / %.0f GB", monitor.ramUsedGB, monitor.ramTotalGB))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.78))
                    Text(swapText)
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }

            // SSD
            MetricCard(
                title: "SSD",
                systemImage: "internaldrive",
                percent: monitor.ssdUsagePercent,
                threshold: monitor.ssdThreshold,
                isAlerting: monitor.activeAlerts.contains(.ssd)
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%.0f / %.0f GB", monitor.ssdUsedGB, monitor.ssdTotalGB))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.78))
                    Text(String(format: "Libre: %.0f GB", max(0, monitor.ssdTotalGB - monitor.ssdUsedGB)))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
        }
    }

    // MARK: - Configuración de Alertas y Umbrales
    private var settingsGrid: some View {
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                ThresholdStepper(
                    label: "CPU",
                    value: $monitor.cpuThreshold,
                    unit: "%",
                    range: 50...98,
                    step: 5
                )
                ThresholdStepper(
                    label: "RAM",
                    value: $monitor.ramThreshold,
                    unit: "%",
                    range: 50...98,
                    step: 5
                )
                ThresholdStepper(
                    label: "SSD",
                    value: $monitor.ssdThreshold,
                    unit: "%",
                    range: 60...98,
                    step: 5
                )
                ThresholdStepper(
                    label: "Temp",
                    value: $monitor.tempThreshold,
                    unit: "°C",
                    range: 60...105,
                    step: 5
                )
            }

            HStack(spacing: 8) {
                AlertOptionPill(
                    title: "Sonido",
                    systemImage: monitor.soundAlertsEnabled ? "speaker.wave.2.fill" : "speaker.slash",
                    isOn: $monitor.soundAlertsEnabled
                )
                AlertOptionPill(
                    title: "Notificaciones",
                    systemImage: monitor.notificationsEnabled ? "app.badge.fill" : "app.badge",
                    isOn: $monitor.notificationsEnabled
                )

                Spacer()

                Button {
                    monitor.triggerTestAlert()
                } label: {
                    Label("Probar", systemImage: "bell.and.waves.left.and.right")
                        .font(.system(size: 10.5, weight: .semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule(style: .continuous).fill(Color.accentColor.opacity(0.25)))
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
    }

    private var swapText: String {
        if monitor.swapUsedGB >= 1.0 {
            return String(format: "Swap: %.1f GB", monitor.swapUsedGB)
        }
        let mb = monitor.swapUsedGB * 1024.0
        return String(format: "Swap: %.0f MB", mb)
    }

    private var thermalLabel: String {
        switch monitor.thermalState {
        case .nominal: return "Normal"
        case .fair: return "Templado"
        case .serious: return "Alto"
        case .critical: return "Crítico"
        @unknown default: return "Normal"
        }
    }

    private var thermalIcon: String {
        if monitor.activeAlerts.contains(.temperature) || monitor.thermalState == .serious || monitor.thermalState == .critical {
            return "thermometer.high"
        }
        return "thermometer.medium"
    }

    private var thermalColor: Color {
        if let temp = monitor.temperatureCelsius {
            if temp >= monitor.tempThreshold { return .red }
            if temp >= monitor.tempThreshold - 12 { return .orange }
            return .green
        }
        switch monitor.thermalState {
        case .nominal: return .green
        case .fair: return .yellow
        case .serious: return .orange
        case .critical: return .red
        @unknown default: return .green
        }
    }
}

private func colorFor(percent: Double, threshold: Double) -> Color {
    if percent >= threshold { return .red }
    if percent >= max(50, threshold - 15) { return .orange }
    return .green
}

private struct MetricCard<Footer: View>: View {
    let title: String
    let systemImage: String
    let percent: Double
    let threshold: Double
    let isAlerting: Bool
    @ViewBuilder let footer: () -> Footer

    private var tint: Color {
        colorFor(percent: percent, threshold: threshold)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Text(String(format: "%.0f%%", percent))
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(isAlerting ? .red : .white)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.1))
                    Capsule(style: .continuous)
                        .fill(tint.gradient)
                        .frame(width: max(4, geo.size.width * min(max(percent / 100.0, 0), 1)))
                        .animation(.easeOut(duration: 0.35), value: percent)
                }
            }
            .frame(height: 5)

            footer()
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(isAlerting ? 0.11 : 0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isAlerting ? Color.red.opacity(0.55) : Color.white.opacity(0.06), lineWidth: 1)
        )
    }
}

private struct SparklineView: View {
    let values: [Double]
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            let count = max(values.count, 2)
            let stepX = geo.size.width / CGFloat(count - 1)
            let height = geo.size.height

            Path { path in
                for (idx, val) in values.enumerated() {
                    let x = CGFloat(idx) * stepX
                    let normalized = min(max(val / 100.0, 0), 1)
                    let y = height - (CGFloat(normalized) * height)
                    if idx == 0 {
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                }
            }
            .stroke(tint.opacity(0.85), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
    }
}

private struct ThresholdStepper: View {
    let label: String
    @Binding var value: Double
    let unit: String
    let range: ClosedRange<Double>
    let step: Double

    var body: some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.65))

            HStack(spacing: 4) {
                Button {
                    value = max(range.lowerBound, value - step)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 9, weight: .bold))
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Color.white.opacity(0.1)))
                }
                .buttonStyle(.plain)

                Text("\(Int(value))\(unit)")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                    .frame(minWidth: 34)

                Button {
                    value = min(range.upperBound, value + step)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 9, weight: .bold))
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Color.white.opacity(0.1)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.06)))
    }
}

private struct AlertOptionPill: View {
    let title: String
    let systemImage: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill(isOn ? Color.white.opacity(0.16) : Color.white.opacity(0.05))
            )
            .foregroundStyle(isOn ? .white : .white.opacity(0.45))
        }
        .buttonStyle(.plain)
    }
}
