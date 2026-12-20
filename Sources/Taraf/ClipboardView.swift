import SwiftUI

struct ClipboardView: View {
    @EnvironmentObject var clipboard: ClipboardStore
    @EnvironmentObject var np: NowPlayingService

    var body: some View {
        if clipboard.items.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(.white.opacity(0.5))
                Text("Text you copy shows up here")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            HStack(alignment: .top, spacing: 14) {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(clipboard.items) { ClipRow(clip: $0) }
                    }
                }
                .frame(maxWidth: .infinity)
                ShelfAction(symbol: "trash", label: "Clear") {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { clipboard.clear() }
                }
            }
        }
    }
}

struct ClipRow: View {
    @EnvironmentObject var clipboard: ClipboardStore
    @EnvironmentObject var np: NowPlayingService
    let clip: ClipboardStore.Clip
    @State private var hovering = false
    @State private var copied = false

    var body: some View {
        HStack(spacing: 8) {
            if let icon = sourceIcon {
                Image(nsImage: icon).resizable().frame(width: 16, height: 16)
            }
            Text(clip.text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " "))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if copied {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(np.accent)
                    .transition(.scale.combined(with: .opacity))
            } else if hovering {
                Button {
                    withAnimation(.spring(response: 0.3)) { clipboard.remove(clip) }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 40)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(hovering ? 0.12 : 0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(np.accent.opacity(copied ? 0.8 : 0), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { copied = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    copied = false
                    clipboard.copy(clip)
                }
            }
        }
        .help("Click to copy")
        .contextMenu {
            Button("Copy") { clipboard.copy(clip) }
            Button("Remove") { withAnimation(.spring(response: 0.3)) { clipboard.remove(clip) } }
            if let name = sourceName {
                Divider()
                Button("Never Record Copies From \(name)") {
                    withAnimation(.spring(response: 0.3)) { clipboard.ignoreApp(of: clip) }
                }
            }
        }
    }

    private var sourceName: String? {
        guard let id = clip.sourceBundleID,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    private var sourceIcon: NSImage? {
        guard let id = clip.sourceBundleID,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }
}
