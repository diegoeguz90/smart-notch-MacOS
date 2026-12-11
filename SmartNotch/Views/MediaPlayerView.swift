import SwiftUI

struct MediaPlayerView: View {
    @ObservedObject var music: MusicController

    var body: some View {
        if music.hasTrack {
            HStack(spacing: 14) {
                // Carátula del álbum
                ZStack {
                    if let artwork = music.artwork {
                        Image(nsImage: artwork)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                        Image(systemName: "music.note")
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
                .help("Abrir \(music.source.rawValue)")

                // Metadatos, progreso y controles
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
                    .help("Abrir \(music.source.rawValue)")

                    // Barra de progreso
                    VStack(spacing: 3) {
                        GeometryReader { geo in
                            let ratio = music.duration > 0 ? min(max(music.currentTime / music.duration, 0), 1) : 0
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.white.opacity(0.16))
                                    .frame(height: 4)
                                Capsule()
                                    .fill(Color.white)
                                    .frame(width: geo.size.width * ratio, height: 4)
                            }
                        }
                        .frame(height: 4)

                        HStack {
                            Text(formatTime(music.currentTime))
                            Spacer()
                            Text(formatTime(music.duration))
                        }
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))
                    }

                    // Controles
                    HStack(spacing: 22) {
                        Spacer()
                        Button {
                            music.previousTrack()
                        } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 15))
                        }
                        .buttonStyle(.plain)

                        Button {
                            music.togglePlayPause()
                        } label: {
                            Image(systemName: music.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 28))
                        }
                        .buttonStyle(.plain)

                        Button {
                            music.nextTrack()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 15))
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    .foregroundStyle(.white)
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
                Text("Reproduce algo en Apple Music o Spotify")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
