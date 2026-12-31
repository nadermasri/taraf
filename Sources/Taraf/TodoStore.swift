import AppKit
import Combine
import EventKit

/// The to-do list. When Reminders access is allowed it *is* a Reminders list,
/// so it syncs through iCloud with your iPhone and the Reminders app.
/// Otherwise it is a small local list kept between launches.
final class TodoStore: ObservableObject {
    struct Todo: Identifiable, Codable, Equatable {
        var id = UUID().uuidString
        var text: String
        var done = false
    }

    enum Access { case notAsked, denied, granted }

    @Published private(set) var items: [Todo] = []
    @Published private(set) var access: Access = .notAsked
    /// Reminders lists you can pick from in Settings.
    @Published private(set) var lists: [(id: String, title: String)] = []

    private let store = EKEventStore()
    private let key = "todos"
    private var persist = true
    private var reminders: [String: EKReminder] = [:]
    /// Ticked in Taraf this session; shown crossed out until "Clear finished".
    private var finishedHere: [String] = []
    private var settings: AppSettings { .shared }
    private var watching: AnyCancellable?

    var isPreview: Bool { !persist }

    /// True when the list on screen is the Reminders list.
    var isSynced: Bool { persist && access == .granted && settings.syncReminders }

    /// A throwaway list that never touches your saved to-dos (README screenshots).
    init(preview: [Todo]) {
        persist = false
        items = preview
    }

    init() {
        updateAccess()
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.reload()
        }
        // Re-read when sync is switched on/off or another list is picked.
        watching = settings.$syncReminders.combineLatest(settings.$remindersListID)
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.finishedHere = []; self?.reload() }
        reload()
    }

    var remaining: Int { items.filter { !$0.done }.count }

    // MARK: Access

    func requestAccess() {
        let restoreWindow = WindowFocus.holdDuringPrompt()
        store.requestFullAccessToReminders { [weak self] _, _ in
            DispatchQueue.main.async {
                restoreWindow()
                self?.updateAccess()
                self?.reload()
            }
        }
    }

    func openPrivacySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders")!)
    }

    private func updateAccess() {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess, .authorized: access = .granted
        case .notDetermined: access = .notAsked
        default: access = .denied
        }
    }

    // MARK: Loading

    /// Called when the setting changes, the list changes, or Reminders changes anywhere.
    func reload() {
        guard persist else { return }
        updateAccess()
        guard isSynced else {
            reminders = [:]
            lists = []
            items = loadLocal()
            return
        }
        lists = store.calendars(for: .reminder).map { ($0.calendarIdentifier, $0.title) }
        moveLocalItemsToReminders()

        guard let list = targetList else { items = []; return }
        let open = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: [list])
        store.fetchReminders(matching: open) { [weak self] found in
            let found = found ?? []
            DispatchQueue.main.async { self?.show(found) }
        }
    }

    private func show(_ open: [EKReminder]) {
        var map: [String: EKReminder] = [:]
        for r in open { map[r.calendarItemIdentifier] = r }
        // Keep the ones you just ticked visible so the tick doesn't make them vanish.
        for id in finishedHere where map[id] == nil {
            if let r = store.calendarItem(withIdentifier: id) as? EKReminder { map[id] = r }
        }
        finishedHere.removeAll { map[$0] == nil }
        reminders = map

        let newestFirst = map.values.sorted {
            ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast)
        }
        let todos = newestFirst.map { Todo(id: $0.calendarItemIdentifier, text: $0.title ?? "", done: $0.isCompleted) }
        let sorted = todos.filter { !$0.done } + todos.filter(\.done)
        if sorted != items { items = sorted }
    }

    /// The list chosen in Settings, or your default Reminders list.
    private var targetList: EKCalendar? {
        if !settings.remindersListID.isEmpty,
           let chosen = store.calendar(withIdentifier: settings.remindersListID) {
            return chosen
        }
        return store.defaultCalendarForNewReminders()
    }

    /// The first time sync is on, unfinished local to-dos move into Reminders so nothing is lost.
    private func moveLocalItemsToReminders() {
        let local = loadLocal().filter { !$0.done }
        guard !local.isEmpty, let list = targetList else { return }
        for todo in local.reversed() {
            let r = EKReminder(eventStore: store)
            r.title = todo.text
            r.calendar = list
            try? store.save(r, commit: false)
        }
        if (try? store.commit()) != nil {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    // MARK: Editing

    func add(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        guard isSynced else {
            items.insert(Todo(text: t), at: 0)
            saveLocal()
            return
        }
        guard let list = targetList else { return }
        let r = EKReminder(eventStore: store)
        r.title = t
        r.calendar = list
        do {
            try store.save(r, commit: true)
            // Show it at once; the change notification confirms it a moment later.
            reminders[r.calendarItemIdentifier] = r
            items.insert(Todo(id: r.calendarItemIdentifier, text: t), at: 0)
        } catch {
            NSLog("Taraf: couldn't add reminder: \(error)")
        }
    }

    func toggle(_ todo: Todo) {
        guard let i = items.firstIndex(where: { $0.id == todo.id }) else { return }
        items[i].done.toggle()
        // Finished items sink to the bottom.
        items.sort { !$0.done && $1.done }

        guard isSynced else { saveLocal(); return }
        guard let r = reminders[todo.id] else { return }
        r.isCompleted = !todo.done
        if r.isCompleted { finishedHere.append(todo.id) } else { finishedHere.removeAll { $0 == todo.id } }
        try? store.save(r, commit: true)
    }

    func remove(_ todo: Todo) {
        items.removeAll { $0.id == todo.id }
        guard isSynced else { saveLocal(); return }
        if let r = reminders.removeValue(forKey: todo.id) {
            try? store.remove(r, commit: true)
        }
    }

    /// Hides finished items. In Reminders they stay as completed, like ticking them on your phone.
    func clearDone() {
        items.removeAll { $0.done }
        if isSynced {
            for id in finishedHere { reminders.removeValue(forKey: id) }
            finishedHere = []
        } else {
            saveLocal()
        }
    }

    // MARK: Local storage

    private func loadLocal() -> [Todo] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        if let saved = try? JSONDecoder().decode([Todo].self, from: data) { return saved }
        // Lists saved by 0.1.x used UUID ids.
        struct Old: Codable { var id: UUID; var text: String; var done: Bool }
        let old = (try? JSONDecoder().decode([Old].self, from: data)) ?? []
        return old.map { Todo(id: $0.id.uuidString, text: $0.text, done: $0.done) }
    }

    private func saveLocal() {
        guard persist, let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
