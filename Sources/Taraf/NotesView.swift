import SwiftUI

/// Sticky notes, kept between launches.
final class NotesStore: ObservableObject {
    struct Note: Identifiable, Codable, Equatable {
        var id = UUID()
        var text = ""
        var color: Tint = .yellow
        var created = Date()
    }

    enum Tint: String, Codable, CaseIterable {
        case yellow, pink, blue, green, purple, orange

        var color: Color {
            switch self {
            case .yellow: return Color(red: 1.0, green: 0.86, blue: 0.35)
            case .pink: return Color(red: 1.0, green: 0.55, blue: 0.7)
            case .blue: return Color(red: 0.5, green: 0.75, blue: 1.0)
            case .green: return Color(red: 0.55, green: 0.9, blue: 0.6)
            case .purple: return Color(red: 0.75, green: 0.6, blue: 1.0)
            case .orange: return Color(red: 1.0, green: 0.68, blue: 0.4)
            }
        }

        var next: Tint {
            let all = Tint.allCases
            return all[(all.firstIndex(of: self)! + 1) % all.count]
        }
    }

    @Published var notes: [Note] = [] {
        didSet { if persist { scheduleSave() } }
    }

    private let key = "stickyNotes"
    private var persist = true
    private var saveWork: DispatchWorkItem?

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([Note].self, from: data) {
            notes = saved
        }
    }

    init(preview: [Note]) {
        persist = false
        notes = preview
    }

    @discardableResult
    func add() -> Note.ID {
        // Each new note takes the colour after the newest one.
        let note = Note(color: notes.first?.color.next ?? .yellow)
        notes.insert(note, at: 0)
        return note.id
    }

    func remove(_ id: Note.ID) { notes.removeAll { $0.id == id } }

    func cycleColor(_ id: Note.ID) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[i].color = notes[i].color.next
    }

    /// Typing saves at most twice a second instead of on every key.
    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let data = try? JSONEncoder().encode(self.notes) else { return }
            UserDefaults.standard.set(data, forKey: self.key)
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }
}

struct NotesView: View {
    @EnvironmentObject var notes: NotesStore
    @EnvironmentObject var vm: NotchViewModel
    @FocusState private var focused: NotesStore.Note.ID?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                        let id = notes.add()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { focused = id }
                    }
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .semibold))
                        Text("New note")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(width: notes.notes.isEmpty ? 160 : 70)
                    .frame(maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(.white.opacity(0.18), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                ForEach($notes.notes) { $note in
                    StickyNote(note: $note, focused: $focused)
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                }
            }
            .padding(.vertical, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: focused) { _, f in vm.isEditing = f != nil }
        .onChange(of: vm.isExpanded) { _, open in if !open { focused = nil } }
    }
}

struct StickyNote: View {
    @EnvironmentObject var notes: NotesStore
    @Binding var note: NotesStore.Note
    var focused: FocusState<NotesStore.Note.ID?>.Binding
    @State private var hovering = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(note.color.color.gradient)
                .shadow(color: note.color.color.opacity(0.35), radius: 6, y: 2)

            TextEditor(text: $note.text)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.black.opacity(0.8))
                .scrollContentBackground(.hidden)
                .scrollIndicators(.never)
                .focused(focused, equals: note.id)
                .padding(.horizontal, 6)
                .padding(.top, 8)
                .padding(.bottom, 6)

            if note.text.isEmpty && focused.wrappedValue != note.id {
                Text("Write something…")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.black.opacity(0.35))
                    .padding(.horizontal, 11)
                    .padding(.top, 8)
                    .allowsHitTesting(false)
            }

            if hovering {
                HStack(spacing: 4) {
                    Spacer()
                    noteButton("paintpalette.fill") { notes.cycleColor(note.id) }
                    noteButton("xmark") {
                        withAnimation(.spring(response: 0.3)) { notes.remove(note.id) }
                    }
                }
                .padding(6)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .transition(.opacity)
            }
        }
        .frame(width: 150)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
    }

    private func noteButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.black.opacity(0.6))
                .frame(width: 20, height: 20)
                .background(Circle().fill(.white.opacity(0.55)))
        }
        .buttonStyle(.plain)
    }
}
