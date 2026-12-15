import SwiftUI

/// Renders Taraf's real views with sample data into PNGs for the README.
/// Run: build/Taraf.app/Contents/MacOS/Taraf --render-previews <folder>
@MainActor
enum PreviewRenderer {
    static func run(into folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        func services() -> (NotchViewModel, NowPlayingService, CalendarService, TodoStore, ClipboardStore, BatteryService) {
            let vm = NotchViewModel()
            vm.notchSize = CGSize(width: 185, height: 32)
            vm.previewName = "Nader"
            let np = NowPlayingService()
            np.setPreview(title: "Midnight in Beirut", artist: "Nova Lane", app: "com.apple.Music",
                          artwork: sampleArtwork(), duration: 214, position: 83)
            let cal = CalendarService()
            let now = Date()
            func at(_ mins: Double) -> Date { now.addingTimeInterval(mins * 60) }
            cal.setPreview([
                .init(id: "1", title: "Design review", start: at(12), end: at(42), isAllDay: false,
                      color: .purple, location: nil, meetingURL: URL(string: "https://meet.google.com/abc")),
                .init(id: "2", title: "Lunch with Sara", start: at(95), end: at(155), isAllDay: false,
                      color: .orange, location: "Mar Mikhael", meetingURL: nil),
                .init(id: "3", title: "Gym", start: at(300), end: at(360), isAllDay: false,
                      color: .green, location: nil, meetingURL: nil),
            ])
            let todos = TodoStore(preview: [
                .init(text: "Ship Taraf 1.0"),
                .init(text: "Reply to Karim"),
                .init(text: "Book flights"),
                .init(text: "Water the plants", done: true),
            ])
            let clips = ClipboardStore()
            clips.setPreview([
                ("https://github.com/nadermasri/taraf", "com.apple.Safari"),
                ("Meeting moved to 4pm, same link", "com.apple.MobileSMS"),
                ("brew install --cask nadermasri/taraf/taraf", "com.apple.Terminal"),
                ("func expand() { withAnimation(.spring) { … } }", "com.apple.dt.Xcode"),
                ("Hamra St, Beirut", "com.apple.Maps"),
                ("Thanks! See you tomorrow", "com.apple.mail"),
            ])
            return (vm, np, cal, todos, clips, BatteryService())
        }

        func render(_ name: String, width: CGFloat = 960, height: CGFloat, setup: (NotchViewModel) -> Void) {
            let (vm, np, cal, todos, clips, battery) = services()
            setup(vm)
            let scene = PreviewScene(width: width, height: height) {
                NotchRootView()
                    .environmentObject(vm)
                    .environmentObject(np)
                    .environmentObject(battery)
                    .environmentObject(ShelfStore(preview: []))
                    .environmentObject(AppSettings.shared)
                    .environmentObject(cal)
                    .environmentObject(todos)
                    .environmentObject(clips)
                    .environmentObject(NotesStore(preview: [
                        .init(text: "Call the landlord about the heating 🔥", color: .yellow),
                        .init(text: "Gift ideas\n• noise-cancelling headphones\n• a good book", color: .pink),
                        .init(text: "Wi-Fi at the café:\nbeirut-guest", color: .blue),
                        .init(text: "Ship Taraf 0.2 ✨", color: .green),
                    ]))
            }
            // Draw in a real (off-screen) window so text fields and lists render like the app.
            let host = NSHostingView(rootView: scene.environment(\.colorScheme, .dark)
                .transaction { $0.disablesAnimations = true })
            let size = NSSize(width: width, height: height)
            host.frame = NSRect(origin: .zero, size: size)
            let window = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: size.width, height: size.height),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.contentView = host
            window.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(1.2))
            host.layoutSubtreeIfNeeded()
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { print("failed: \(name)"); return }
            host.cacheDisplay(in: host.bounds, to: rep)
            window.orderOut(nil)
            guard let png = rep.representation(using: .png, properties: [:]) else {
                print("failed: \(name)")
                return
            }
            try? png.write(to: folder.appendingPathComponent("\(name).png"))
            print("wrote \(name).png")
        }

        render("home", height: 300) { $0.isExpanded = true; $0.tab = .home }
        render("today", height: 300) { $0.isExpanded = true; $0.tab = .today }
        render("clipboard", height: 300) { $0.isExpanded = true; $0.tab = .clipboard }
        render("notes", height: 300) { $0.isExpanded = true; $0.tab = .notes }
        render("shortcuts", height: 300) { $0.isExpanded = true; $0.tab = .shortcuts }
        render("closed-music", width: 620, height: 64) { _ in }
        render("airpods", width: 620, height: 128) {
            $0.show(.device(.init(name: "AirPods Pro", symbol: "airpodspro", connected: true,
                                  left: 92, right: 88, caseLevel: 64)), for: 60)
        }
        render("volume", width: 620, height: 64) { $0.show(.volume(level: 0.62, muted: false), for: 60) }
        render("charging", width: 620, height: 64) { $0.show(.charging(level: 76, pluggedIn: true), for: 60) }
    }

    /// A made-up album cover.
    static func sampleArtwork() -> NSImage {
        let size = NSSize(width: 300, height: 300)
        return NSImage(size: size, flipped: false) { rect in
            let g = NSGradient(colors: [NSColor(srgbRed: 0.98, green: 0.42, blue: 0.45, alpha: 1),
                                        NSColor(srgbRed: 0.45, green: 0.25, blue: 0.85, alpha: 1)])!
            g.draw(in: rect, angle: -60)
            NSColor(white: 1, alpha: 0.85).setFill()
            NSBezierPath(ovalIn: NSRect(x: 95, y: 130, width: 110, height: 110)).fill()
            NSColor(srgbRed: 0.2, green: 0.1, blue: 0.35, alpha: 0.9).setFill()
            NSBezierPath(rect: NSRect(x: 0, y: 0, width: 300, height: 110)).fill()
            return true
        }
    }
}

/// A fake desktop top: wallpaper, menu bar, and the notch.
private struct PreviewScene<Content: View>: View {
    let width: CGFloat
    let height: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.16, green: 0.20, blue: 0.45), Color(red: 0.55, green: 0.30, blue: 0.62),
                                    Color(red: 0.95, green: 0.55, blue: 0.45)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Rectangle().fill(.black.opacity(0.18)).frame(height: 32)
            HStack(spacing: 18) {
                Image(systemName: "apple.logo").font(.system(size: 14, weight: .semibold))
                Text("Finder").font(.system(size: 13, weight: .bold))
                if width > 700 {
                    ForEach(["File", "Edit", "View", "Go"], id: \.self) { Text($0).font(.system(size: 13)) }
                }
                Spacer()
                if width > 700 {
                    Image(systemName: "wifi")
                    Image(systemName: "battery.75percent")
                    Image(systemName: "sparkle")
                }
                Text("Mon 14 Dec").font(.system(size: 13))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(height: 32)
            content
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
