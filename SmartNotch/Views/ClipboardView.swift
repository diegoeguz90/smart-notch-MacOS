import SwiftUI

struct ClipboardView: View {
    @ObservedObject var clipboard: ClipboardManager

    var body: some View {
        VStack(spacing: 8) {
            if clipboard.items.isEmpty {
                emptyState
            } else {
                headerBar

                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 6) {
                        ForEach(clipboard.items) { item in
                            ClipboardItemRow(
                                item: item,
                                isRecentlyCopied: clipboard.recentlyCopiedID == item.id,
                                onCopy: {
                                    clipboard.copyToPasteboard(item)
                                },
                                onRemove: {
                                    withAnimation(.easeOut(duration: 0.2)) {
                                        clipboard.removeItem(item)
                                    }
                                }
                            )
                        }
                    }
                    .padding(.vertical, 1)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var headerBar: some View {
        HStack(spacing: 6) {
            Text("\(clipboard.items.count)/\(clipboard.maxItems) guardados")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))

            Text("· Clic para copiar")
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.38))

            Spacer()

            Button("Vaciar") {
                withAnimation(.easeOut(duration: 0.2)) {
                    clipboard.clearAll()
                }
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white.opacity(0.75))
            .buttonStyle(.plain)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 22))
                .foregroundStyle(.white.opacity(0.48))
            Text("Portapapeles vacío")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
            Text("Copia texto o imágenes (máx. \(clipboard.maxItems)) para acceder rápido")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.45))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                .foregroundStyle(Color.white.opacity(0.14))
        )
    }
}

private final class ClipboardRowHoverTracker: ObservableObject {
    @Published var isHovering = false
}

private struct ClipboardItemRow: View {
    let item: ClipboardItem
    let isRecentlyCopied: Bool
    let onCopy: () -> Void
    let onRemove: () -> Void

    @StateObject private var hoverTracker = ClipboardRowHoverTracker()

    var body: some View {
        HStack(spacing: 10) {
            leadingPreview

            VStack(alignment: .leading, spacing: 2) {
                Text(item.singleLinePreview)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Text(item.isImage ? "Imagen" : "Texto")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.42))
            }

            Spacer(minLength: 4)

            if isRecentlyCopied {
                HStack(spacing: 3) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11))
                    Text("Copiado")
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(.green)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else if hoverTracker.isHovering {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.7), Color.black.opacity(0.4))
                }
                .buttonStyle(.plain)
                .help("Eliminar del historial")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(
                    isRecentlyCopied
                        ? Color.green.opacity(0.14)
                        : Color.white.opacity(hoverTracker.isHovering ? 0.13 : 0.07)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    isRecentlyCopied
                        ? Color.green.opacity(0.45)
                        : Color.white.opacity(0.08),
                    lineWidth: 1
                )
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onCopy()
        }
        .onHover { hovering in
            hoverTracker.isHovering = hovering
        }
    }

    @ViewBuilder
    private var leadingPreview: some View {
        if let image = item.imageValue {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 34, height: 26)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
                )
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(0.09))
                    .frame(width: 28, height: 26)
                Image(systemName: "doc.text")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
    }
}
