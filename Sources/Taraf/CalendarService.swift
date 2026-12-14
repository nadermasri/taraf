import AppKit
import EventKit
import SwiftUI

/// Today's and tomorrow's events from the Calendar app (iCloud, Google, Exchange…).
final class CalendarService: ObservableObject {
    enum Access { case notDetermined, granted, denied }

    struct Event: Identifiable, Equatable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let isAllDay: Bool
        let color: Color
        let location: String?
        let meetingURL: URL?
    }

    @Published private(set) var access: Access = .notDetermined
    @Published private(set) var events: [Event] = []
    /// The next timed event if it starts soon (or just started): drives the closed-notch countdown.
    @Published private(set) var soonEvent: Event?

    private let store = EKEventStore()
    private let settings = AppSettings.shared
    private var timer: Timer?

    init() {
        refreshAccess()
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.reload()
        }
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            self?.tick()
        }
        reload()
    }

    /// Sample events (used to render README screenshots).
    func setPreview(_ sample: [Event]) {
        timer?.invalidate()
        access = .granted
        events = sample
        soonEvent = nil
    }

    func requestAccess() {
        store.requestFullAccessToEvents { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.refreshAccess()
                self?.reload()
            }
        }
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    func open(_ event: Event) {
        if let url = event.meetingURL {
            NSWorkspace.shared.open(url)
        } else if let cal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: cal, configuration: .init())
        }
    }

    // MARK: - Loading

    private func refreshAccess() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess, .authorized: access = .granted
        case .notDetermined: access = .notDetermined
        default: access = .denied
        }
    }

    func reload() {
        guard access == .granted else {
            events = []
            soonEvent = nil
            return
        }
        let cal = Calendar.current
        let startOfToday = cal.startOfDay(for: Date())
        guard let end = cal.date(byAdding: .day, value: 2, to: startOfToday) else { return }
        let predicate = store.predicateForEvents(withStart: startOfToday, end: end, calendars: nil)
        let now = Date()

        events = store.events(matching: predicate)
            .filter { $0.endDate > now && $0.status != .canceled }
            .map { e in
                Event(id: e.calendarItemIdentifier + "\(e.startDate.timeIntervalSince1970)",
                      title: e.title ?? "Untitled",
                      start: e.startDate,
                      end: e.endDate,
                      isAllDay: e.isAllDay,
                      color: Color(cgColor: e.calendar.cgColor ?? NSColor.systemBlue.cgColor),
                      location: e.location?.isEmpty == false ? e.location : nil,
                      meetingURL: Self.meetingLink(in: e))
            }
            .sorted { a, b in
                // Today before tomorrow; all-day first within a day.
                let da = cal.startOfDay(for: max(a.start, startOfToday)), db = cal.startOfDay(for: max(b.start, startOfToday))
                if da != db { return da < db }
                if a.isAllDay != b.isAllDay { return a.isAllDay }
                return a.start < b.start
            }
        tick()
    }

    private func tick() {
        let now = Date()
        if let first = events.first, first.end <= now { reload(); return }
        guard settings.meetingCountdown else {
            if soonEvent != nil { soonEvent = nil }
            return
        }
        let lead = TimeInterval(settings.meetingLeadMinutes * 60)
        let next = events.first { e in
            !e.isAllDay
                && e.start.timeIntervalSince(now) <= lead
                && now.timeIntervalSince(e.start) < 5 * 60
        }
        if next != soonEvent { soonEvent = next }
    }

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    private static let meetingHosts = ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com", "facetime.apple.com", "whereby.com"]

    /// Finds a Zoom / Meet / Teams / Webex link in the event.
    private static func meetingLink(in e: EKEvent) -> URL? {
        var candidates: [URL] = []
        if let u = e.url { candidates.append(u) }
        for text in [e.location, e.notes].compactMap({ $0 }) {
            let range = NSRange(text.startIndex..., in: text)
            detector?.enumerateMatches(in: text, range: range) { m, _, _ in
                if let u = m?.url { candidates.append(u) }
            }
        }
        return candidates.first { u in
            guard let host = u.host?.lowercased() else { return false }
            return meetingHosts.contains { host == $0 || host.hasSuffix("." + $0) }
        }
    }
}
