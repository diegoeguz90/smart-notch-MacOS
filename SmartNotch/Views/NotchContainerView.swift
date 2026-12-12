import SwiftUI

/// Vista raíz de la Isla Dinámica: gestiona la transición colapsada ↔ expandida y los módulos.
struct NotchContainerView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var notificationManager = NotificationManager.shared
    let metrics: NotchMetrics

    private var currentSize: CGSize {
        if viewModel.isExpanded {
            return metrics.expandedSize
        } else {
            return metrics.collapsedContentSize(hasActiveWings: viewModel.hasActiveWings)
        }
    }

    private var topCornerRadius: CGFloat {
        if metrics.hasPhysicalNotch {
            return 0
        }
        return viewModel.isExpanded ? 24 : 16
    }

    private var bottomCornerRadius: CGFloat {
        viewModel.isExpanded ? 24 : 16
    }

    private var islandShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: topCornerRadius,
            bottomLeadingRadius: bottomCornerRadius,
            bottomTrailingRadius: bottomCornerRadius,
            topTrailingRadius: topCornerRadius,
            style: .continuous
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear

            VStack(spacing: 0) {
                if viewModel.isExpanded {
                    expandedContent
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                } else {
                    collapsedContent
                        .transition(.opacity)
                }
            }
            .frame(width: currentSize.width, height: currentSize.height, alignment: .top)
            .background(islandBackground)
            .clipShape(islandShape)
            .overlay {
                if viewModel.isExpanded || !metrics.hasPhysicalNotch {
                    islandShape
                        .strokeBorder(
                            viewModel.isDragTargeted
                                ? Color.accentColor.opacity(0.75)
                                : Color.white.opacity(viewModel.isExpanded ? 0.12 : 0.08),
                            lineWidth: viewModel.isDragTargeted ? 1.5 : 1
                        )
                }
            }
            .shadow(
                color: .black.opacity(viewModel.isExpanded ? 0.55 : (metrics.hasPhysicalNotch ? 0 : 0.35)),
                radius: viewModel.isExpanded ? 16 : 6,
                x: 0,
                y: viewModel.isExpanded ? 8 : 3
            )
            .padding(.top, viewModel.isExpanded ? (metrics.hasPhysicalNotch ? 0 : 6) : metrics.topOffset)
            .contentShape(islandShape)
            .onTapGesture {
                if !viewModel.isExpanded {
                    viewModel.togglePin()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .animation(.spring(response: 0.35, dampingFraction: 0.78), value: viewModel.isExpanded)
        .animation(.spring(response: 0.30, dampingFraction: 0.80), value: viewModel.hasActiveWings)
    }

    // MARK: - Fondo Seamless Black + Dark Glass
    @ViewBuilder
    private var islandBackground: some View {
        if viewModel.isExpanded {
            ZStack {
                Color.black.opacity(0.84)
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .opacity(0.45)
            }
        } else {
            Color.black
        }
    }

    // MARK: - Estado Colapsado
    private var collapsedContent: some View {
        HStack(spacing: 0) {
            if viewModel.hasActiveWings {
                // Ala izquierda
                leftWing
                    .frame(width: metrics.wingWidth, height: metrics.notchSize.height)

                // Espacio central del hardware notch
                Spacer()
                    .frame(width: metrics.notchSize.width)

                // Ala derecha
                rightWing
                    .frame(width: metrics.wingWidth, height: metrics.notchSize.height)
            } else {
                Spacer()
            }
        }
        .frame(height: metrics.notchSize.height)
    }

    @ViewBuilder
    private var leftWing: some View {
        if viewModel.isModuleEnabled(.music), viewModel.musicController.hasTrack {
            Group {
                if let art = viewModel.musicController.artwork {
                    Image(nsImage: art)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            .frame(width: 20, height: 20)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        } else if viewModel.isModuleEnabled(.shelf), !viewModel.shelfManager.items.isEmpty {
            HStack(spacing: 3) {
                Image(systemName: "tray.fill")
                    .font(.system(size: 10))
                Text("\(viewModel.shelfManager.items.count)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(.white.opacity(0.85))
        }
    }

    @ViewBuilder
    private var rightWing: some View {
        if viewModel.isModuleEnabled(.timer),
           viewModel.timerManager.isRunning || viewModel.timerManager.isFinished {
            Text(viewModel.timerManager.isFinished ? "00:00" : viewModel.timerManager.formattedRemaining)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(viewModel.timerManager.isFinished ? .red : .orange)
        } else if viewModel.isModuleEnabled(.music), viewModel.musicController.hasTrack {
            AudioEqualizerView(isPlaying: viewModel.musicController.isPlaying, barCount: 4)
                .frame(width: 18, height: 14)
        } else if viewModel.isModuleEnabled(.shelf), !viewModel.shelfManager.items.isEmpty {
            Circle()
                .fill(Color.accentColor)
                .frame(width: 6, height: 6)
        } else if viewModel.isModuleEnabled(.system), viewModel.systemMonitor.hasActiveAlert {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.red)
        }
    }

    // MARK: - Estado Expandido
    private var expandedContent: some View {
        VStack(spacing: 10) {
            // Barra superior: pestañas de módulos + botón de fijar
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    ForEach(viewModel.visibleModules) { module in
                        Button {
                            viewModel.selectModule(module)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: module.systemImage)
                                    .font(.system(size: 11, weight: .semibold))
                                Text(module.title)
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(viewModel.activeModule == module
                                          ? Color.white.opacity(0.16)
                                          : Color.clear)
                            )
                            .foregroundStyle(viewModel.activeModule == module ? .white : .white.opacity(0.55))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()

                Button {
                    viewModel.togglePin()
                } label: {
                    Image(systemName: viewModel.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(viewModel.isPinned ? Color.accentColor : Color.white.opacity(0.6))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .help(viewModel.isPinned ? "Desfijar isla (⌘⇧I)" : "Fijar isla abierta (⌘⇧I)")
            }
            .padding(.top, metrics.hasPhysicalNotch ? 10 : 12)
            .padding(.horizontal, 16)

            // Contenido del módulo activo
            Group {
                switch viewModel.activeModule {
                case .music:
                    MediaPlayerView(music: viewModel.musicController)
                case .shelf:
                    ShelfView(shelf: viewModel.shelfManager, isDragTargeted: viewModel.isDragTargeted)
                case .clipboard:
                    ClipboardView(clipboard: viewModel.clipboardManager)
                case .calendar:
                    CalendarView(calendar: viewModel.calendarManager)
                case .timer:
                    TimerView(timer: viewModel.timerManager)
                case .system:
                    SystemMonitorView(monitor: viewModel.systemMonitor)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay(alignment: .top) {
            if let toast = notificationManager.currentToast {
                ToastBannerView(item: toast) {
                    notificationManager.dismissToast()
                }
                .padding(.top, metrics.hasPhysicalNotch ? 8 : 10)
                .padding(.horizontal, 16)
            }
        }
    }
}

/// Visualizador de barras animadas para estado de reproducción.
struct AudioEqualizerView: View {
    let isPlaying: Bool
    var barCount: Int = 4

    var body: some View {
        TimelineView(.periodic(from: .now, by: isPlaying ? 0.22 : 60.0)) { context in
            let tick = Int(context.date.timeIntervalSinceReferenceDate / 0.22)
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<barCount, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(Color.green.gradient)
                        .frame(width: 2.5, height: barHeight(for: index, tick: tick))
                        .animation(.easeInOut(duration: 0.2), value: tick)
                }
            }
        }
    }

    private func barHeight(for index: Int, tick: Int) -> CGFloat {
        guard isPlaying else { return 3 }
        let highs: [CGFloat] = [13, 16, 9, 15, 11]
        let lows: [CGFloat] = [5, 7, 4, 6, 4]
        let isHigh = (tick + index).isMultiple(of: 2)
        return isHigh ? highs[index % highs.count] : lows[index % lows.count]
    }
}
