import SwiftUI

/// A searchable cheat sheet of macOS keyboard shortcuts.
struct Shortcut: Identifiable {
    let id = UUID()
    let keys: [String]
    let action: String
    let category: Category
    /// For your own shortcuts: the app they work in.
    var app: String? = nil

    enum Category: String, CaseIterable, Identifiable {
        case mine = "My Shortcuts"
        case essentials = "Essentials"
        case screenshots = "Screenshots"
        case text = "Text"
        case windows = "Windows"
        case finder = "Finder"
        case browser = "Browser"
        case system = "System"
        var id: String { rawValue }
    }
}

extension Shortcut {
    static let all: [Shortcut] = {
        typealias C = Category
        func s(_ keys: String, _ action: String, _ c: C) -> Shortcut {
            Shortcut(keys: keys.split(separator: " ").map(String.init), action: action, category: c)
        }
        return [
            // Essentials
            s("⌘ C", "Copy", .essentials),
            s("⌘ X", "Cut", .essentials),
            s("⌘ V", "Paste", .essentials),
            s("⌥ ⇧ ⌘ V", "Paste without formatting", .essentials),
            s("⌘ Z", "Undo", .essentials),
            s("⇧ ⌘ Z", "Redo", .essentials),
            s("⌘ A", "Select all", .essentials),
            s("⌘ F", "Find", .essentials),
            s("⌘ G", "Find next", .essentials),
            s("⌘ S", "Save", .essentials),
            s("⌘ P", "Print", .essentials),
            s("⌘ N", "New window or document", .essentials),
            s("⌘ O", "Open", .essentials),
            s("⌘ ,", "Open the app's settings", .essentials),
            s("Space", "Quick Look the selected file", .essentials),
            s("⌘ Space", "Spotlight search", .essentials),
            s("fn E", "Emoji & symbols", .essentials),
            s("⌃ ⌘ Space", "Emoji & symbols (older keyboards)", .essentials),

            // Screenshots
            s("⇧ ⌘ 3", "Screenshot the whole screen", .screenshots),
            s("⇧ ⌘ 4", "Screenshot a selected area", .screenshots),
            s("⇧ ⌘ 4 Space", "Screenshot one window", .screenshots),
            s("⇧ ⌘ 5", "Screenshot & screen recording tools", .screenshots),
            s("⌃ ⇧ ⌘ 4", "Copy an area to the clipboard", .screenshots),
            s("⌃ ⇧ ⌘ 3", "Copy the whole screen to the clipboard", .screenshots),

            // Text
            s("⌘ ←", "Go to start of line", .text),
            s("⌘ →", "Go to end of line", .text),
            s("⌥ ←", "Move back one word", .text),
            s("⌥ →", "Move forward one word", .text),
            s("⌘ ↑", "Go to top of document", .text),
            s("⌘ ↓", "Go to bottom of document", .text),
            s("⇧ ⌘ ←", "Select to start of line", .text),
            s("⇧ ⌥ ←", "Select the previous word", .text),
            s("⌥ ⌫", "Delete the previous word", .text),
            s("⌘ ⌫", "Delete to start of line", .text),
            s("fn ⌫", "Delete forward", .text),
            s("⌘ B", "Bold", .text),
            s("⌘ I", "Italic", .text),
            s("⌘ U", "Underline", .text),
            s("⌘ K", "Add a link", .text),
            s("⌃ ⌘ D", "Look up the selected word", .text),

            // Windows & apps
            s("⌘ Tab", "Switch apps", .windows),
            s("⌘ `", "Switch windows of the same app", .windows),
            s("⌘ W", "Close window or tab", .windows),
            s("⌥ ⌘ W", "Close all windows of the app", .windows),
            s("⌘ M", "Minimise window", .windows),
            s("⌘ H", "Hide the app", .windows),
            s("⌥ ⌘ H", "Hide all other apps", .windows),
            s("⌘ Q", "Quit the app", .windows),
            s("⌥ ⌘ Esc", "Force quit an app", .windows),
            s("⌃ ⌘ F", "Full screen", .windows),
            s("⌃ ↑", "Mission Control", .windows),
            s("⌃ ↓", "Show all windows of the app", .windows),
            s("⌃ ←", "Move one space left", .windows),
            s("⌃ →", "Move one space right", .windows),
            s("fn F", "Full screen (newer keyboards)", .windows),
            s("fn ⌃ ←", "Tile window to the left half", .windows),
            s("fn ⌃ →", "Tile window to the right half", .windows),
            s("fn ⌃ F", "Fill the screen with the window", .windows),
            s("fn ⌃ R", "Return window to its old size", .windows),
            s("⌘ F3", "Show desktop", .windows),

            // Finder
            s("⇧ ⌘ N", "New folder", .finder),
            s("⌘ D", "Duplicate", .finder),
            s("⌘ ⌫", "Move to Trash", .finder),
            s("⇧ ⌘ ⌫", "Empty the Trash", .finder),
            s("⌘ I", "Get info", .finder),
            s("⌘ ↓", "Open the selected item", .finder),
            s("⌘ ↑", "Go to the enclosing folder", .finder),
            s("⇧ ⌘ G", "Go to folder…", .finder),
            s("⇧ ⌘ .", "Show hidden files", .finder),
            s("⌥ ⌘ V", "Move a copied file here", .finder),
            s("⌥ ⌘ C", "Copy the file's path", .finder),
            s("⇧ ⌘ D", "Open Desktop", .finder),
            s("⇧ ⌘ O", "Open Documents", .finder),
            s("⌥ ⌘ L", "Open Downloads", .finder),
            s("⇧ ⌘ A", "Open Applications", .finder),
            s("⌘ 1", "Icon view", .finder),
            s("⌘ 2", "List view", .finder),
            s("⌘ 3", "Column view", .finder),
            s("Return", "Rename the selected file", .finder),

            // Browser
            s("⌘ T", "New tab", .browser),
            s("⇧ ⌘ T", "Reopen the last closed tab", .browser),
            s("⌘ L", "Go to the address bar", .browser),
            s("⌘ R", "Reload the page", .browser),
            s("⇧ ⌘ N", "New private window", .browser),
            s("⌃ Tab", "Next tab", .browser),
            s("⌃ ⇧ Tab", "Previous tab", .browser),
            s("⌘ 1", "Go to the first tab", .browser),
            s("⌘ [", "Back", .browser),
            s("⌘ ]", "Forward", .browser),
            s("⌘ +", "Zoom in", .browser),
            s("⌘ −", "Zoom out", .browser),
            s("⌘ 0", "Actual size", .browser),
            s("⌘ D", "Bookmark the page", .browser),
            s("⇧ ⌘ R", "Reader view (Safari)", .browser),

            // System
            s("⌃ ⌘ Q", "Lock the screen", .system),
            s("⇧ ⌘ Q", "Log out", .system),
            s("⌃ ⌥ ⌘ Power", "Quit all apps and shut down", .system),
            s("⌃ ⌘ Power", "Force restart", .system),
            s("⌥ ⌘ Power", "Sleep", .system),
            s("⌥ ⌘ D", "Show or hide the Dock", .system),
            s("fn A", "Focus the Dock", .system),
            s("fn N", "Notification Center", .system),
            s("fn C", "Control Center", .system),
            s("fn Q", "Quick Note", .system),
            s("⌥ ⌘ 8", "Zoom in on the screen (if turned on)", .system),
            s("⌘ F5", "VoiceOver on or off", .system),
            s("⌥ Volume", "Open Sound settings", .system),
            s("⌥ ⇧ Volume", "Change volume in small steps", .system),
            s("⌥ Brightness", "Open Displays settings", .system),
        ]
    }()
}

struct ShortcutsView: View {
    @EnvironmentObject var vm: NotchViewModel
    @EnvironmentObject var np: NowPlayingService
    @State private var query = ""
    @EnvironmentObject var settings: AppSettings
    @State private var category: Shortcut.Category?
    @FocusState private var focused: Bool

    /// Your own shortcuts first, then the built-in list.
    private var everything: [Shortcut] {
        settings.customShortcuts.map { Shortcut(keys: $0.keys, action: $0.action, category: .mine, app: $0.app) } + Shortcut.all
    }

    private var categories: [Shortcut.Category] {
        Shortcut.Category.allCases.filter { $0 != .mine || !settings.customShortcuts.isEmpty }
    }

    /// Opens on My Shortcuts when you have some.
    private var shownCategory: Shortcut.Category {
        if let category, categories.contains(category) { return category }
        return settings.customShortcuts.isEmpty ? .essentials : .mine
    }

    private var results: [Shortcut] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return everything.filter { $0.category == shownCategory } }
        let words = q.split(separator: " ").map(String.init)
        return everything.filter { s in
            let haystack = (s.action + " " + s.category.rawValue + " " + (s.app ?? "") + " " + s.keys.joined(separator: " ")).lowercased()
            return words.allSatisfy { haystack.contains($0) || keyName($0).map(haystack.contains) == true }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(focused ? np.accent : .white.opacity(0.4))
                    TextField("Search shortcuts", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                        .focused($focused)
                        .onExitCommand { if query.isEmpty { focused = false } else { query = "" } }
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.4))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(width: 160)
                .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(focused ? 0.1 : 0.06)))

                Button {
                    SettingsWindowController.shared.show(.shortcuts)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(np.accent)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(.white.opacity(0.08)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Add your own shortcuts")

                if query.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(categories) { c in
                                Button {
                                    withAnimation(.spring(response: 0.3)) { category = c }
                                } label: {
                                    Text(c.rawValue)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(shownCategory == c ? .white : .white.opacity(0.45))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(.white.opacity(shownCategory == c ? 0.14 : 0)))
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                } else {
                    Text(results.isEmpty ? "No matches" : "\(results.count) found")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                    Spacer()
                }
            }
            .onChange(of: focused) { _, f in vm.isEditing = f }
            .onChange(of: vm.isExpanded) { _, open in if !open { focused = false; query = "" } }

            ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 4) {
                    ForEach(results) { ShortcutRow(shortcut: $0, showCategory: !query.isEmpty) }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// Lets "cmd shift 4" or "option" find ⌘ ⇧ 4 and ⌥.
    private func keyName(_ word: String) -> String? {
        switch word {
        case "cmd", "command": return "⌘"
        case "shift": return "⇧"
        case "opt", "option", "alt": return "⌥"
        case "ctrl", "control": return "⌃"
        case "delete", "backspace": return "⌫"
        case "escape": return "esc"
        default: return nil
        }
    }
}

struct ShortcutRow: View {
    let shortcut: Shortcut
    let showCategory: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(shortcut.action)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
            if let app = shortcut.app {
                Text(app)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.35))
                    .lineLimit(1)
            } else if showCategory {
                Text(shortcut.category.rawValue)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.35))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(spacing: 3) {
                ForEach(Array(shortcut.keys.enumerated()), id: \.offset) { KeyCap(label: $0.element) }
            }
            .fixedSize()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 7).fill(.white.opacity(0.05)))
    }
}

struct KeyCap: View {
    let label: String

    var body: some View {
        Text(label)
            .font(.system(size: label.count > 1 ? 9.5 : 11, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, label.count > 1 ? 5 : 0)
            .frame(minWidth: 20, minHeight: 18)
            .background(
                RoundedRectangle(cornerRadius: 4.5)
                    .fill(.white.opacity(0.12))
                    .shadow(color: .black.opacity(0.5), radius: 0, y: 1)
            )
            .overlay(RoundedRectangle(cornerRadius: 4.5).stroke(.white.opacity(0.1), lineWidth: 0.5))
    }
}
