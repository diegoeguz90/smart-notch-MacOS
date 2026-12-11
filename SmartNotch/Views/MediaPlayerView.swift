import SwiftUI

private final class MediaHoverTracker: ObservableObject {
    @Published var isHoveringProgress = false
    @Published var isHoveringVolume = false
}

struct MediaPlayerView: View {
    @ObservedObject var music: MusicController
    @StateObject private var hoverTracker = MediaHoverTracker()

    var body: some View {
        if music.hasTrack {
            HStack(spacing: 14) {
                // Carátula del álbum o miniatura web
                ZStack {
                    if let artwork = music.artwork {
                        Image(nsImage: artwork)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                        Image(systemName: music.source == .web ? "play.tv" : "music.note")
                            .font(.system(size: 24))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                .frame(width: 82, height: 82)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .onTapGesture {
                    music.openActivePlayerApp()
                }
                .help("Abrir \(music.album.isEmpty ? music.source.rawValue : music.album)")

                // Metadatos, progreso interactivo, controles y volumen
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(music.title)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)

                            Text(music.artist.isEmpty ? music.source.rawValue : music.artist)
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.65))
                                .lineLimit(1)
                        }

                        Spacer()

                        AudioEqualizerView(isPlaying: music.isPlaying, barCount: 5)
                            .frame(width: 24, height: 18)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        music.openActivePlayerApp()
                    }
                    .help("Abrir \(music.album.isEmpty ? music.source.rawValue : music.album)")

                    // Barra de progreso interactiva (seek)
                    if music.duration > 0 {
                        VStack(spacing: 3) {
                            GeometryReader { geo in
                                let width = max(geo.size.width, 1)
                                let ratio = min(max(music.currentTime / music.duration, 0), 1)
                                let barHeight: CGFloat = (hoverTracker.isHoveringProgress || music.isSeeking) ? 6 : 4

                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color.white.opacity(0.16))
                                        .frame(height: barHeight)
                                    Capsule()
                                        .fill(Color.white)
                                        .frame(width: width * ratio, height: barHeight)
                                }
                                .frame(maxHeight: .infinity)
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture(minimumDistance: 0)
                                        .onChanged { value in
                                            guard music.canSeek else { return }
                                            music.isSeeking = true
                                            let pct = min(max(value.location.x / width, 0), 1)
                                            music.currentTime = pct * music.duration
                                        }
                                        .onEnded { value in
                                            guard music.canSeek else { return }
                                            let pct = min(max(value.location.x / width, 0), 1)
                                            music.isSeeking = false
                                            music.seek(to: pct * music.duration)
                                        }
                                )
                            }
                            .frame(height: 10)
                            .onHover { hovering in
                                withAnimation(.easeOut(duration: 0.15)) {
                                    hoverTracker.isHoveringProgress = hovering
                                }
                            }

                            HStack {
                                Text(formatTime(music.currentTime))
                                Spacer()
                                Text(formatTime(music.duration))
                            }
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.45))
                        }
                    } else {
                        Text("Reproducción en navegador")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.45))
                    }

                    // Controles + Volumen
                    HStack(spacing: 12) {
                        HStack(spacing: 18) {
                            Button {
                                music.previousTrack()
                            } label: {
                                Image(systemName: "backward.fill")
                                    .font(.system(size: 14))
                            }
                            .buttonStyle(.plain)

                            Button {
                                music.togglePlayPause()
                            } label: {
                                Image(systemName: music.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 26))
                            }
                            .buttonStyle(.plain)

                            Button {
                                music.nextTrack()
                            } label: {
                                Image(systemName: "forward.fill")
                                    .font(.system(size: 14))
                            }
                            .buttonStyle(.plain)
                        }
                        .foregroundStyle(.white)

                        Spacer(minLength: 8)

                        // Control compacto de volumen
                        HStack(spacing: 6) {
                            Button {
                                music.toggleMute()
                            } label: {
                                Image(systemName: volumeIconName)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.75))
                                    .frame(width: 14)
                            }
                            .buttonStyle(.plain)
                            .help(music.volume <= 0.01 ? "Activar sonido" : "Silenciar")

                            GeometryReader { geo in
                                let width = max(geo.size.width, 1)
                                let barHeight: CGFloat = hoverTracker.isHoveringVolume ? 6 : 4
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color.white.opacity(0.16))
                                        .frame(height: barHeight)
                                    Capsule()
                                        .fill(Color.white.opacity(0.85))
                                        .frame(width: width * min(max(music.volume, 0), 1), height: barHeight)
                                }
                                .frame(maxHeight: .infinity)
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture(minimumDistance: 0)
                                        .onChanged { value in
                                            let pct = min(max(value.location.x / width, 0), 1)
                                            music.setVolume(pct, forceImmediate: false)
                                        }
                                        .onEnded { value in
                                            let pct = min(max(value.location.x / width, 0), 1)
                                            music.setVolume(pct, forceImmediate: true)
                                        }
                                )
                            }
                            .frame(width: 58, height: 12)
                            .onHover { hovering in
                                withAnimation(.easeOut(duration: 0.15)) {
                                    hoverTracker.isHoveringVolume = hovering
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "music.quarternote.3")
                    .font(.system(size: 26))
                    .foregroundStyle(.white.opacity(0.45))
                Text("Sin reproducción activa")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.8))
                Text("Reproduce algo en Apple Music, Spotify o tu navegador")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var volumeIconName: String {
        if music.volume <= 0.01 {
            return "speaker.slash.fill"
        } else if music.volume < 0.5 {
            return "speaker.wave.1.fill"
        } else {
            return "speaker.wave.2.fill"
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
