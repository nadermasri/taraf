import SwiftUI

/// Settings → Calendar: where events come from, which calendars show, and meeting countdowns.
struct CalendarPane: View {
    @EnvironmentObject var settings: AppSettings
    @ObservedObject var calendar: CalendarService
    @State private var addingLink = false

    var body: some View {
        Form {
            Section {
                ConnectRow(icon: "g.circle.fill", tint: .blue, title: "Google Calendar",
                           detail: "Sign in with your Google account through macOS.",
                           button: "Connect…") { calendar.openInternetAccounts() }
                ConnectRow(icon: "envelope.circle.fill", tint: .cyan, title: "Outlook, Microsoft 365 or Exchange",
                           detail: "Work or personal Microsoft accounts.",
                           button: "Connect…") { calendar.openInternetAccounts() }
                ConnectRow(icon: "icloud.circle.fill", tint: .gray, title: "iCloud, Yahoo and others",
                           detail: "Any account macOS supports.",
                           button: "Connect…") { calendar.openInternetAccounts() }
                ConnectRow(icon: "link.circle.fill", tint: .orange, title: "Any calendar by link",
                           detail: "Paste an iCal (.ics) link. No sign-in needed.",
                           button: "Add Link…") { addingLink = true }
            } header: {
                Text("Connect a calendar")
            } footer: {
                Text("Accounts are added in System Settings → Internet Accounts. Turn on Calendars for the account, and its events show up here, in the Calendar app and on your other devices. Taraf never sees your password.")
                    .footnoteStyle()
            }

            Section {
                Toggle("Show events from the Calendar app", isOn: $settings.useSystemCalendars)
                if settings.useSystemCalendars {
                    switch calendar.access {
                    case .notDetermined:
                        Button("Allow Calendar Access…") { calendar.requestAccess() }
                    case .denied:
                        Button("Open Privacy Settings…") { calendar.openPrivacySettings() }
                    case .granted:
                        EmptyView()
                    }
                }
            } header: {
                Text("Calendar app")
            } footer: {
                if settings.useSystemCalendars && calendar.access == .granted {
                    Text("Untick calendars you don't want in the notch, like Holidays or Birthdays.")
                    .footnoteStyle()
                }
            }

            if settings.useSystemCalendars && calendar.access == .granted {
                ForEach(calendar.accounts) { account in
                    Section(account.title) {
                        ForEach(account.calendars) { cal in
                            Toggle(isOn: shown(cal.id)) {
                                HStack(spacing: 8) {
                                    Circle().fill(cal.color).frame(width: 10, height: 10)
                                    Text(cal.title)
                                }
                            }
                        }
                    }
                }
            }

            Section {
                if settings.calendarFeeds.isEmpty {
                    Text("None yet. Use **Add Link…** above.")
                        .foregroundStyle(.secondary)
                }
                ForEach(settings.calendarFeeds) { feed in
                    HStack(spacing: 8) {
                        Circle().fill(feed.color).frame(width: 10, height: 10)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(feed.name)
                            status(feed).font(.caption)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            calendar.removeFeed(feed)
                        } label: {
                            Image(systemName: "minus.circle.fill").foregroundStyle(.red)
                        }
                        .buttonStyle(.plain)
                        .help("Remove this calendar")
                    }
                }
            } header: {
                Text("Added by link")
            } footer: {
                if !settings.calendarFeeds.isEmpty {
                    Text("Refreshed every 15 minutes. Linked calendars are read-only. Keep private links to yourself: anyone with one can see that calendar.")
                    .footnoteStyle()
                }
            }

            Section {
                Toggle("Hide meetings I declined", isOn: $settings.hideDeclinedEvents)
                Toggle("Hide cancelled meetings", isOn: $settings.hideCancelledEvents)
                if !settings.hiddenEventKeys.isEmpty {
                    LabeledContent("Hidden by you") {
                        HStack {
                            Text("\(settings.hiddenEventKeys.count)")
                                .foregroundStyle(.secondary)
                            Button("Show All Again") { calendar.showHiddenEvents() }
                        }
                    }
                }
            } header: {
                Text("Clean up")
            } footer: {
                Text("Google and Outlook sometimes keep cancelled meetings, renamed “Canceled: …”, or repeat meetings you declined. Right-click an event in the notch to hide it, or hide every event in its series.").footnoteStyle()
            }

            Section("Meetings") {
                Toggle("Count down to meetings in the closed notch", isOn: $settings.meetingCountdown)
                Stepper("Start \(settings.meetingLeadMinutes) min before", value: $settings.meetingLeadMinutes, in: 1...30)
                    .disabled(!settings.meetingCountdown)
            }
        }
        .sheet(isPresented: $addingLink) {
            AddCalendarLinkSheet(calendar: calendar)
        }
    }

    private func shown(_ id: String) -> Binding<Bool> {
        Binding(
            get: { !settings.hiddenCalendarIDs.contains(id) },
            set: { on in
                if on { settings.hiddenCalendarIDs.removeAll { $0 == id } }
                else if !settings.hiddenCalendarIDs.contains(id) { settings.hiddenCalendarIDs.append(id) }
            }
        )
    }

    @ViewBuilder private func status(_ feed: CalendarFeed) -> some View {
        switch calendar.feedStatus[feed.id] {
        case .loading, nil: Text("Loading…").foregroundStyle(.secondary)
        case .ok(let n): Text("\(n) events").foregroundStyle(.secondary)
        case .failed(let message): Text(message).foregroundStyle(.red)
        }
    }
}

private struct ConnectRow: View {
    let icon: String
    let tint: Color
    let title: String
    let detail: String
    let button: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundStyle(tint)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button(button, action: action)
        }
    }
}

private struct AddCalendarLinkSheet: View {
    @ObservedObject var calendar: CalendarService
    @Environment(\.dismiss) private var dismiss
    @State private var link = ""
    @State private var name = ""
    @State private var error: String?
    @State private var checking = false
    @State private var help: Help = .google

    enum Help: String, CaseIterable, Identifiable {
        case google = "Google", outlook = "Outlook", icloud = "iCloud", other = "Other"
        var id: String { rawValue }

        var steps: [String] {
            switch self {
            case .google:
                return ["Open calendar.google.com on a computer.",
                        "Next to the calendar on the left, click ⋮ → Settings and sharing.",
                        "Scroll to Integrate calendar and copy Secret address in iCal format."]
            case .outlook:
                return ["Open outlook.com or Outlook on the web → Settings → Calendar → Shared calendars.",
                        "Under Publish a calendar, pick the calendar and Can view all details, then Publish.",
                        "Copy the ICS link."]
            case .icloud:
                return ["Open the Calendar app on your iPhone or Mac.",
                        "Share the calendar and turn on Public Calendar.",
                        "Copy the link it shows (it starts with webcal://)."]
            case .other:
                return ["Look for Subscribe, Export, iCal or .ics on the calendar's website.",
                        "Copy that link. School, sports and holiday calendars usually have one."]
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add a calendar by link")
                .font(.title3.weight(.semibold))

            Form {
                TextField("Link", text: $link, prompt: Text("https://… or webcal://…"))
                TextField("Name", text: $name, prompt: Text("Optional, taken from the calendar"))
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(height: 110)

            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Where do I find the link?").font(.callout.weight(.semibold))
                    Spacer()
                    Picker("", selection: $help) {
                        ForEach(Help.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 260)
                }
                ForEach(Array(help.steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(i + 1)")
                            .font(.caption.weight(.bold))
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(.quaternary))
                        Text(step).font(.callout).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.5)))

            HStack {
                if checking { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add Calendar") {
                    checking = true
                    error = nil
                    calendar.addFeed(link: link, name: name) { message in
                        checking = false
                        if let message { error = message } else { dismiss() }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(link.trimmingCharacters(in: .whitespaces).isEmpty || checking)
            }
        }
        .padding(20)
        .frame(width: 500)
    }
}

extension View {
    /// Section notes read left to right like the rest of Settings.
    func footnoteStyle() -> some View {
        multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
    }
}
