import AppKit
import SwiftUI

/// A shortcut you added yourself, or imported from System Settings → Keyboard → App Shortcuts.
struct CustomShortcut: Codable, Identifiable, Equatable {
    var id = UUID()
    var keys: [String]
    var action: String
    /// The app it works in, or nil for everywhere.
    var app: String?
}

// MARK: - Import from System Settings

/// Reads the custom app shortcuts made in System Settings → Keyboard → Keyboard Shortcuts →
/// App Shortcuts. macOS keeps them per app as "menu item title" → "key combination".
enum SystemShortcutImporter {
    static func read() -> [CustomShortcut] {
        var found: [CustomShortcut] = []
        // "All Applications" shortcuts live in the global domain.
        found += shortcuts(in: kCFPreferencesAnyApplication as String, app: nil)
        // Apps with their own shortcuts are listed here by System Settings.
        let apps = CFPreferencesCopyAppValue("com.apple.custommenu.apps" as CFString,
                                             "com.apple.universalaccess" as CFString) as? [String] ?? []
        for id in apps where id != "NSGlobalDomain" {
            found += shortcuts(in: id, app: appName(id))
        }
        return found
    }

    private static func shortcuts(in domain: String, app: String?) -> [CustomShortcut] {
        guard let map = CFPreferencesCopyAppValue("NSUserKeyEquivalents" as CFString, domain as CFString) as? [String: String] else {
            return []
        }
        return map.compactMap { title, combo in
            let keys = parse(combo)
            guard !keys.isEmpty else { return nil }
            return CustomShortcut(keys: keys, action: menuTitle(title), app: app)
        }
        .sorted { $0.action < $1.action }
    }

    /// Menu paths are written as "\u{1B}File\u{1B}Export"; show them as "File → Export".
    private static func menuTitle(_ raw: String) -> String {
        let parts = raw.split(separator: "\u{1B}").map(String.init).filter { !$0.isEmpty }
        return parts.isEmpty ? raw : parts.joined(separator: " → ")
    }

    /// "@~$k" → ["⌥", "⇧", "⌘", "K"] (macOS's own order: ⌃ ⌥ ⇧ ⌘).
    static func parse(_ combo: String) -> [String] {
        var mods = Set<Character>()
        var rest = Substring(combo)
        while let c = rest.first, "@~^$#".contains(c), rest.count > 1 {
            mods.insert(c)
            rest = rest.dropFirst()
        }
        guard let key = rest.first else { return [] }
        var keys: [String] = []
        if mods.contains("^") { keys.append("⌃") }
        if mods.contains("~") { keys.append("⌥") }
        if mods.contains("$") { keys.append("⇧") }
        if mods.contains("@") { keys.append("⌘") }
        keys.append(label(for: key))
        return keys
    }

    private static func label(for key: Character) -> String {
        switch key.unicodeScalars.first?.value ?? 0 {
        case 0xF700: return "↑"
        case 0xF701: return "↓"
        case 0xF702: return "←"
        case 0xF703: return "→"
        case 0xF704...0xF70F: return "F\((key.unicodeScalars.first!.value) - 0xF703)"
        case 0xF728, 0x7F: return "⌦"
        case 0x08: return "⌫"
        case 0x0D, 0x03: return "Return"
        case 0x09: return "Tab"
        case 0x1B: return "Esc"
        case 0x20: return "Space"
        default: return String(key).uppercased()
        }
    }

    private static func appName(_ bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}

// MARK: - Key recorder

/// Press a key combination to record it. Click it, press the keys, done.
struct KeyRecorder: View {
    @Binding var keys: [String]
    @State private var recording = false
    @State private var monitor: Any?
    @State private var live: [String] = []

    var body: some View {
        Button {
            recording ? stop() : start()
        } label: {
            HStack(spacing: 4) {
                let shown = recording ? live : keys
                if shown.isEmpty {
                    Text(recording ? "Press the keys…" : "Click to record")
                        .foregroundStyle(recording ? Color.accentColor : .secondary)
                } else {
                    ForEach(Array(shown.enumerated()), id: \.offset) { SettingsKeyCap(label: $0.element) }
                }
            }
            .frame(minWidth: 150, minHeight: 24)
            .padding(.horizontal, 8)
            .background(RoundedRectangle(cornerRadius: 6).fill(recording ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(recording ? Color.accentColor : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .onDisappear { stop() }
    }

    private func start() {
        recording = true
        live = []
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            let mods = Self.modifierLabels(event.modifierFlags)
            if event.type == .flagsChanged {
                live = mods
                return nil
            }
            // Esc on its own cancels.
            if event.keyCode == 53 && mods.isEmpty { stop(); return nil }
            keys = mods + [Self.keyLabel(event)]
            stop()
            return nil
        }
    }

    private func stop() {
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    static func modifierLabels(_ f: NSEvent.ModifierFlags) -> [String] {
        var out: [String] = []
        if f.contains(.control) { out.append("⌃") }
        if f.contains(.option) { out.append("⌥") }
        if f.contains(.shift) { out.append("⇧") }
        if f.contains(.command) { out.append("⌘") }
        return out
    }

    static func keyLabel(_ e: NSEvent) -> String {
        let named: [UInt16: String] = [
            36: "Return", 48: "Tab", 49: "Space", 51: "⌫", 53: "Esc", 117: "⌦",
            123: "←", 124: "→", 125: "↓", 126: "↑", 115: "Home", 119: "End", 116: "Page Up", 121: "Page Down",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
            101: "F9", 109: "F10", 103: "F11", 111: "F12",
        ]
        if let n = named[e.keyCode] { return n }
        return (e.charactersIgnoringModifiers ?? "?").uppercased()
    }
}

/// Key caps for light/dark Settings (the notch has its own dark ones).
struct SettingsKeyCap: View {
    let label: String
    var body: some View {
        Text(label)
            .font(.system(size: label.count > 1 ? 10 : 12, weight: .semibold, design: .rounded))
            .padding(.horizontal, label.count > 1 ? 5 : 0)
            .frame(minWidth: 22, minHeight: 20)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color.secondary.opacity(0.15)))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.25), lineWidth: 0.5))
    }
}

// MARK: - Settings page

struct ShortcutsPane: View {
    @EnvironmentObject var settings: AppSettings
    @State private var editing: CustomShortcut?
    @State private var importMessage: String?

    var body: some View {
        Form {
            Section {
                if settings.customShortcuts.isEmpty {
                    Text("None yet. Add the shortcuts you made yourself, or ones you keep forgetting.")
                        .foregroundStyle(.secondary)
                }
                ForEach(settings.customShortcuts) { s in
                    HStack(spacing: 10) {
                        HStack(spacing: 3) {
                            ForEach(Array(s.keys.enumerated()), id: \.offset) { SettingsKeyCap(label: $0.element) }
                        }
                        .frame(minWidth: 110, alignment: .leading)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(s.action)
                            Text(s.app ?? "Everywhere").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Edit") { editing = s }
                            .buttonStyle(.borderless)
                        Button {
                            settings.customShortcuts.removeAll { $0.id == s.id }
                        } label: {
                            Image(systemName: "minus.circle.fill").foregroundStyle(.red)
                        }
                        .buttonStyle(.plain)
                        .help("Remove")
                    }
                }
                HStack {
                    Button("Add Shortcut…") { editing = CustomShortcut(keys: [], action: "") }
                    Button("Import from System Settings") { importFromSystem() }
                }
                if let importMessage {
                    Text(importMessage).font(.caption).foregroundStyle(.secondary)
                }
            } header: {
                Text("My shortcuts")
            } footer: {
                Text("They appear first in the Keyboard Shortcuts tab, under My Shortcuts, and show up in search. Import brings in the app shortcuts you made in System Settings → Keyboard → Keyboard Shortcuts → App Shortcuts.").footnoteStyle()
            }
        }
        .sheet(item: $editing) { s in
            ShortcutEditor(shortcut: s) { saved in
                if let i = settings.customShortcuts.firstIndex(where: { $0.id == saved.id }) {
                    settings.customShortcuts[i] = saved
                } else {
                    settings.customShortcuts.append(saved)
                }
            }
        }
    }

    private func importFromSystem() {
        let found = SystemShortcutImporter.read()
        let existing = Set(settings.customShortcuts.map { $0.action + "|" + ($0.app ?? "") })
        let new = found.filter { !existing.contains($0.action + "|" + ($0.app ?? "")) }
        settings.customShortcuts += new
        importMessage = found.isEmpty
            ? "No custom shortcuts found in System Settings."
            : new.isEmpty ? "Everything from System Settings is already here."
            : "Added \(new.count) shortcut\(new.count == 1 ? "" : "s") from System Settings."
    }
}

private struct ShortcutEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var shortcut: CustomShortcut
    let onSave: (CustomShortcut) -> Void
    @State private var everywhere = true
    @State private var app = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(shortcut.action.isEmpty && shortcut.keys.isEmpty ? "Add a shortcut" : "Edit shortcut")
                .font(.title3.weight(.semibold))
            Form {
                LabeledContent("Keys") { KeyRecorder(keys: $shortcut.keys) }
                TextField("What it does", text: $shortcut.action, prompt: Text("e.g. Open Notion"))
                Toggle("Works everywhere", isOn: $everywhere)
                if !everywhere {
                    TextField("In app", text: $app, prompt: Text("e.g. Safari"))
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(height: everywhere ? 160 : 200)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    var s = shortcut
                    s.action = s.action.trimmingCharacters(in: .whitespaces)
                    let a = app.trimmingCharacters(in: .whitespaces)
                    s.app = everywhere || a.isEmpty ? nil : a
                    onSave(s)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(shortcut.keys.isEmpty || shortcut.action.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 440)
        .onAppear {
            everywhere = shortcut.app == nil
            app = shortcut.app ?? ""
        }
    }
}
