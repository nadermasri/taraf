import AppKit

/// Keeps Taraf's windows in front while macOS asks for a permission.
/// Taraf is a menu bar app, so when a permission prompt closes, macOS returns to the
/// previous app and its windows cover ours, which looks like the window vanished.
enum WindowFocus {
    /// Call before asking. Run the returned closure on the main thread once the user has answered.
    static func holdDuringPrompt() -> () -> Void {
        // Only real windows (welcome, Settings); the notch panel looks after itself.
        guard let window = NSApp.keyWindow, window.styleMask.contains(.titled) else { return {} }
        window.level = .floating
        return {
            bringBack(window)
            // Again once macOS has finished handing focus to the previous app.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                bringBack(window)
                window.level = .normal
            }
        }
    }

    private static func bringBack(_ window: NSWindow) {
        guard window.isVisible else { return }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }
}
