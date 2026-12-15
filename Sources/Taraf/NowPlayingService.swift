import AppKit
import SwiftUI
import Combine

/// What's playing anywhere on the Mac: Anghami, Spotify, Music, a browser tab…
final class NowPlayingService: ObservableObject {
    @Published private(set) var appBundleID: String?
    @Published private(set) var title = ""
    @Published private(set) var artist = ""
    @Published private(set) var album = ""
    @Published private(set) var isPlaying = false
    @Published private(set) var duration: Double = 0
    /// Whether the player accepts jumps to a position. Anghami doesn't.
    @Published private(set) var canSeek = true
    @Published private(set) var artwork: NSImage?
    @Published private(set) var albumAccent: Color = AppSettings.AccentStyle.violet.color

    private let settings = AppSettings.shared
    private let bridge = MediaRemoteBridge()
    private var position: Double = 0
    private var positionStamp = Date()
    private var trackKey = ""
    private var artworkIsFromPlayer = false
    private var emptyCount = 0
    private var ignorePlayStateUntil = Date.distantPast
    private var ignorePositionUntil = Date.distantPast
    private var artworkCache: [String: NSImage] = [:]
    /// Song lengths from the iTunes lookup, for players (Anghami) that report 0.
    private var durationCache: [String: Double] = [:]
    private var cancellables = Set<AnyCancellable>()

    var hasTrack: Bool { !title.isEmpty }
    var showsLiveActivity: Bool { settings.showLiveActivity && isPlaying && hasTrack }

    /// The accent used everywhere in the UI.
    var accent: Color {
        settings.accentStyle == .albumArt ? albumAccent : settings.accentStyle.color
    }

    var appName: String? {
        guard let id = appBundleID,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    var appIcon: NSImage? {
        guard let id = appBundleID,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    init() {
        // Redraw when accent or live-activity settings change.
        settings.objectWillChange
            .sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &cancellables)

        bridge.onUpdate = { [weak self] in self?.apply($0) }
        bridge.start()
    }

    deinit { bridge.stop() }

    func stop() { bridge.stop() }

    func currentPosition(at date: Date) -> Double {
        let p = position + (isPlaying ? date.timeIntervalSince(positionStamp) : 0)
        return duration > 0 ? min(max(p, 0), duration) : max(p, 0)
    }

    // MARK: - Updates

    private func apply(_ s: MediaRemoteBridge.Snapshot) {
        guard let t = s.title, !t.isEmpty else {
            // Players briefly report nothing between songs; don't flicker.
            emptyCount += 1
            if emptyCount >= 3 { clear() }
            return
        }
        emptyCount = 0
        let seekable = s.canSeek ?? true
        if seekable != canSeek { canSeek = seekable }

        let key = "\(s.bundle ?? "")|\(t)|\(s.artist ?? "")"
        let newTrack = key != trackKey

        appBundleID = s.bundle
        title = t
        artist = s.artist ?? ""
        album = s.album ?? ""
        if let d = s.duration, d > 0 { duration = d } else { duration = durationCache[key] ?? 0 }
        if Date() >= ignorePlayStateUntil || newTrack {
            isPlaying = s.playing
        }
        let settled = Date() >= ignorePositionUntil
        if let e = s.elapsed, newTrack || (settled && (abs(e - currentPosition(at: Date())) > 1.5 || !isPlaying)) {
            position = e
            positionStamp = Date()
        }

        if newTrack {
            trackKey = key
            artworkIsFromPlayer = false
            if let cached = artworkCache[key] {
                setArtwork(cached)
            } else {
                setArtwork(nil)
                if s.artwork == nil || duration <= 0 { lookUp(key: key, title: t, artist: artist) }
            }
        }

        if let b64 = s.artwork, !artworkIsFromPlayer,
           let data = Data(base64Encoded: b64), let image = NSImage(data: data) {
            artworkIsFromPlayer = true
            artworkCache[key] = image
            setArtwork(image)
        }
    }

    private func clear() {
        guard hasTrack || appBundleID != nil else { return }
        appBundleID = nil
        title = ""
        artist = ""
        album = ""
        isPlaying = false
        duration = 0
        position = 0
        trackKey = ""
        setArtwork(nil)
    }

    private func setArtwork(_ image: NSImage?) {
        withAnimation(.easeInOut(duration: 0.3)) {
            artwork = image
            albumAccent = image?.vibrantAverageColor.map(Color.init(nsColor:)) ?? AppSettings.AccentStyle.violet.color
        }
    }

    /// Anghami doesn't share cover art or song length with macOS, so find them in the iTunes catalogue.
    private func lookUp(key: String, title: String, artist: String) {
        guard settings.fetchArtworkOnline else { return }
        var comps = URLComponents(string: "https://itunes.apple.com/search")!
        comps.queryItems = [
            URLQueryItem(name: "term", value: "\(artist) \(title)"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "1"),
        ]
        guard let url = comps.url else { return }

        struct Response: Decodable {
            struct Item: Decodable { let artworkUrl100: String?; let trackTimeMillis: Double? }
            let results: [Item]
        }

        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data,
                  let res = try? JSONDecoder().decode(Response.self, from: data),
                  let first = res.results.first else { return }
            if let ms = first.trackTimeMillis, ms > 0 {
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.durationCache[key] = ms / 1000
                    if self.trackKey == key && self.duration <= 0 { self.duration = ms / 1000 }
                }
            }
            guard !(self?.artworkIsFromPlayer ?? true),
                  let small = first.artworkUrl100,
                  let big = URL(string: small.replacingOccurrences(of: "100x100bb", with: "600x600bb")) else { return }
            URLSession.shared.dataTask(with: big) { data, _, _ in
                guard let data, let image = NSImage(data: data) else { return }
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.artworkCache[key] = image
                    if self.trackKey == key && !self.artworkIsFromPlayer { self.setArtwork(image) }
                }
            }.resume()
        }.resume()
    }

    /// Fills in sample data (used to render README screenshots).
    func setPreview(title: String, artist: String, app: String, artwork: NSImage, duration: Double, position: Double) {
        bridge.stop()
        appBundleID = app
        self.title = title
        self.artist = artist
        isPlaying = true
        self.duration = duration
        self.position = position
        positionStamp = Date()
        self.artwork = artwork
        albumAccent = artwork.vibrantAverageColor.map(Color.init(nsColor:)) ?? .notchAccent
    }

    // MARK: - Controls

    func playPause() {
        bridge.send(.togglePlayPause)
        position = currentPosition(at: Date())
        positionStamp = Date()
        isPlaying.toggle()
        ignorePlayStateUntil = Date().addingTimeInterval(1.5)
    }

    func seek(to seconds: Double) {
        let target = duration > 0 ? min(max(seconds, 0), duration) : max(seconds, 0)
        bridge.seek(to: target)
        position = target
        positionStamp = Date()
        // The player takes a moment to report the new spot; don't snap back meanwhile.
        ignorePositionUntil = Date().addingTimeInterval(2)
    }

    func next() { bridge.send(.next) }
    func previous() { bridge.send(.previous) }

    /// Brings the current player forward, or opens a music app if nothing is playing.
    func openPlayer() {
        let candidates = [appBundleID, "com.anghami.anghami", "com.spotify.client", "com.apple.Music"].compactMap { $0 }
        for id in candidates {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                NSWorkspace.shared.openApplication(at: url, configuration: .init())
                return
            }
        }
    }
}

extension Color {
    static let notchAccent = AppSettings.AccentStyle.violet.color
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
