import AppKit

/// Files dropped onto the notch, kept between launches.
final class ShelfStore: ObservableObject {
    @Published private(set) var items: [URL] = [] {
        didSet { UserDefaults.standard.set(items.map(\.path), forKey: key) }
    }

    private var key = "shelf.paths"

    /// A throwaway shelf that never touches your saved files (README screenshots).
    init(preview: [URL]) {
        key = "shelf.preview"
        items = preview
    }

    init() {
        let paths = UserDefaults.standard.stringArray(forKey: key) ?? []
        items = paths.map(URL.init(fileURLWithPath:))
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    func add(_ url: URL) {
        guard !items.contains(url) else { return }
        items.append(url)
    }

    func remove(_ url: URL) {
        items.removeAll { $0 == url }
    }

    func clear() {
        items.removeAll()
    }

    func airDrop() {
        NSSharingService(named: .sendViaAirDrop)?.perform(withItems: items)
    }
}
