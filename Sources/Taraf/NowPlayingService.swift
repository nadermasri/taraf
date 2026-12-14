import AppKit
import SwiftUI

/// Reads what's playing in Apple Music or Spotify through AppleScript.
/// Only talks to a player that's already running, so it never launches one.
final class NowPlayingService: ObservableObject {
    enum Player: String {
        case music = "Music"
        case spotify = "Spotify"

        var bundleID: String {
            switch self {
            case .music: return "com.apple.Music"
            case .spotify: return "com.spotify.client"
            }
        }
    }

    @Published private(set) var player: Player?
    @Published private(set) var title = ""
    @Published private(set) var artist = ""
    @Published private(set) var album = ""
    @Published private(set) var isPlaying = false
    @Published private(set) var duration: Double = 0
    @Published private(set) var artwork: NSImage?
    @Published private(set) var accent: Color = .notchAccent

    private var position: Double = 0
    private var positionStamp = Date()
    private var trackKey = ""
    private var timer: Timer?
    private var scripts: [String: NSAppleScript] = [:]

    var hasTrack: Bool { !title.isEmpty }
    var showsLiveActivity: Bool { isPlaying && hasTrack }

    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        refresh()
    }

    func currentPosition(at date: Date) -> Double {
        let p = position + (isPlaying ? date.timeIntervalSince(positionStamp) : 0)
        return min(max(p, 0), max(duration, 0))
    }

    // MARK: - Polling

    func refresh() {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        var paused: (Player, [String])?

        for candidate in [Player.spotify, Player.music] where running.contains(candidate.bundleID) {
            guard let fields = query(candidate) else { continue }
            if fields[0] == "playing" {
                apply(candidate, fields)
                return
            }
            if paused == nil || candidate == player { paused = (candidate, fields) }
        }

        if let paused {
            apply(paused.0, paused.1)
        } else {
            clear()
        }
    }

    private func query(_ p: Player) -> [String]? {
        let source: String
        switch p {
        case .music:
            source = """
            tell application "Music"
                if player state is stopped then return "stopped"
                set t to current track
                return (player state as string) & "|#|" & (name of t) & "|#|" & (artist of t) & "|#|" & (album of t) & "|#|" & (duration of t) & "|#|" & (player position) & "|#|"
            end tell
            """
        case .spotify:
            source = """
            tell application "Spotify"
                if player state is stopped then return "stopped"
                set t to current track
                return (player state as string) & "|#|" & (name of t) & "|#|" & (artist of t) & "|#|" & (album of t) & "|#|" & ((duration of t) / 1000) & "|#|" & (player position) & "|#|" & (artwork url of t)
            end tell
            """
        }
        guard let out = run(source, key: "query-\(p.rawValue)") else { return nil }
        let fields = out.components(separatedBy: "|#|")
        return fields.count >= 7 ? fields : nil
    }

    private func apply(_ p: Player, _ f: [String]) {
        let number: (String) -> Double = { Double($0.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        let key = "\(p.rawValue)|\(f[1])|\(f[2])|\(f[3])"

        player = p
        isPlaying = f[0] == "playing"
        title = f[1]
        artist = f[2]
        album = f[3]
        duration = number(f[4])
        position = number(f[5])
        positionStamp = Date()

        if key != trackKey {
            trackKey = key
            loadArtwork(for: p, url: f[6])
        }
    }

    private func clear() {
        guard player != nil || hasTrack else { return }
        player = nil
        title = ""
        artist = ""
        album = ""
        isPlaying = false
        duration = 0
        position = 0
        artwork = nil
        accent = .notchAccent
        trackKey = ""
    }

    private func loadArtwork(for p: Player, url: String) {
        switch p {
        case .spotify:
            guard let u = URL(string: url) else { setArtwork(nil); return }
            URLSession.shared.dataTask(with: u) { [weak self] data, _, _ in
                let image = data.flatMap(NSImage.init(data:))
                DispatchQueue.main.async { self?.setArtwork(image) }
            }.resume()
        case .music:
            let script = NSAppleScript(source: "tell application \"Music\" to get raw data of artwork 1 of current track")
            var error: NSDictionary?
            let result = script?.executeAndReturnError(&error)
            setArtwork(result.flatMap { NSImage(data: $0.data) })
        }
    }

    private func setArtwork(_ image: NSImage?) {
        withAnimation(.easeInOut(duration: 0.3)) {
            artwork = image
            accent = image?.vibrantAverageColor.map(Color.init(nsColor:)) ?? .notchAccent
        }
    }

    // MARK: - Controls

    func playPause() { send("playpause") }
    func next() { send("next track") }
    func previous() { send("previous track") }

    private func send(_ command: String) {
        guard let player else { return }
        _ = run("tell application \"\(player.rawValue)\" to \(command)", key: "\(player.rawValue)-\(command)")
        if command == "playpause" {
            // Feel instant; the next poll confirms.
            position = currentPosition(at: Date())
            positionStamp = Date()
            isPlaying.toggle()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.refresh() }
    }

    func openPlayer() {
        let id = (player ?? .music).bundleID
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }

    private func run(_ source: String, key: String) -> String? {
        let script: NSAppleScript
        if let cached = scripts[key] {
            script = cached
        } else {
            guard let s = NSAppleScript(source: source) else { return nil }
            scripts[key] = s
            script = s
        }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        if error != nil { return nil }
        return result.stringValue
    }
}

extension Color {
    static let notchAccent = Color(red: 0.58, green: 0.47, blue: 1.0)
}

extension NSImage {
    /// The image's average color, pushed brighter and more saturated so it glows on black.
    var vibrantAverageColor: NSColor? {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let base = NSColor(srgbRed: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255,
                           blue: CGFloat(pixel[2]) / 255, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        base.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        if s < 0.12 { return NSColor(srgbRed: 0.85, green: 0.85, blue: 0.9, alpha: 1) }
        return NSColor(hue: h, saturation: min(s * 1.25, 0.85), brightness: max(b, 0.85), alpha: 1)
    }
}
