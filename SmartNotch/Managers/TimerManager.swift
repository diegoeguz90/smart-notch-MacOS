import AppKit
import Foundation

/// Temporizador rápido / modo enfoque integrado en la isla.
@MainActor
final class TimerManager: ObservableObject {
    @Published var totalSeconds: Int = 25 * 60
    @Published var remainingSeconds: Int = 25 * 60
    @Published var isRunning: Bool = false
    @Published var isFinished: Bool = false

    var onTimerCompleted: (() -> Void)?

    private var timer: Timer?

    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return 1.0 - (Double(remainingSeconds) / Double(totalSeconds))
    }

    var formattedRemaining: String {
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    func setPreset(minutes: Int) {
        stopTimer()
        isFinished = false
        totalSeconds = max(60, minutes * 60)
        remainingSeconds = totalSeconds
    }

    func toggleStartPause() {
        if isFinished {
            reset()
            start()
            return
        }
        if isRunning {
            pause()
        } else {
            start()
        }
    }

    func start() {
        guard remainingSeconds > 0 else { return }
        isFinished = false
        isRunning = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
    }

    func pause() {
        isRunning = false
        timer?.invalidate()
        timer = nil
    }

    func reset() {
        stopTimer()
        isFinished = false
        remainingSeconds = totalSeconds
    }

    private func stopTimer() {
        isRunning = false
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard isRunning else { return }
        if remainingSeconds > 1 {
            remainingSeconds -= 1
        } else {
            remainingSeconds = 0
            stopTimer()
            isFinished = true
            NSSound(named: NSSound.Name("Glass"))?.play()
            let mins = max(1, totalSeconds / 60)
            NotificationManager.shared.notify(
                title: "Temporizador finalizado",
                message: "El temporizador de \(mins) min ha terminado.",
                kind: .success
            )
            onTimerCompleted?()
        }
    }
}
