import Foundation

/// Reads iCalendar (.ics) feeds — Google's "secret address", Outlook's published
/// calendars, school and sports calendars — and lists the events in a date range,
/// including repeating ones.
enum ICSParser {
    struct Occurrence: Equatable {
        let uid: String
        let title: String
        let start: Date
        let end: Date
        let isAllDay: Bool
        let location: String?
        let notes: String?
        let url: URL?
        let isRecurring: Bool
    }

    /// Every event that overlaps `from..<to`.
    static func occurrences(in text: String, from: Date, to: Date) -> [Occurrence] {
        let lines = unfold(text)
        let zones = timeZones(in: lines)
        var masters: [Event] = []
        var overrides: [Event] = []
        var current: [Property]?
        var depth = 0   // nested blocks inside a VEVENT (VALARM)

        for line in lines {
            if line == "BEGIN:VEVENT" { current = []; depth = 0; continue }
            guard current != nil else { continue }
            if line.hasPrefix("BEGIN:") { depth += 1; continue }
            if line.hasPrefix("END:") && line != "END:VEVENT" { depth -= 1; continue }
            if line == "END:VEVENT" {
                if let e = Event(current!, zones: zones) {
                    if e.recurrenceID != nil { overrides.append(e) } else { masters.append(e) }
                }
                current = nil
                continue
            }
            if depth == 0, let p = Property(line) { current!.append(p) }
        }

        // Moved or edited single occurrences of a repeating event replace the original slot.
        var replaced: [String: Set<Date>] = [:]
        for o in overrides { replaced[o.uid, default: []].insert(o.recurrenceID!) }

        var result: [Occurrence] = []
        for e in masters + overrides where !e.cancelled {
            for start in e.starts(from: from, to: to) {
                if e.recurrenceID == nil, replaced[e.uid]?.contains(start) == true { continue }
                result.append(Occurrence(uid: e.uid, title: e.title, start: start,
                                         end: start.addingTimeInterval(e.duration),
                                         isAllDay: e.isAllDay, location: e.location,
                                         notes: e.notes, url: e.url,
                                         isRecurring: e.rule != nil || e.recurrenceID != nil))
            }
        }
        return result.sorted { $0.start < $1.start }
    }

    // MARK: - Lines and properties

    private static func unfold(_ text: String) -> [String] {
        var out: [String] = []
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: true) {
            if let first = raw.first, first == " " || first == "\t", !out.isEmpty {
                out[out.count - 1] += raw.dropFirst()
            } else {
                out.append(String(raw))
            }
        }
        return out
    }

    struct Property {
        let name: String
        let params: [String: String]
        let value: String

        init?(_ line: String) {
            // The value starts at the first ':' that is not inside quotes.
            var inQuotes = false
            var split: String.Index?
            for i in line.indices {
                let c = line[i]
                if c == "\"" { inQuotes.toggle() }
                if c == ":" && !inQuotes { split = i; break }
            }
            guard let split else { return nil }
            let head = line[..<split].split(separator: ";").map(String.init)
            guard let n = head.first else { return nil }
            name = n.uppercased()
            var ps: [String: String] = [:]
            for p in head.dropFirst() {
                let kv = p.split(separator: "=", maxSplits: 1).map(String.init)
                if kv.count == 2 { ps[kv[0].uppercased()] = kv[1].trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
            }
            params = ps
            value = String(line[line.index(after: split)...])
        }
    }

    // MARK: - Time zones

    /// TZID → zone. Uses the name when it is a real zone (Google), common Windows names
    /// (Outlook), and otherwise the offset written in the feed's VTIMEZONE block.
    private static func timeZones(in lines: [String]) -> [String: TimeZone] {
        var zones: [String: TimeZone] = [:]
        var tzid: String?
        var inStandard = false
        for line in lines {
            if line == "BEGIN:VTIMEZONE" { tzid = nil }
            else if line.hasPrefix("TZID:"), tzid == nil { tzid = String(line.dropFirst(5)) }
            else if line == "BEGIN:STANDARD" { inStandard = true }
            else if line == "END:STANDARD" { inStandard = false }
            else if inStandard, line.hasPrefix("TZOFFSETTO:"), let id = tzid, zones[id] == nil,
                    let secs = offsetSeconds(String(line.dropFirst(11))) {
                zones[id] = TimeZone(secondsFromGMT: secs)
            }
        }
        return zones
    }

    private static func offsetSeconds(_ s: String) -> Int? {
        let sign = s.hasPrefix("-") ? -1 : 1
        let digits = s.filter(\.isNumber)
        guard digits.count >= 4, let h = Int(digits.prefix(2)), let m = Int(digits.dropFirst(2).prefix(2)) else { return nil }
        return sign * (h * 3600 + m * 60)
    }

    private static let windowsZones: [String: String] = [
        "Pacific Standard Time": "America/Los_Angeles", "Mountain Standard Time": "America/Denver",
        "Central Standard Time": "America/Chicago", "Eastern Standard Time": "America/New_York",
        "GMT Standard Time": "Europe/London", "Greenwich Standard Time": "Atlantic/Reykjavik",
        "W. Europe Standard Time": "Europe/Berlin", "Romance Standard Time": "Europe/Paris",
        "Central Europe Standard Time": "Europe/Budapest", "Central European Standard Time": "Europe/Warsaw",
        "E. Europe Standard Time": "Europe/Chisinau", "GTB Standard Time": "Europe/Athens",
        "FLE Standard Time": "Europe/Kiev", "Turkey Standard Time": "Europe/Istanbul",
        "Middle East Standard Time": "Asia/Beirut", "Egypt Standard Time": "Africa/Cairo",
        "Israel Standard Time": "Asia/Jerusalem", "Jordan Standard Time": "Asia/Amman",
        "Syria Standard Time": "Asia/Damascus", "Arab Standard Time": "Asia/Riyadh",
        "Arabian Standard Time": "Asia/Dubai", "Russian Standard Time": "Europe/Moscow",
        "India Standard Time": "Asia/Kolkata", "China Standard Time": "Asia/Shanghai",
        "Singapore Standard Time": "Asia/Singapore", "Tokyo Standard Time": "Asia/Tokyo",
        "AUS Eastern Standard Time": "Australia/Sydney", "UTC": "UTC",
    ]

    static func zone(_ id: String?, _ zones: [String: TimeZone]) -> TimeZone? {
        guard let id else { return nil }
        if let tz = TimeZone(identifier: id) { return tz }
        if let mapped = windowsZones[id], let tz = TimeZone(identifier: mapped) { return tz }
        return zones[id]
    }

    // MARK: - Dates

    /// Parses DATE ("20261215") and DATE-TIME ("20261215T090000", optional "Z").
    static func date(_ value: String, tz: TimeZone?) -> (date: Date, allDay: Bool)? {
        let v = value.trimmingCharacters(in: .whitespaces)
        var c = DateComponents()
        let digits = Array(v)
        func num(_ a: Int, _ n: Int) -> Int? {
            guard digits.count >= a + n else { return nil }
            return Int(String(digits[a..<(a + n)]))
        }
        guard let y = num(0, 4), let mo = num(4, 2), let d = num(6, 2) else { return nil }
        c.year = y; c.month = mo; c.day = d
        var cal = Calendar(identifier: .gregorian)
        if v.count == 8 {
            cal.timeZone = .current
            return cal.date(from: c).map { ($0, true) }
        }
        guard digits.count >= 15, digits[8] == "T", let h = num(9, 2), let mi = num(11, 2), let s = num(13, 2) else { return nil }
        c.hour = h; c.minute = mi; c.second = s
        cal.timeZone = v.hasSuffix("Z") ? TimeZone(identifier: "UTC")! : (tz ?? .current)
        return cal.date(from: c).map { ($0, false) }
    }

    /// "PT1H30M", "P1D", "-PT15M" → seconds.
    static func duration(_ s: String) -> TimeInterval? {
        var total: Double = 0, number = "", inTime = false
        let negative = s.hasPrefix("-")
        for ch in s {
            switch ch {
            case "0"..."9": number.append(ch)
            case "T": inTime = true
            case "W": total += (Double(number) ?? 0) * 604_800; number = ""
            case "D": total += (Double(number) ?? 0) * 86_400; number = ""
            case "H" where inTime: total += (Double(number) ?? 0) * 3_600; number = ""
            case "M" where inTime: total += (Double(number) ?? 0) * 60; number = ""
            case "S" where inTime: total += Double(number) ?? 0; number = ""
            default: break
            }
        }
        return negative ? -total : total
    }

    static func unescape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\n", with: "\n").replacingOccurrences(of: "\\N", with: "\n")
            .replacingOccurrences(of: "\\,", with: ",").replacingOccurrences(of: "\\;", with: ";")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }

    // MARK: - Events and repeats

    struct Event {
        let uid: String
        let title: String
        let start: Date
        let duration: TimeInterval
        let isAllDay: Bool
        let tz: TimeZone
        let location: String?
        let notes: String?
        let url: URL?
        let cancelled: Bool
        let rule: [String: String]?
        let exdates: Set<Date>
        let recurrenceID: Date?

        init?(_ props: [Property], zones: [String: TimeZone]) {
            func first(_ n: String) -> Property? { props.first { $0.name == n } }
            guard let ds = first("DTSTART"),
                  let start = ICSParser.date(ds.value, tz: ICSParser.zone(ds.params["TZID"], zones)) else { return nil }
            let tz = ICSParser.zone(ds.params["TZID"], zones) ?? .current
            self.start = start.date
            isAllDay = start.allDay || ds.params["VALUE"] == "DATE"
            self.tz = isAllDay ? .current : tz
            uid = first("UID")?.value ?? UUID().uuidString
            title = first("SUMMARY").map { ICSParser.unescape($0.value) } ?? "Untitled"
            location = first("LOCATION").map { ICSParser.unescape($0.value) }.flatMap { $0.isEmpty ? nil : $0 }
            notes = first("DESCRIPTION").map { ICSParser.unescape($0.value) }
            url = first("URL").flatMap { URL(string: $0.value) }
            cancelled = first("STATUS")?.value.uppercased() == "CANCELLED"

            if let de = first("DTEND"), let end = ICSParser.date(de.value, tz: ICSParser.zone(de.params["TZID"], zones)) {
                duration = max(0, end.date.timeIntervalSince(start.date))
            } else if let d = first("DURATION").flatMap({ ICSParser.duration($0.value) }) {
                duration = max(0, d)
            } else {
                duration = isAllDay ? 86_400 : 0
            }

            rule = first("RRULE").map { r in
                var out: [String: String] = [:]
                for part in r.value.split(separator: ";") {
                    let kv = part.split(separator: "=", maxSplits: 1).map(String.init)
                    if kv.count == 2 { out[kv[0].uppercased()] = kv[1].uppercased() }
                }
                return out
            }
            var ex = Set<Date>()
            for p in props where p.name == "EXDATE" {
                for v in p.value.split(separator: ",") {
                    if let d = ICSParser.date(String(v), tz: ICSParser.zone(p.params["TZID"], zones)) { ex.insert(d.date) }
                }
            }
            exdates = ex
            recurrenceID = first("RECURRENCE-ID").flatMap {
                ICSParser.date($0.value, tz: ICSParser.zone($0.params["TZID"], zones))?.date
            }
        }

        /// Start times of the occurrences that overlap `from..<to`.
        func starts(from: Date, to: Date) -> [Date] {
            let overlaps = { (s: Date) in s < to && s.addingTimeInterval(max(duration, 1)) > from }
            guard let rule, recurrenceID == nil else { return overlaps(start) ? [start] : [] }

            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = tz
            cal.firstWeekday = 2   // weeks start on Monday unless WKST says otherwise
            if rule["WKST"] == "SU" { cal.firstWeekday = 1 }

            let freq = rule["FREQ"] ?? "DAILY"
            let interval = max(1, Int(rule["INTERVAL"] ?? "1") ?? 1)
            let count = rule["COUNT"].flatMap { Int($0) }
            let until = rule["UNTIL"].flatMap { ICSParser.date($0, tz: tz)?.date }
                .map { ICSParser.date(rule["UNTIL"]!, tz: tz)!.allDay ? $0.addingTimeInterval(86_399) : $0 }
            let byDay = rule["BYDAY"]?.split(separator: ",").map(String.init) ?? []
            let byMonthDay = rule["BYMONTHDAY"]?.split(separator: ",").compactMap { Int($0) } ?? []
            let byMonth = rule["BYMONTH"]?.split(separator: ",").compactMap { Int($0) } ?? []
            let time = cal.dateComponents([.hour, .minute, .second], from: start)

            func at(_ day: Date) -> Date? {
                var c = cal.dateComponents([.year, .month, .day], from: day)
                c.hour = time.hour; c.minute = time.minute; c.second = time.second
                return cal.date(from: c)
            }

            /// Candidate days inside one period (a day, week, month or year).
            func days(inPeriodStarting p: Date) -> [Date] {
                switch freq {
                case "DAILY":
                    guard !byDay.isEmpty else { return [p] }
                    return byDay.contains(weekdayCode(p)) ? [p] : []
                case "WEEKLY":
                    let codes = byDay.isEmpty ? [weekdayCode(start)] : byDay
                    return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: p) }
                        .filter { codes.contains(weekdayCode($0)) }
                case "MONTHLY":
                    return daysInMonth(p)
                case "YEARLY":
                    let months = byMonth.isEmpty ? [cal.component(.month, from: start)] : byMonth
                    return months.flatMap { m -> [Date] in
                        var c = cal.dateComponents([.year], from: p); c.month = m; c.day = 1
                        guard let first = cal.date(from: c) else { return [] }
                        if byDay.isEmpty && byMonthDay.isEmpty {
                            c.day = cal.component(.day, from: start)
                            return cal.date(from: c).map { [$0] } ?? []
                        }
                        return daysInMonth(first)
                    }
                default:
                    return []
                }
            }

            func daysInMonth(_ monthStart: Date) -> [Date] {
                guard let range = cal.range(of: .day, in: .month, for: monthStart) else { return [] }
                let all = range.compactMap { d -> Date? in
                    var c = cal.dateComponents([.year, .month], from: monthStart); c.day = d
                    return cal.date(from: c)
                }
                if !byMonthDay.isEmpty {
                    return byMonthDay.compactMap { n in n > 0 ? all[safe: n - 1] : all[safe: all.count + n] }
                }
                if !byDay.isEmpty {
                    var out: [Date] = []
                    for code in byDay {
                        let wd = String(code.suffix(2))
                        let matching = all.filter { weekdayCode($0) == wd }
                        if let n = Int(code.dropLast(2)), n != 0 {
                            if let d = n > 0 ? matching[safe: n - 1] : matching[safe: matching.count + n] { out.append(d) }
                        } else {
                            out += matching
                        }
                    }
                    return out.sorted()
                }
                var c = cal.dateComponents([.year, .month], from: monthStart)
                c.day = cal.component(.day, from: start)
                // Skip months that don't have that day (the 31st), as the standard says.
                guard let d = cal.date(from: c), cal.component(.month, from: d) == c.month else { return [] }
                return [d]
            }

            // Walk period by period from the first occurrence.
            let unit: Calendar.Component = freq == "DAILY" ? .day : freq == "WEEKLY" ? .weekOfYear : freq == "MONTHLY" ? .month : .year
            var period: Date = {
                switch unit {
                case .weekOfYear: return cal.dateInterval(of: .weekOfYear, for: start)?.start ?? start
                case .month: return cal.dateInterval(of: .month, for: start)?.start ?? start
                case .year: return cal.dateInterval(of: .year, for: start)?.start ?? start
                default: return cal.startOfDay(for: start)
                }
            }()

            // Without COUNT, jump close to the window instead of walking from years ago.
            if count == nil, let lead = cal.date(byAdding: .day, value: -400, to: from), lead > period,
               let gap = cal.dateComponents([unit], from: period, to: lead).value(for: unit), gap > interval,
               let jumped = cal.date(byAdding: unit, value: gap / interval * interval, to: period) {
                period = jumped
            }

            var found: [Date] = []
            var emitted = 0
            var steps = 0
            while steps < 50_000 {
                steps += 1
                for day in days(inPeriodStarting: period) {
                    guard let s = at(day), s >= start else { continue }
                    if let until, s > until { return found }
                    if s >= to { return found }
                    emitted += 1
                    if let count, emitted > count { return found }
                    if !exdates.contains(s), overlaps(s) { found.append(s) }
                }
                guard let next = cal.date(byAdding: unit, value: interval, to: period) else { break }
                period = next
            }
            return found
        }

        private func weekdayCode(_ d: Date) -> String {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = tz
            return ["SU", "MO", "TU", "WE", "TH", "FR", "SA"][cal.component(.weekday, from: d) - 1]
        }
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
