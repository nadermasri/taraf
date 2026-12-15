import SwiftUI
import ServiceManagement

final class SettingsWindowController {
    static let shared = SettingsWindowController()
    private var window: NSWindow?
    /// Set by NotchController so Settings can show your Reminders lists.
    var todos: TodoStore?
    var calendar: CalendarService?

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(todos: todos ?? TodoStore(preview: []), calendar: calendar ?? CalendarService())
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

struct SettingsView: View {
    enum Pane: String, CaseIterable, Identifiable {
        case general = "General"
        case appearance = "Appearance"
        case tabs = "Tabs"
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
    @State private var pane: Pane? = .general

    var body: some View {
        NavigationSplitView {
            List(selection: $pane) {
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
        Form {
            Section {
                tabRow("house.fill", "Home", "Music, clock and the week", isOn: .constant(true))
                    .disabled(true)
                tabRow("calendar", "Today", "Calendar and to-dos", isOn: $settings.showTodayTab)
                tabRow("note.text", "Sticky Notes", "Quick notes that stay put", isOn: $settings.showNotesTab)
                tabRow("doc.on.clipboard.fill", "Clipboard", "The last 30 things you copied", isOn: $settings.showClipboardTab)
                tabRow("tray.full.fill", "Shelf", "Drop files to keep them handy", isOn: $settings.showShelfTab)
                tabRow("command", "Keyboard Shortcuts", "Searchable list of Mac shortcuts", isOn: $settings.showShortcutsTab)
                tabRow("camera.fill", "Mirror", "Camera preview before a call", isOn: $settings.showMirrorTab)
            } footer: {
                Text("Tabs appear in the open notch in this order. Clipboard history stays in memory only and skips passwords copied from password managers.").footnoteStyle()
            }
        }
    }

    private func tabRow(_ icon: String, _ title: String, _ detail: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(settings.accentStyle.color)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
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
                Toggle("Replace the macOS volume & brightness pop-up", isOn: $settings.replaceSystemHUD)
            } footer: {
                Text("Needs Accessibility permission, so Taraf can see the volume and brightness keys. macOS will ask the first time.").footnoteStyle()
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
