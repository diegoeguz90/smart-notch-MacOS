import SwiftUI

struct TimerView: View {
    @ObservedObject var timer: TimerManager

    private let presets = [5, 15, 25, 45]

    var body: some View {
        HStack(spacing: 16) {
            // Anillo de progreso + tiempo restante
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.12), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: timer.progress)
                    .stroke(
                        timer.isFinished ? Color.red : Color.orange,
                        style: StrokeStyle(lineWidth: 5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.25), value: timer.progress)

                VStack(spacing: 2) {
                    Text(timer.formattedRemaining)
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .foregroundStyle(timer.isFinished ? .red : .white)
                    Text(timer.isFinished ? "¡Listo!" : (timer.isRunning ? "Enfoque" : "Pausa"))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            .frame(width: 82, height: 82)

            // Presets y controles
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(presets, id: \.self) { mins in
                        let isSelected = timer.totalSeconds == mins * 60 && !timer.isRunning
                        Button("\(mins)m") {
                            timer.setPreset(minutes: mins)
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? Color.orange.opacity(0.3) : Color.white.opacity(0.08))
                        )
                        .foregroundStyle(isSelected ? Color.orange : .white.opacity(0.8))
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 10) {
                    Button {
                        timer.toggleStartPause()
                    } label: {
                        Label(
                            timer.isRunning ? "Pausar" : (timer.isFinished ? "Repetir" : "Iniciar"),
                            systemImage: timer.isRunning ? "pause.fill" : "play.fill"
                        )
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .continuous)
                                .fill(timer.isRunning ? Color.white.opacity(0.16) : Color.orange)
                        )
                        .foregroundStyle(timer.isRunning ? .white : .black)
                    }
                    .buttonStyle(.plain)

                    Button {
                        timer.reset()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 30, height: 28)
                            .background(Circle().fill(Color.white.opacity(0.1)))
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    .buttonStyle(.plain)
                    .help("Reiniciar temporizador")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
