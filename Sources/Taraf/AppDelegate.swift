import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: NotchController?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller = NotchController()
        _ = Updater.shared
        setupStatusItem()
        if let controller { OnboardingWindowController.shared.showIfNeeded(calendar: controller.calendar, todos: controller.todos) }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.nowPlaying.stop()
    }

    @objc private func screensChanged() {
        controller?.reposition()
    }

    // MARK: - Menu bar item

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "sparkle", accessibilityDescription: "Taraf")

        let menu = NSMenu()
        let header = NSMenuItem(title: "Taraf", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        let about = NSMenuItem(title: "About Taraf", action: #selector(openAbout), keyEquivalent: "")
        about.target = self
        menu.addItem(about)

        let welcome = NSMenuItem(title: "Show Welcome Guide", action: #selector(openWelcome), keyEquivalent: "")
        welcome.target = self
        menu.addItem(welcome)

        let updates = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        updates.target = self
        menu.addItem(updates)

        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Taraf", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        item.menu = menu
        statusItem = item
    }

    @objc private func openWelcome() {
        if let controller { OnboardingWindowController.shared.show(calendar: controller.calendar, todos: controller.todos) }
    }

    @objc private func checkForUpdates() {
        Updater.shared.checkForUpdates()
    }

    @objc private func openSettings() {
        SettingsWindowController.shared.show()
    }

    @objc private func openAbout() {
        let credits = NSMutableAttributedString(
            string: "Developed by \(AppInfo.developer)\n",
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor])
        credits.append(NSAttributedString(
            string: AppInfo.githubLabel,
            attributes: [.font: NSFont.systemFont(ofSize: 11), .link: AppInfo.githubURL]))
        credits.append(NSAttributedString(
            string: "\nFree software under the \(AppInfo.license) license.",
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]))
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: credits,
            .init(rawValue: "Copyright"): "Copyright © 2026 \(AppInfo.developer)",
        ])
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
