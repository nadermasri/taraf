import SwiftUI

struct ShelfView: View {
    @EnvironmentObject var shelf: ShelfStore
    @EnvironmentObject var vm: NotchViewModel
    @EnvironmentObject var np: NowPlayingService

    var body: some View {
        if shelf.items.isEmpty {
            emptyState
        } else {
            HStack(spacing: 14) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(shelf.items, id: \.self) { url in
                            ShelfItem(url: url)
                                .transition(.scale(scale: 0.6).combined(with: .opacity))
                        }
                    }
                    .padding(.vertical, 4)
                }
                VStack(spacing: 8) {
                    ShelfAction(symbol: "dot.radiowaves.left.and.right", label: "AirDrop") { shelf.airDrop() }
                    ShelfAction(symbol: "trash", label: "Clear") {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { shelf.clear() }
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            .foregroundStyle(vm.isDropTargeted ? np.accent : .white.opacity(0.2))
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(vm.isDropTargeted ? np.accent.opacity(0.12) : .clear)
            )
            .overlay {
                VStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.down.fill")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(vm.isDropTargeted ? np.accent : .white.opacity(0.5))
                        .symbolEffect(.bounce, value: vm.isDropTargeted)
                    Text(vm.isDropTargeted ? "Let go to keep it here" : "Drop files on the notch to keep them handy")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: vm.isDropTargeted)
    }
}

struct ShelfItem: View {
    @EnvironmentObject var shelf: ShelfStore
    let url: URL
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 52, height: 52)
            Text(url.lastPathComponent)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 76)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(hovering ? 0.1 : 0.04)))
        .overlay(alignment: .topTrailing) {
            if hovering {
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { shelf.remove(url) }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .gray.opacity(0.8))
                }
                .buttonStyle(.plain)
                .offset(x: 5, y: -5)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .onDrag { NSItemProvider(object: url as NSURL) }
        .help(url.path)
    }
}

struct ShelfAction: View {
    let symbol: String
    let label: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 14, weight: .semibold))
                Text(label).font(.system(size: 9, weight: .medium))
            }
            .foregroundStyle(.white.opacity(hovering ? 1 : 0.7))
            .frame(width: 58, height: 48)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(hovering ? 0.14 : 0.07)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
