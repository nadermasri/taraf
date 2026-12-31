import SwiftUI
import ServiceManagement

final class SettingsWindowController {
    static let shared = SettingsWindowController()
    private var window: NSWindow?
    /// Set by NotchController so Settings can show your Reminders lists.
    var todos: TodoStore?
    var calendar: CalendarService?

    /// Which page Settings shows; lets the notch open a specific page.
    let nav = SettingsNav()

    func show(_ pane: SettingsView.Pane? = nil) {
        if let pane { nav.pane = pane }
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(todos: todos ?? TodoStore(preview: []), calendar: calendar ?? CalendarService(), nav: nav)
                .environmentObject(AppSettings.shared))
            let w = NSWindow(contentViewController: host)
            w.title = "Taraf Settings"
            w.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.toolbarStyle = .unified
            w.isReleasedWhenClosed = false
            w.setContentSize(NSSize(width: 720, height: 520))
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

final class SettingsNav: ObservableObject {
    @Published var pane: SettingsView.Pane? = .general
}

struct SettingsView: View {
    enum Pane: String, CaseIterable, Identifiable {
        case general = "General"
        case appearance = "Appearance"
        case tabs = "Tabs"
        case shortcuts = "Keyboard Shortcuts"
        case popups = "Pop-ups"
        case calendar = "Calendar"
        case todos = "To-dos"
        case music = "Music"
        case about = "About"

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .general: return "gearshape.fill"
            case .appearance: return "paintpalette.fill"
            case .tabs: return "square.grid.2x2.fill"
            case .shortcuts: return "command"
            case .popups: return "rectangle.topthird.inset.filled"
            case .calendar: return "calendar"
            case .todos: return "checklist"
            case .music: return "music.note"
            case .about: return "info.circle.fill"
            }
        }

        var tint: Color {
            switch self {
            case .general: return .gray
            case .appearance: return .pink
            case .tabs: return .blue
            case .shortcuts: return .indigo
            case .popups: return .orange
            case .calendar: return .red
            case .todos: return .green
            case .music: return .purple
            case .about: return .teal
            }
        }
    }

    @EnvironmentObject var settings: AppSettings
    @ObservedObject var todos: TodoStore
    @ObservedObject var calendar: CalendarService
    @ObservedObject var nav: SettingsNav
    private var pane: Pane? { nav.pane }

    var body: some View {
        NavigationSplitView {
            List(selection: $nav.pane) {
                ForEach(Pane.allCases) { p in
                    Label {
                        Text(p.rawValue)
                    } icon: {
                        Image(systemName: p.icon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(p.tint.gradient))
                    }
                    .tag(p)
                }
            }
            .navigationSplitViewColumnWidth(200)
            .safeAreaInset(edge: .bottom) {
                Text("Taraf \(AppInfo.version)")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.bottom, 10)
            }
        } detail: {
            VStack(alignment: .leading, spacing: 0) {
                Text((pane ?? .general).rawValue)
                    .font(.system(size: 22, weight: .bold))
                    .padding(.horizontal, 28)
                    .padding(.top, 18)
                switch pane ?? .general {
                case .general: GeneralPane()
                case .appearance: AppearancePane()
                case .tabs: TabsPane()
                case .shortcuts: ShortcutsPane()
                case .popups: PopupsPane()
                case .calendar: CalendarPane(calendar: calendar)
                case .todos: TodosPane(todos: todos)
                case .music: MusicPane()
                case .about: AboutPane()
                }
            }
            .formStyle(.grouped)
            .navigationTitle((pane ?? .general).rawValue)
        }
        .toolbar(removing: .sidebarToggle)
        .frame(minWidth: 720, minHeight: 520)
    }
}

// MARK: - Panes

private struct GeneralPane: View {
    @EnvironmentObject var settings: AppSettings
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in setLaunchAtLogin(on) }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
            }
            Section("Opening the notch") {
                VStack(alignment: .leading) {
                    HStack {
                        Text("Hover delay")
                        Spacer()
                        Text(settings.hoverDelay < 0.02 ? "Instant" : String(format: "%.2fs", settings.hoverDelay))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Slider(value: $settings.hoverDelay, in: 0...0.6, step: 0.05)
                }
                Toggle("Swipe between tabs with two fingers", isOn: $settings.swipeBetweenTabs)
                Toggle("Haptic feedback", isOn: $settings.hapticsEnabled)
            }
        }
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

private struct AppearancePane: View {
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        Form {
            Section {
                Picker("Accent colour", selection: $settings.accentStyle) {
                    ForEach(AppSettings.AccentStyle.allCases) { style in
                        HStack {
                            Circle().fill(style.color).frame(width: 10, height: 10)
                            Text(style.title)
                        }
                        .tag(style)
                    }
                }
            } footer: {
                Text("“Album art” picks up the colour of the song that's playing.").footnoteStyle()
            }
            Section("Show") {
                Toggle("Greeting", isOn: $settings.showGreeting)
                Toggle("Music in the closed notch", isOn: $settings.showLiveActivity)
            }
        }
    }
}

private struct TabsPane: View {
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        let tabs = NotchViewModel.orderedTabs
        Form {
            Section {
                ForEach(tabs, id: \.self) { tab in
                    row(tab, index: tabs.firstIndex(of: tab)!, count: tabs.count)
                }
                .onMove { from, to in
                    var order = tabs
                    order.move(fromOffsets: from, toOffset: to)
                    settings.tabOrder = order.map(\.rawValue)
                }
            } footer: {
                Text("Drag tabs, or use the arrows, to change their order in the notch. Clipboard history stays in memory only and is cleared when Taraf quits.").footnoteStyle()
            }
            Section {
                LabeledContent("Never recorded") {
                    Text("Passwords, Keychain Access, 1Password, Bitwarden and other password managers")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                }
                ForEach(settings.ignoredClipboardApps, id: \.self) { id in
                    HStack {
                        Text(appName(id))
                        Spacer()
                        Button("Record Again") { settings.ignoredClipboardApps.removeAll { $0 == id } }
                    }
                }
            } header: {
                Text("Clipboard privacy")
            } footer: {
                Text("Copies made in a password app, or while a password manager's menu bar pop-up is open, are never recorded. Right-click an item in the Clipboard tab to stop recording another app.").footnoteStyle()
            }
            if !settings.tabOrder.isEmpty {
                Section {
                    Button("Reset Order") { settings.tabOrder = [] }
                }
            }
        }
    }

    private func row(_ tab: NotchViewModel.Tab, index: Int, count: Int) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.tertiary)
                .help("Drag to reorder")
            Image(systemName: tab.icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(settings.accentStyle.color)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(info(tab).title)
                Text(info(tab).detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 2) {
                arrow("chevron.up", enabled: index > 0) { move(tab, by: -1) }
                arrow("chevron.down", enabled: index < count - 1) { move(tab, by: 1) }
            }
            Toggle("", isOn: binding(tab))
                .labelsHidden()
                .toggleStyle(.switch)
                .disabled(tab == .home)
        }
    }

    private func appName(_ id: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    private func arrow(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(!enabled)
    }

    private func move(_ tab: NotchViewModel.Tab, by delta: Int) {
        var order = NotchViewModel.orderedTabs
        guard let i = order.firstIndex(of: tab), order.indices.contains(i + delta) else { return }
        order.swapAt(i, i + delta)
        withAnimation(.easeInOut(duration: 0.2)) { settings.tabOrder = order.map(\.rawValue) }
    }

    private func info(_ tab: NotchViewModel.Tab) -> (title: String, detail: String) {
        switch tab {
        case .home: return ("Home", "Music, clock and the week. Always on.")
        case .today: return ("Today", "Calendar and to-dos")
        case .notes: return ("Sticky Notes", "Quick notes that stay put")
        case .clipboard: return ("Clipboard", "The last 30 things you copied")
        case .shelf: return ("Shelf", "Drop files to keep them handy")
        case .shortcuts: return ("Keyboard Shortcuts", "Searchable list of Mac shortcuts")
        case .mirror: return ("Mirror", "Camera preview before a call")
        }
    }

    private func binding(_ tab: NotchViewModel.Tab) -> Binding<Bool> {
        switch tab {
        case .home: return .constant(true)
        case .today: return $settings.showTodayTab
        case .notes: return $settings.showNotesTab
        case .clipboard: return $settings.showClipboardTab
        case .shelf: return $settings.showShelfTab
        case .shortcuts: return $settings.showShortcutsTab
        case .mirror: return $settings.showMirrorTab
        }
    }
}

private struct PopupsPane: View {
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        Form {
            Section {
                Toggle("Charging and low battery", isOn: $settings.chargingAlerts)
                Toggle("Headphones connected (AirPods, Beats…)", isOn: $settings.deviceAlerts)
            }
            Section {
                Toggle("Wink when you unlock your Mac", isOn: $settings.unlockAnimation)
                Toggle("Say “Welcome back” after you log in", isOn: $settings.welcomeBack)
                if settings.unlockAnimation || settings.welcomeBack {
                    Button("Preview") { NotchController.previewUnlock?() }
                }
            } header: {
                Text("Unlock")
            } footer: {
                Text("A little face winks and turns into a check, whether you unlock with Touch ID, your password or Apple Watch.").footnoteStyle()
            }
            Section {
                Toggle("Show volume & brightness in the notch", isOn: $settings.replaceSystemHUD)
                if settings.replaceSystemHUD {
                    Toggle("Include the volume & brightness keys", isOn: $settings.hudAlongsideSystem)
                }
            } footer: {
                Text("macOS also shows its own pop-up for the keys. Apps can't hide it without access to all your data, so Taraf doesn't ask. Turn off the second option if you don't want to see both.").footnoteStyle()
            }
        }
    }
}

private struct TodosPane: View {
    @EnvironmentObject var settings: AppSettings
    @ObservedObject var todos: TodoStore

    var body: some View {
        Form {
            Section {
                Toggle("Sync to-dos with Apple Reminders", isOn: $settings.syncReminders)
                if settings.syncReminders {
                    switch todos.access {
                    case .granted:
                        Picker("List", selection: $settings.remindersListID) {
                            Text("Default list").tag("")
                            ForEach(todos.lists, id: \.id) { Text($0.title).tag($0.id) }
                        }
                    case .notAsked:
                        Button("Allow Reminders Access…") { todos.requestAccess() }
                    case .denied:
                        Button("Open Privacy Settings…") { todos.openPrivacySettings() }
                    }
                }
            } header: {
                Text("To-dos")
            } footer: {
                Text("Your to-dos become a Reminders list, so they sync through iCloud with your iPhone, iPad and the Reminders app. Ticking one in Taraf completes it everywhere.").footnoteStyle()
            }
        }
    }
}

private struct MusicPane: View {
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        Form {
            Section {
                Toggle("Find missing album art online", isOn: $settings.fetchArtworkOnline)
            } footer: {
                Text("Works with Anghami, Spotify, Apple Music and browsers. Anghami doesn't share album covers with macOS, so Taraf looks them up in the iTunes catalogue using the song title and artist.").footnoteStyle()
            }
        }
    }
}

private struct AboutPane: View {
    @EnvironmentObject var settings: AppSettings
    @ObservedObject private var updater = Updater.shared

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Taraf").font(.title2.weight(.semibold))
                        Text("Version \(AppInfo.version)").foregroundStyle(.secondary)
                        Text("Developed by \(AppInfo.developer)").foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            Section("Updates") {
                Toggle("Check for updates automatically", isOn: $updater.automaticallyChecks)
                Button("Check for Updates Now") { updater.checkForUpdates() }
            }
            Section {
                LabeledContent("License", value: "Free and open source (\(AppInfo.license))")
                Button("Open-source licenses") {
                    if let url = Bundle.main.url(forResource: "ThirdPartyNotices", withExtension: "txt") {
                        NSWorkspace.shared.open(url)
                    }
                }
                Link(destination: AppInfo.githubURL) {
                    HStack {
                        Image(systemName: "chevron.left.forwardslash.chevron.right")
                        Text(AppInfo.githubLabel)
                        Spacer()
                        Image(systemName: "arrow.up.right.square")
                    }
                }
            }
        }
    }
}
