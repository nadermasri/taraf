import SwiftUI
import ServiceManagement

final class SettingsWindowController {
    static let shared = SettingsWindowController()
    private var window: NSWindow?
    /// Set by NotchController so Settings can show your Reminders lists.
    var todos: TodoStore?

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(todos: todos ?? TodoStore(preview: []))
                .environmentObject(AppSettings.shared))
            let w = NSWindow(contentViewController: host)
            w.title = "Taraf Settings"
            w.styleMask = [.titled, .closable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.setContentSize(NSSize(width: 460, height: 680))
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @ObservedObject private var updater = Updater.shared
    @ObservedObject var todos: TodoStore
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: [settings.accentStyle.color, .black],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 48, height: 48)
                        .overlay(Image(systemName: "sparkle").font(.system(size: 20, weight: .bold)).foregroundStyle(.white))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Taraf").font(.title2.weight(.semibold))
                        Text("by \(AppInfo.developer)").foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Look") {
                Picker("Accent colour", selection: $settings.accentStyle) {
                    ForEach(AppSettings.AccentStyle.allCases) { style in
                        HStack {
                            Circle().fill(style.color).frame(width: 10, height: 10)
                            Text(style.title)
                        }
                        .tag(style)
                    }
                }
                Toggle("Show greeting", isOn: $settings.showGreeting)
                Toggle("Show music in the closed notch", isOn: $settings.showLiveActivity)
            }

            Section("Behaviour") {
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
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in setLaunchAtLogin(on) }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
            }

            Section("Tabs") {
                Toggle("Home", isOn: .constant(true)).disabled(true)
                Toggle("Today (calendar and to-dos)", isOn: $settings.showTodayTab)
                Toggle("Clipboard history", isOn: $settings.showClipboardTab)
                Toggle("Shelf", isOn: $settings.showShelfTab)
                Toggle("Mirror (camera preview)", isOn: $settings.showMirrorTab)
            }

            Section {
                Toggle("Charging and low battery", isOn: $settings.chargingAlerts)
                Toggle("Headphones connected (AirPods, Beats…)", isOn: $settings.deviceAlerts)
                Toggle("Replace the macOS volume & brightness pop-up", isOn: $settings.replaceSystemHUD)
            } header: {
                Text("Pop-ups")
            } footer: {
                Text("Replacing the volume and brightness pop-up needs Accessibility permission, so Taraf can see the volume and brightness keys. macOS will ask the first time.")
            }

            Section {
                Toggle("Count down to meetings in the closed notch", isOn: $settings.meetingCountdown)
                Stepper("Start \(settings.meetingLeadMinutes) min before", value: $settings.meetingLeadMinutes, in: 1...30)
                    .disabled(!settings.meetingCountdown)
            } header: {
                Text("Calendar")
            } footer: {
                Text("Clipboard history stays in memory only and skips passwords copied from password managers.")
            }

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
                Text("Your to-dos become a Reminders list, so they sync through iCloud with your iPhone, iPad and the Reminders app. Ticking one in Taraf completes it everywhere.")
            }

            Section {
                Toggle("Find missing album art online", isOn: $settings.fetchArtworkOnline)
            } header: {
                Text("Music")
            } footer: {
                Text("Works with Anghami, Spotify, Apple Music and browsers. Anghami doesn't share album covers with macOS, so Taraf looks them up in the iTunes catalogue using the song title and artist.")
            }

            Section("About") {
                LabeledContent("Developed by", value: AppInfo.developer)
                LabeledContent("Version", value: AppInfo.version)
                Toggle("Check for updates automatically", isOn: $updater.automaticallyChecks)
                Button("Check for Updates Now") { updater.checkForUpdates() }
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
        .formStyle(.grouped)
        .frame(width: 460)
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
