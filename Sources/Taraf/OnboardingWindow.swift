import SwiftUI
import ServiceManagement

/// The welcome window shown the first time Taraf opens.
final class OnboardingWindowController {
    static let shared = OnboardingWindowController()
    private var window: NSWindow?
    private let doneKey = "onboardingDone"

    func showIfNeeded(calendar: CalendarService, todos: TodoStore) {
        guard !UserDefaults.standard.bool(forKey: doneKey) else { return }
        show(calendar: calendar, todos: todos)
    }

    func show(calendar: CalendarService, todos: TodoStore) {
        if window == nil {
            let view = OnboardingView(calendar: calendar, todos: todos) { [weak self] in self?.finish() }
                .environmentObject(AppSettings.shared)
            let w = NSWindow(contentViewController: NSHostingController(rootView: view))
            w.styleMask = [.titled, .closable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.center()
            // Back to a menu bar app when the guide closes, however it's closed.
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
                NSApp.setActivationPolicy(.accessory)
            }
            window = w
        }
        // A Dock icon while the guide is open, so it's easy to get back to.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func finish() {
        UserDefaults.standard.set(true, forKey: doneKey)
        window?.close()
    }
}

struct OnboardingView: View {
    @ObservedObject var calendar: CalendarService
    @ObservedObject var todos: TodoStore
    let onFinish: () -> Void
    @EnvironmentObject var settings: AppSettings
    @State private var step = 0
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    private let accent = AppSettings.AccentStyle.violet.color

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                switch step {
                case 0: welcome.transition(slide)
                case 1: permissions.transition(slide)
                default: done.transition(slide)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack {
                HStack(spacing: 6) {
                    ForEach(0..<3) { i in
                        Capsule()
                            .fill(i == step ? accent : .white.opacity(0.2))
                            .frame(width: i == step ? 18 : 6, height: 6)
                    }
                }
                Spacer()
                if step > 0 {
                    Button("Back") { go(step - 1) }
                        .buttonStyle(.plain)
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.trailing, 12)
                }
                Button {
                    step < 2 ? go(step + 1) : onFinish()
                } label: {
                    Text(step < 2 ? "Continue" : "Start using Taraf")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(accent))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
            }
            .padding(24)
        }
        .frame(width: 560, height: 460)
        .background(
            LinearGradient(colors: [Color(red: 0.12, green: 0.10, blue: 0.20), Color(red: 0.03, green: 0.03, blue: 0.06)],
                           startPoint: .top, endPoint: .bottom)
        )
        .environment(\.colorScheme, .dark)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: step)
    }

    @State private var forward = true
    private var slide: AnyTransition {
        .asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                    removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity))
    }

    private func go(_ s: Int) {
        forward = s > step
        step = s
    }

    // MARK: - Steps

    private var welcome: some View {
        VStack(spacing: 18) {
            NotchDemo(accent: accent)
                .frame(height: 140)
            Text("Welcome to Taraf")
                .font(.system(size: 28, weight: .bold, design: .rounded))
            Text("Move your mouse up to the notch and it opens.\nMusic, calendar, to-dos, clipboard and files, right at the top of your screen.")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.65))
                .multilineTextAlignment(.center)
            Text("by \(AppInfo.developer)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.35))
        }
        .padding(.horizontal, 40)
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("A few permissions")
                .font(.system(size: 24, weight: .bold, design: .rounded))
            Text("All optional. You can change them later in Settings.")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.55))
                .padding(.bottom, 6)

            PermissionRow(icon: "calendar", title: "Calendar",
                          detail: "Upcoming meetings and a countdown before they start.",
                          granted: calendar.access == .granted,
                          action: calendar.access == .denied ? calendar.openPrivacySettings : calendar.requestAccess)

            PermissionRow(icon: "checklist", title: "Reminders",
                          detail: "Your to-dos sync with the Reminders app and your iPhone.",
                          granted: todos.access == .granted,
                          action: todos.access == .denied ? todos.openPrivacySettings : todos.requestAccess)

            HStack(spacing: 14) {
                Image(systemName: "power")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.08)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Open at login").font(.system(size: 13, weight: .semibold))
                    Text("Start Taraf automatically when you log in.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.5))
                }
                Spacer()
                Toggle("", isOn: $launchAtLogin)
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .onChange(of: launchAtLogin) { _, on in
                        if on { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
            }
        }
        .padding(.horizontal, 40)
    }

    private var done: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("You're all set")
                .font(.system(size: 24, weight: .bold, design: .rounded))
            Tip(icon: "hand.draw.fill", text: "Swipe sideways with two fingers on the open notch to switch tabs.")
            Tip(icon: "tray.and.arrow.down.fill", text: "Drag files onto the notch to keep them on the Shelf.")
            Tip(icon: "music.note", text: "Play something in Anghami, Spotify or Music to see it in the notch.")
            Tip(icon: "sparkle", text: "Find Settings in the ✦ menu bar icon, or the gear in the open notch.")
        }
        .padding(.horizontal, 40)
    }
}

private struct PermissionRow: View {
    let icon: String
    let title: String
    let detail: String
    let granted: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.08)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if granted {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(.green)
            } else {
                Button("Allow", action: action)
                    .buttonStyle(.bordered)
            }
        }
    }
}

private struct Tip: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AppSettings.AccentStyle.violet.color)
                .frame(width: 24)
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.8))
        }
    }
}

/// A little looping animation of the notch opening.
private struct NotchDemo: View {
    let accent: Color
    @State private var open = false

    var body: some View {
        ZStack(alignment: .top) {
            Rectangle()
                .fill(.white.opacity(0.06))
                .frame(width: 320, height: 2)
            NotchShape(topRadius: open ? 10 : 5, bottomRadius: open ? 22 : 8)
                .fill(.black)
                .overlay(alignment: .top) {
                    if open {
                        HStack(spacing: 10) {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(LinearGradient(colors: [accent, .pink], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 46, height: 46)
                            VStack(alignment: .leading, spacing: 6) {
                                Capsule().fill(.white.opacity(0.8)).frame(width: 90, height: 7)
                                Capsule().fill(.white.opacity(0.35)).frame(width: 60, height: 6)
                                Capsule().fill(accent).frame(width: 110, height: 4)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 26)
                        .padding(.top, 34)
                        .transition(.opacity)
                    }
                }
                .frame(width: open ? 300 : 120, height: open ? 110 : 22)
                .shadow(color: accent.opacity(open ? 0.4 : 0), radius: 20)
            Image(systemName: "cursorarrow")
                .font(.system(size: 18))
                .foregroundStyle(.white)
                .offset(x: open ? 30 : 60, y: open ? 14 : 70)
        }
        .onAppear { loop() }
    }

    private func loop() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.72)) { open.toggle() }
            loop()
        }
    }
}
