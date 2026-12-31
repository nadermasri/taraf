import AppKit
import Combine
import EventKit
import SwiftUI

/// Today's and tomorrow's events from the Calendar app (iCloud, Google, Exchange…)
/// and from calendars added by link.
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
        /// Same for every occurrence of a repeating event.
        var seriesID = ""
        var isRecurring = false
    }

    @Published private(set) var access: Access = .notDetermined
    @Published private(set) var events: [Event] = []
    /// The next timed event if it starts soon (or just started): drives the closed-notch countdown.
    @Published private(set) var soonEvent: Event?

    /// Calendar-app accounts and their calendars, for Settings.
    struct Account: Identifiable {
        let id: String
        let title: String
        let calendars: [Cal]
    }
    struct Cal: Identifiable {
        let id: String
        let title: String
        let color: Color
    }
    @Published private(set) var accounts: [Account] = []

    enum FeedStatus: Equatable { case loading, ok(Int), failed(String) }
    @Published private(set) var feedStatus: [UUID: FeedStatus] = [:]
    private var feedText: [UUID: String] = [:]
    private var feedTimer: Timer?
    private var watching = Set<AnyCancellable>()

    /// What the Today tab shows: asks for permission only when the Calendar app is the only source.
    var viewAccess: Access {
        if !settings.useSystemCalendars || !settings.calendarFeeds.isEmpty { return .granted }
        return access
    }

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
        feedTimer = Timer.scheduledTimer(withTimeInterval: 15 * 60, repeats: true) { [weak self] _ in
            self?.refreshFeeds()
        }
        settings.$useSystemCalendars.combineLatest(settings.$hiddenCalendarIDs,
                                                   settings.$hideDeclinedEvents, settings.$hideCancelledEvents)
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reload() }
            .store(in: &watching)
        settings.$calendarFeeds
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] feeds in
                guard let self else { return }
                // Forget removed feeds, fetch new ones.
                let ids = Set(feeds.map(\.id))
                self.feedText = self.feedText.filter { ids.contains($0.key) }
                self.feedStatus = self.feedStatus.filter { ids.contains($0.key) }
                for f in feeds where self.feedText[f.id] == nil { self.fetch(f) }
                self.reload()
            }
            .store(in: &watching)
        reload()
        refreshFeeds()
    }

    /// Sample events (used to render README screenshots).
    func setPreview(_ sample: [Event]) {
        timer?.invalidate()
        access = .granted
        events = sample
        soonEvent = nil
    }

    func requestAccess() {
        let restoreWindow = WindowFocus.holdDuringPrompt()
        store.requestFullAccessToEvents { [weak self] _, _ in
            DispatchQueue.main.async {
                restoreWindow()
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
        let cal = Calendar.current
        let startOfToday = cal.startOfDay(for: Date())
        guard let end = cal.date(byAdding: .day, value: 2, to: startOfToday) else { return }
        let now = Date()
        var found: [Event] = []

        if access == .granted {
            loadAccounts()
            if settings.useSystemCalendars {
                let hidden = Set(settings.hiddenCalendarIDs)
                let shown = store.calendars(for: .event).filter { !hidden.contains($0.calendarIdentifier) }
                if !shown.isEmpty {
                    let predicate = store.predicateForEvents(withStart: startOfToday, end: end, calendars: shown)
                    found += store.events(matching: predicate)
                        .filter { e in
                            if e.status == .canceled { return false }
                            if settings.hideCancelledEvents && Self.looksCancelled(e.title) { return false }
                            if settings.hideDeclinedEvents && Self.youDeclined(e) { return false }
                            return true
                        }
                        .map { e in
                            Event(id: e.calendarItemIdentifier + "\(e.startDate.timeIntervalSince1970)",
                                  title: e.title ?? "Untitled",
                                  start: e.startDate,
                                  end: e.endDate,
                                  isAllDay: e.isAllDay,
                                  color: Color(cgColor: e.calendar.cgColor ?? NSColor.systemBlue.cgColor),
                                  location: e.location?.isEmpty == false ? e.location : nil,
                                  meetingURL: Self.meetingLink(url: e.url, texts: [e.location, e.notes]),
                                  seriesID: "cal:" + e.calendarItemIdentifier,
                                  isRecurring: e.hasRecurrenceRules || e.isDetached)
                        }
                }
            }
        }

        for feed in settings.calendarFeeds {
            guard let text = feedText[feed.id] else { continue }
            found += ICSParser.occurrences(in: text, from: startOfToday, to: end)
                .filter { !(settings.hideCancelledEvents && Self.looksCancelled($0.title)) }
                .map { o in
                Event(id: feed.id.uuidString + o.uid + "\(o.start.timeIntervalSince1970)",
                      title: o.title,
                      start: o.start,
                      end: o.end,
                      isAllDay: o.isAllDay,
                      color: feed.color,
                      location: o.location,
                      meetingURL: Self.meetingLink(url: o.url, texts: [o.location, o.notes]),
                      seriesID: "feed:" + feed.id.uuidString + o.uid,
                      isRecurring: o.isRecurring)
            }
        }

        let hiddenKeys = Set(settings.hiddenEventKeys)
        events = found
            .filter { $0.end > now }
            .filter { !hiddenKeys.contains("event:" + $0.id) && !hiddenKeys.contains("series:" + $0.seriesID) }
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

    // MARK: - Calendar-app accounts

    private func loadAccounts() {
        let grouped = Dictionary(grouping: store.calendars(for: .event)) { $0.source.sourceIdentifier }
        accounts = grouped.compactMap { id, cals in
            guard let source = cals.first?.source else { return nil }
            return Account(id: id, title: Self.accountTitle(source),
                           calendars: cals.sorted { $0.title < $1.title }.map {
                               Cal(id: $0.calendarIdentifier, title: $0.title,
                                   color: Color(cgColor: $0.cgColor ?? NSColor.systemBlue.cgColor))
                           })
        }
        .sorted { $0.title < $1.title }
    }

    private static func accountTitle(_ s: EKSource) -> String {
        switch s.sourceType {
        case .local: return "On My Mac"
        case .subscribed: return "Subscribed"
        case .birthdays: return "Other"
        default: return s.title
        }
    }

    /// Opens System Settings → Internet Accounts, where Google, Outlook, Yahoo and iCloud are added.
    func openInternetAccounts() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Calendars added by link

    /// webcal:// → https://, and tidies pasted spaces.
    static func normalised(_ link: String) -> URL? {
        var s = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.lowercased().hasPrefix("webcal://") { s = "https://" + s.dropFirst(9) }
        if s.lowercased().hasPrefix("webcals://") { s = "https://" + s.dropFirst(10) }
        guard let url = URL(string: s), url.scheme == "https" || url.scheme == "http", url.host != nil else { return nil }
        return url
    }

    /// Checks a pasted link and adds it. Calls back with an error message if it isn't a calendar.
    func addFeed(link: String, name: String, completion: @escaping (String?) -> Void) {
        guard let url = Self.normalised(link) else {
            completion("That doesn't look like a calendar link. It usually starts with https:// or webcal:// and ends in .ics.")
            return
        }
        download(url) { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(let message):
                completion(message)
            case .success(let text):
                let trimmed = name.trimmingCharacters(in: .whitespaces)
                let feed = CalendarFeed(name: trimmed.isEmpty ? (Self.calendarName(in: text) ?? url.host ?? "Calendar") : trimmed,
                                        url: url.absoluteString,
                                        colorIndex: self.settings.calendarFeeds.count)
                self.feedText[feed.id] = text
                self.feedStatus[feed.id] = .ok(text.components(separatedBy: "BEGIN:VEVENT").count - 1)
                self.settings.calendarFeeds.append(feed)
                completion(nil)
            }
        }
    }

    func removeFeed(_ feed: CalendarFeed) {
        settings.calendarFeeds.removeAll { $0.id == feed.id }
    }

    func refreshFeeds() {
        for f in settings.calendarFeeds { fetch(f) }
    }

    private func fetch(_ feed: CalendarFeed) {
        guard let url = URL(string: feed.url) else { return }
        if feedText[feed.id] == nil { feedStatus[feed.id] = .loading }
        download(url) { [weak self] result in
            guard let self, self.settings.calendarFeeds.contains(where: { $0.id == feed.id }) else { return }
            switch result {
            case .success(let text):
                self.feedText[feed.id] = text
                self.feedStatus[feed.id] = .ok(text.components(separatedBy: "BEGIN:VEVENT").count - 1)
                self.reload()
            case .failure(let message):
                // Keep showing the last good copy if there is one.
                if self.feedText[feed.id] == nil { self.feedStatus[feed.id] = .failed(message) }
            }
        }
    }

    private enum Download { case success(String), failure(String) }

    private func download(_ url: URL, done: @escaping (Download) -> Void) {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("Taraf", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { data, response, error in
            let result: Download
            if let error {
                result = .failure("Couldn't reach the calendar: \(error.localizedDescription)")
            } else if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                result = .failure(http.statusCode == 404 || http.statusCode == 403
                    ? "The calendar wasn't found. The link may have been reset or made private."
                    : "The calendar server answered with error \(http.statusCode).")
            } else if let data, let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1),
                      text.contains("BEGIN:VCALENDAR") {
                result = .success(text)
            } else {
                result = .failure("That link opens a web page, not a calendar file. Look for the link labelled iCal or .ics.")
            }
            DispatchQueue.main.async { done(result) }
        }.resume()
    }

    private static func calendarName(in text: String) -> String? {
        for line in text.split(whereSeparator: \.isNewline) where line.hasPrefix("X-WR-CALNAME:") {
            let name = line.dropFirst(13).trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? nil : ICSParser.unescape(name)
        }
        return nil
    }

    // MARK: - Cleaning up

    /// Google and Outlook often keep a cancelled meeting but rename it "Canceled: …".
    static func looksCancelled(_ title: String?) -> Bool {
        let t = (title ?? "").lowercased()
        return ["canceled:", "cancelled:", "canceled event:", "cancelled event:"].contains { t.hasPrefix($0) }
    }

    /// True when you are invited and answered No.
    private static func youDeclined(_ e: EKEvent) -> Bool {
        e.attendees?.first(where: \.isCurrentUser)?.participantStatus == .declined
    }

    func hide(_ event: Event, wholeSeries: Bool) {
        let key = wholeSeries ? "series:" + event.seriesID : "event:" + event.id
        guard !settings.hiddenEventKeys.contains(key) else { return }
        settings.hiddenEventKeys.append(key)
        reload()
    }

    func showHiddenEvents() {
        settings.hiddenEventKeys = []
        reload()
    }

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    private static let meetingHosts = ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com", "facetime.apple.com", "whereby.com"]

    /// Finds a Zoom / Meet / Teams / Webex link in the event.
    private static func meetingLink(url: URL?, texts: [String?]) -> URL? {
        var candidates: [URL] = []
        if let url { candidates.append(url) }
        for text in texts.compactMap({ $0 }) {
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
