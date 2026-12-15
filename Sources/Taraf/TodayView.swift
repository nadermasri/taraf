import SwiftUI

struct TodayView: View {
    var body: some View {
        HStack(spacing: 18) {
            EventsColumn()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Rectangle()
                .fill(.white.opacity(0.08))
                .frame(width: 1)
                .padding(.vertical, 4)
            TodoColumn()
                .frame(width: 250)
        }
    }
}

// MARK: - Calendar

struct EventsColumn: View {
    @EnvironmentObject var calendar: CalendarService
    @EnvironmentObject var np: NowPlayingService

    var body: some View {
        switch calendar.viewAccess {
        case .notDetermined:
            permissionPrompt(text: "See your meetings here and get a countdown before they start.",
                             button: "Show my calendar") { calendar.requestAccess() }
        case .denied:
            permissionPrompt(text: "Taraf can't read your calendar. You can allow it in System Settings.",
                             button: "Open System Settings") { calendar.openPrivacySettings() }
        case .granted:
            if calendar.events.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(np.accent)
                    Text("Nothing else today or tomorrow")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(sections, id: \.title) { section in
                            Text(section.title.uppercased())
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white.opacity(0.35))
                                .padding(.top, section.title == sections.first?.title ? 0 : 6)
                            ForEach(section.events) { EventRow(event: $0) }
                        }
                    }
                }
            }
        }
    }

    private var sections: [(title: String, events: [CalendarService.Event])] {
        let cal = Calendar.current
        let today = calendar.events.filter { $0.start < cal.startOfDay(for: Date()).addingTimeInterval(86_400) }
        let tomorrow = calendar.events.filter { !today.contains($0) }
        return [("Today", today), ("Tomorrow", tomorrow)].filter { !$0.1.isEmpty }
    }

    private func permissionPrompt(text: String, button: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(np.accent)
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
            Button(action: action) {
                Text(button)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(np.accent))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct EventRow: View {
    @EnvironmentObject var calendar: CalendarService
    let event: CalendarService.Event
    @State private var hovering = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let live = event.start <= now && event.end > now && !event.isAllDay
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(event.color)
                    .frame(width: 3, height: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(event.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(timeText)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if !event.isAllDay {
                    Text(live ? "Now" : relative(event.start, now))
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(live ? event.color : .white.opacity(0.5))
                }
                if event.meetingURL != nil {
                    Button { calendar.open(event) } label: {
                        Label("Join", systemImage: "video.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(event.color.opacity(live ? 0.9 : 0.45)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(hovering ? 0.07 : 0)))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .onTapGesture { calendar.open(event) }
            .contextMenu {
                Button(event.meetingURL != nil ? "Join Meeting" : "Open in Calendar") { calendar.open(event) }
                Divider()
                Button("Hide This Event") {
                    withAnimation(.spring(response: 0.3)) { calendar.hide(event, wholeSeries: false) }
                }
                if event.isRecurring {
                    Button("Hide Every Event in This Series") {
                        withAnimation(.spring(response: 0.3)) { calendar.hide(event, wholeSeries: true) }
                    }
                }
            }
        }
    }

    private var timeText: String {
        if event.isAllDay { return "All day" }
        let f = Date.FormatStyle.dateTime.hour().minute()
        var s = "\(event.start.formatted(f)) – \(event.end.formatted(f))"
        if let loc = event.location, event.meetingURL == nil { s += " · \(loc)" }
        return s
    }

    private func relative(_ date: Date, _ now: Date) -> String {
        let mins = Int(date.timeIntervalSince(now) / 60)
        if mins < 60 { return "in \(max(mins, 1))m" }
        if mins < 60 * 12 { return "in \(mins / 60)h \(mins % 60)m" }
        return ""
    }
}

// MARK: - To-dos

struct TodoColumn: View {
    @EnvironmentObject var todos: TodoStore
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var vm: NotchViewModel
    @EnvironmentObject var np: NowPlayingService
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(focused ? np.accent : .white.opacity(0.4))
                TextField("Add a to-do", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .focused($focused)
                    .onSubmit {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { todos.add(draft) }
                        draft = ""
                    }
                    .onExitCommand { focused = false }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(focused ? 0.1 : 0.06)))
            .onChange(of: focused) { _, f in vm.isEditing = f }
            .onChange(of: vm.isExpanded) { _, open in if !open { focused = false } }

            if settings.syncReminders && todos.access != .granted && !todos.isPreview {
                Button {
                    if todos.access == .denied { todos.openPrivacySettings() } else { todos.requestAccess() }
                } label: {
                    Label("Sync with Reminders", systemImage: "arrow.triangle.2.circlepath")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(np.accent)
                }
                .buttonStyle(.plain)
            }

            if todos.items.isEmpty {
                Text("Nothing on your list")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.35))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 2) {
                        ForEach(todos.items) { TodoRow(todo: $0) }
                    }
                }
                if todos.items.contains(where: \.done) {
                    Button("Clear finished") {
                        withAnimation(.spring(response: 0.3)) { todos.clearDone() }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.4))
                }
            }
        }
    }
}

struct TodoRow: View {
    @EnvironmentObject var todos: TodoStore
    @EnvironmentObject var np: NowPlayingService
    let todo: TodoStore.Todo
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { todos.toggle(todo) }
            } label: {
                Image(systemName: todo.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13))
                    .foregroundStyle(todo.done ? np.accent : .white.opacity(0.5))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)

            Text(todo.text)
                .font(.system(size: 12))
                .strikethrough(todo.done, color: .white.opacity(0.4))
                .foregroundStyle(.white.opacity(todo.done ? 0.35 : 0.85))
                .lineLimit(1)
            Spacer(minLength: 0)
            if hovering {
                Button {
                    withAnimation(.spring(response: 0.3)) { todos.remove(todo) }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(hovering ? 0.06 : 0)))
        .onHover { hovering = $0 }
    }
}
