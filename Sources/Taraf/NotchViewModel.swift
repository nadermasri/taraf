import SwiftUI

final class NotchViewModel: ObservableObject {
    enum Tab: String, CaseIterable {
        case home, today, notes, clipboard, shelf, shortcuts, mirror

        var icon: String {
            switch self {
            case .home: return "house.fill"
            case .today: return "calendar"
            case .notes: return "note.text"
            case .shortcuts: return "command"
            case .clipboard: return "doc.on.clipboard.fill"
            case .shelf: return "tray.full.fill"
            case .mirror: return "camera.fill"
            }
        }
    }

    @Published var isExpanded = false
    @Published var tab: Tab = .home
    /// +1 when moving to a later tab, -1 for an earlier one (drives the slide direction).
    @Published var tabDirection = 1
    @Published var notchSize = CGSize(width: 185, height: 32)
    @Published var hasPhysicalNotch = true
    @Published var isDropTargeted = false
    /// True while a text field in the panel has focus; the notch then stays open.
    @Published var isEditing = false
    /// Overrides the greeting's name (README screenshots).
    var previewName: String?

    /// Every tab, in the order chosen in Settings. Tabs added in later versions go at the end.
    static var orderedTabs: [Tab] {
        let saved = AppSettings.shared.tabOrder.compactMap(Tab.init(rawValue:))
        return saved + Tab.allCases.filter { !saved.contains($0) }
    }

    var visibleTabs: [Tab] {
        let s = AppSettings.shared
        return Self.orderedTabs.filter { tab in
            switch tab {
            case .home: return true
            case .today: return s.showTodayTab
            case .notes: return s.showNotesTab
            case .shortcuts: return s.showShortcutsTab
            case .clipboard: return s.showClipboardTab
            case .shelf: return s.showShelfTab
            case .mirror: return s.showMirrorTab
            }
        }
    }

    func select(_ newTab: Tab) {
        let tabs = visibleTabs
        guard newTab != tab, let to = tabs.firstIndex(of: newTab) else { return }
        let from = tabs.firstIndex(of: tab) ?? 0
        tabDirection = to > from ? 1 : -1
        withAnimation(.spring(response: 0.38, dampingFraction: 0.85)) { tab = newTab }
    }

    /// Moves one tab left or right; returns false at the ends.
    @discardableResult
    func step(_ delta: Int) -> Bool {
        let tabs = visibleTabs
        guard let i = tabs.firstIndex(of: tab) else { return false }
        let j = i + delta
        guard tabs.indices.contains(j) else { return false }
        select(tabs[j])
        return true
    }

    static let collapsedTopRadius: CGFloat = 6
    static let expandedTopRadius: CGFloat = 14
    static let collapsedBottomRadius: CGFloat = 12
    static let expandedBottomRadius: CGFloat = 32

    /// Size of the black body (not counting the little top flares) when open.
    var expandedSize: CGSize {
        CGSize(width: 690, height: notchSize.height + 178)
    }

    // MARK: - Pop-up activities (charging, volume, AirPods…)

    enum Activity: Equatable {
        case charging(level: Int, pluggedIn: Bool)
        case lowBattery(level: Int)
        case volume(level: Float, muted: Bool)
        case brightness(level: Float)
        case device(Device)
        /// The winking face after unlocking, or "Welcome back" after logging in.
        case unlock(welcome: Bool)

        /// AirPods-style cards drop down; everything else uses the side wings.
        var isCard: Bool {
            switch self {
            case .device, .unlock: return true
            default: return false
            }
        }
    }

    struct Device: Equatable {
        var name: String
        var symbol: String
        var connected: Bool
        var left: Int? = nil
        var right: Int? = nil
        var caseLevel: Int? = nil
        var main: Int? = nil
    }

    @Published private(set) var activity: Activity?
    private var activityWork: DispatchWorkItem?

    /// Shows a pop-up in the closed notch for a few seconds. Calling again replaces it.
    func show(_ new: Activity, for seconds: TimeInterval = 2) {
        let sameKind: Bool = {
            switch (activity, new) {
            case (.volume?, .volume), (.brightness?, .brightness): return true
            default: return false
            }
        }()
        if sameKind {
            activity = new   // no bounce while holding a key down
        } else {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { activity = new }
        }
        activityWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { self?.activity = nil }
        }
        activityWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    /// Updates the current pop-up without resetting its timer (e.g. AirPods battery arriving).
    func update(_ new: Activity) {
        guard activity != nil else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { activity = new }
    }

    static let hudWingWidth: CGFloat = 78

    /// Size of the closed notch body: plain, with music "wings", or with a pop-up.
    func collapsedSize(liveActivity: Bool) -> CGSize {
        if let activity {
            if case .unlock = activity { return CGSize(width: max(notchSize.width + 40, 230), height: notchSize.height + 92) }
            if activity.isCard { return CGSize(width: max(notchSize.width + 150, 380), height: notchSize.height + 70) }
            return CGSize(width: notchSize.width + 2 * Self.hudWingWidth, height: notchSize.height)
        }
        return CGSize(width: notchSize.width + (liveActivity ? 2 * wingWidth : 0), height: notchSize.height)
    }

    var wingWidth: CGFloat { notchSize.height + 14 }

    var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let part: String
        switch hour {
        case 5..<12: part = "Good morning"
        case 12..<17: part = "Good afternoon"
        case 17..<22: part = "Good evening"
        default: part = "Up late"
        }
        let first = previewName ?? NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? part : "\(part), \(first)"
    }
}
