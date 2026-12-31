import SwiftUI
import Combine

/// User preferences, saved in UserDefaults.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    enum AccentStyle: String, CaseIterable, Identifiable {
        case albumArt, violet, blue, teal, green, orange, pink
        var id: String { rawValue }

        var title: String {
            switch self {
            case .albumArt: return "Match album art"
            default: return rawValue.capitalized
            }
        }

        var color: Color {
            switch self {
            case .albumArt, .violet: return Color(red: 0.58, green: 0.47, blue: 1.0)
            case .blue: return Color(red: 0.30, green: 0.58, blue: 1.0)
            case .teal: return Color(red: 0.25, green: 0.85, blue: 0.85)
            case .green: return Color(red: 0.35, green: 0.88, blue: 0.48)
            case .orange: return Color(red: 1.0, green: 0.62, blue: 0.25)
            case .pink: return Color(red: 1.0, green: 0.42, blue: 0.70)
            }
        }
    }

    @Published var accentStyle: AccentStyle { didSet { save(accentStyle.rawValue, "accentStyle") } }
    @Published var hoverDelay: Double { didSet { save(hoverDelay, "hoverDelay") } }
    @Published var hapticsEnabled: Bool { didSet { save(hapticsEnabled, "haptics") } }
    @Published var showLiveActivity: Bool { didSet { save(showLiveActivity, "showLiveActivity") } }
    @Published var fetchArtworkOnline: Bool { didSet { save(fetchArtworkOnline, "fetchArtworkOnline") } }
    @Published var showShelfTab: Bool { didSet { save(showShelfTab, "showShelfTab") } }
    @Published var swipeBetweenTabs: Bool { didSet { save(swipeBetweenTabs, "swipeBetweenTabs") } }
    @Published var showGreeting: Bool { didSet { save(showGreeting, "showGreeting") } }
    @Published var showTodayTab: Bool { didSet { save(showTodayTab, "showTodayTab") } }
    @Published var showClipboardTab: Bool { didSet { save(showClipboardTab, "showClipboardTab") } }
    /// Calendars from the macOS Calendar app (iCloud, Google, Exchange accounts…).
    @Published var useSystemCalendars: Bool { didSet { save(useSystemCalendars, "useSystemCalendars") } }
    /// Calendar-app calendars you switched off in Settings.
    @Published var hiddenCalendarIDs: [String] { didSet { save(hiddenCalendarIDs, "hiddenCalendarIDs") } }
    /// Calendars added by link (.ics / webcal).
    @Published var calendarFeeds: [CalendarFeed] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(calendarFeeds), forKey: "calendarFeeds") }
    }
    @Published var hideDeclinedEvents: Bool { didSet { save(hideDeclinedEvents, "hideDeclinedEvents") } }
    @Published var hideCancelledEvents: Bool { didSet { save(hideCancelledEvents, "hideCancelledEvents") } }
    /// Events hidden from the notch with right-click: one occurrence ("event:…") or a whole series ("series:…").
    @Published var hiddenEventKeys: [String] { didSet { save(hiddenEventKeys, "hiddenEventKeys") } }
    @Published var meetingCountdown: Bool { didSet { save(meetingCountdown, "meetingCountdown") } }
    @Published var meetingLeadMinutes: Int { didSet { save(meetingLeadMinutes, "meetingLeadMinutes") } }
    @Published var syncReminders: Bool { didSet { save(syncReminders, "syncReminders") } }
    @Published var remindersListID: String { didSet { save(remindersListID, "remindersListID") } }
    @Published var showNotesTab: Bool { didSet { save(showNotesTab, "showNotesTab") } }
    @Published var showShortcutsTab: Bool { didSet { save(showShortcutsTab, "showShortcutsTab") } }
    /// Tab names in the order they appear in the open notch.
    @Published var tabOrder: [String] { didSet { save(tabOrder, "tabOrder") } }
    /// Apps whose copies the clipboard history never records (added with right-click).
    @Published var ignoredClipboardApps: [String] { didSet { save(ignoredClipboardApps, "ignoredClipboardApps") } }
    /// Shortcuts you added in Settings → Keyboard Shortcuts.
    @Published var customShortcuts: [CustomShortcut] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(customShortcuts), forKey: "customShortcuts") }
    }
    @Published var showMirrorTab: Bool { didSet { save(showMirrorTab, "showMirrorTab") } }
    @Published var chargingAlerts: Bool { didSet { save(chargingAlerts, "chargingAlerts") } }
    @Published var deviceAlerts: Bool { didSet { save(deviceAlerts, "deviceAlerts") } }
    @Published var unlockAnimation: Bool { didSet { save(unlockAnimation, "unlockAnimation") } }
    @Published var welcomeBack: Bool { didSet { save(welcomeBack, "welcomeBack") } }
    /// Show volume and brightness in the notch even when macOS shows its own pop-up.
    @Published var hudAlongsideSystem: Bool { didSet { save(hudAlongsideSystem, "hudAlongsideSystem") } }
    @Published var replaceSystemHUD: Bool { didSet { save(replaceSystemHUD, "replaceSystemHUD") } }

    private init() {
        let d = UserDefaults.standard
        accentStyle = AccentStyle(rawValue: d.string(forKey: "accentStyle") ?? "") ?? .albumArt
        hoverDelay = d.object(forKey: "hoverDelay") as? Double ?? 0.07
        hapticsEnabled = d.object(forKey: "haptics") as? Bool ?? true
        showLiveActivity = d.object(forKey: "showLiveActivity") as? Bool ?? true
        fetchArtworkOnline = d.object(forKey: "fetchArtworkOnline") as? Bool ?? true
        showShelfTab = d.object(forKey: "showShelfTab") as? Bool ?? true
        swipeBetweenTabs = d.object(forKey: "swipeBetweenTabs") as? Bool ?? true
        showGreeting = d.object(forKey: "showGreeting") as? Bool ?? true
        showTodayTab = d.object(forKey: "showTodayTab") as? Bool ?? true
        showClipboardTab = d.object(forKey: "showClipboardTab") as? Bool ?? true
        useSystemCalendars = d.object(forKey: "useSystemCalendars") as? Bool ?? true
        hiddenCalendarIDs = d.stringArray(forKey: "hiddenCalendarIDs") ?? []
        calendarFeeds = d.data(forKey: "calendarFeeds").flatMap { try? JSONDecoder().decode([CalendarFeed].self, from: $0) } ?? []
        hideDeclinedEvents = d.object(forKey: "hideDeclinedEvents") as? Bool ?? true
        hideCancelledEvents = d.object(forKey: "hideCancelledEvents") as? Bool ?? true
        hiddenEventKeys = d.stringArray(forKey: "hiddenEventKeys") ?? []
        meetingCountdown = d.object(forKey: "meetingCountdown") as? Bool ?? true
        meetingLeadMinutes = d.object(forKey: "meetingLeadMinutes") as? Int ?? 10
        syncReminders = d.object(forKey: "syncReminders") as? Bool ?? true
        remindersListID = d.string(forKey: "remindersListID") ?? ""
        showNotesTab = d.object(forKey: "showNotesTab") as? Bool ?? false
        showShortcutsTab = d.object(forKey: "showShortcutsTab") as? Bool ?? false
        tabOrder = d.stringArray(forKey: "tabOrder") ?? []
        ignoredClipboardApps = d.stringArray(forKey: "ignoredClipboardApps") ?? []
        customShortcuts = d.data(forKey: "customShortcuts").flatMap { try? JSONDecoder().decode([CustomShortcut].self, from: $0) } ?? []
        showMirrorTab = d.object(forKey: "showMirrorTab") as? Bool ?? true
        chargingAlerts = d.object(forKey: "chargingAlerts") as? Bool ?? true
        deviceAlerts = d.object(forKey: "deviceAlerts") as? Bool ?? true
        unlockAnimation = d.object(forKey: "unlockAnimation") as? Bool ?? true
        welcomeBack = d.object(forKey: "welcomeBack") as? Bool ?? true
        hudAlongsideSystem = d.object(forKey: "hudAlongsideSystem") as? Bool ?? true
        replaceSystemHUD = d.object(forKey: "replaceSystemHUD") as? Bool ?? false
    }

    private func save(_ value: Any, _ key: String) {
        UserDefaults.standard.set(value, forKey: key)
    }
}

/// A calendar added by its link, e.g. Google's "secret address in iCal format".
struct CalendarFeed: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var url: String
    var colorIndex: Int

    static let palette: [Color] = [.blue, .green, .orange, .pink, .purple, .teal, .red, .yellow]
    var color: Color { Self.palette[colorIndex % Self.palette.count] }
}
