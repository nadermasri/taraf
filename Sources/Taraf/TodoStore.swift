import Foundation

/// A small checklist, kept between launches.
final class TodoStore: ObservableObject {
    struct Todo: Identifiable, Codable, Equatable {
        var id = UUID()
        var text: String
        var done = false
    }

    @Published private(set) var items: [Todo] = [] {
        didSet { save() }
    }

    private let key = "todos"
    private var persist = true

    /// A throwaway list that never touches your saved to-dos (README screenshots).
    init(preview: [Todo]) {
        persist = false
        items = preview
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([Todo].self, from: data) {
            items = saved
        }
    }

    var remaining: Int { items.filter { !$0.done }.count }

    func add(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        items.insert(Todo(text: t), at: 0)
    }

    func toggle(_ todo: Todo) {
        guard let i = items.firstIndex(of: todo) else { return }
        items[i].done.toggle()
        // Finished items sink to the bottom.
        items.sort { !$0.done && $1.done }
    }

    func remove(_ todo: Todo) {
        items.removeAll { $0.id == todo.id }
    }

    func clearDone() {
        items.removeAll { $0.done }
    }

    private func save() {
        guard persist else { return }
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
