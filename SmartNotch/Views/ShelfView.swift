import SwiftUI

struct ShelfView: View {
    @ObservedObject var shelf: ShelfManager
    let isDragTargeted: Bool

    var body: some View {
        VStack(spacing: 8) {
            if shelf.items.isEmpty {
                dropEmptyState
            } else {
                HStack {
                    Text("\(shelf.items.count) archivo\(shelf.items.count == 1 ? "" : "s") en bandeja")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    Button("Vaciar") {
                        withAnimation(.easeOut(duration: 0.2)) {
                            shelf.clearAll()
                        }
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .buttonStyle(.plain)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(shelf.items) { item in
                            ShelfItemCard(item: item) {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    shelf.removeItem(item)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var dropEmptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: isDragTargeted ? "arrow.down.circle.fill" : "tray.and.arrow.down")
                .font(.system(size: 24))
                .foregroundStyle(isDragTargeted ? Color.accentColor : Color.white.opacity(0.5))
            Text(isDragTargeted ? "Suelta aquí para guardar" : "Arrastra archivos hacia el notch")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
            Text("Guárdalos temporalmente y arrástralos a cualquier app")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.45))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                )
                .foregroundStyle(isDragTargeted ? Color.accentColor.opacity(0.8) : Color.white.opacity(0.16))
        )
    }
}

private final class HoverTracker: ObservableObject {
    @Published var isHovering = false
}

private struct ShelfItemCard: View {
    let item: ShelfItem
    let onRemove: () -> Void
    @StateObject private var hoverTracker = HoverTracker()

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 6) {
                Image(nsImage: item.thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                Text(item.name)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(width: 72)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(hoverTracker.isHovering ? 0.14 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.1), lineWidth: 1)
            )
            .onDrag {
                NSItemProvider(contentsOf: item.storedURL) ?? NSItemProvider(object: item.storedURL as NSURL)
            }

            if hoverTracker.isHovering {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.white, Color.black.opacity(0.75))
                }
                .buttonStyle(.plain)
                .offset(x: 4, y: -4)
            }
        }
        .onHover { hovering in
            hoverTracker.isHovering = hovering
        }
    }
}
