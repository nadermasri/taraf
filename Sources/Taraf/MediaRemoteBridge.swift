import Foundation

/// Reads the system-wide "Now Playing" info (Anghami, Spotify, Music, browsers…)
/// and sends media commands.
///
/// macOS only lets Apple-signed processes read Now Playing, so this runs a small
/// JavaScript-for-Automation script through the built-in `/usr/bin/osascript`,
/// which prints one JSON line per second.
final class MediaRemoteBridge {
    struct Snapshot: Decodable {
        var playing: Bool
        var title: String?
        var artist: String?
        var album: String?
        var duration: Double?
        var elapsed: Double?
        var bundle: String?
        /// False when the player ignores "jump to a position" (Anghami).
        var canSeek: Bool?
        var artwork: String?   // base64, only sent when it changes
        var error: String?
    }

    enum Command: Int {
        case play = 0, pause = 1, togglePlayPause = 2, next = 4, previous = 5
    }

    var onUpdate: ((Snapshot) -> Void)?

    private var process: Process?
    private var buffer = Data()
    private var stopped = false
    private var restartDelay: TimeInterval = 1

    func start() {
        stopped = false
        launch()
    }

    func stop() {
        stopped = true
        process?.terminate()
        process = nil
    }

    func send(_ command: Command) {
        run(Self.commandScript(command.rawValue))
    }

    /// Jumps the current song to a point, in seconds.
    func seek(to seconds: Double) {
        run("""
        ObjC.import('Foundation');
        $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/').load;
        ObjC.bindFunction('MRMediaRemoteSetElapsedTime', ['void', ['double']]);
        $.MRMediaRemoteSetElapsedTime(\(max(0, seconds)));
        delay(0.5);
        """)
    }

    private func run(_ script: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-l", "JavaScript", "-e", script]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
    }

    // MARK: - Reader process

    private func launch() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-l", "JavaScript", "-e", Self.readerScript]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            DispatchQueue.main.async { self?.consume(data) }
        }

        p.terminationHandler = { [weak self] _ in
            pipe.fileHandleForReading.readabilityHandler = nil
            DispatchQueue.main.async {
                guard let self, !self.stopped else { return }
                // Restart with backoff if the helper dies.
                let delay = self.restartDelay
                self.restartDelay = min(self.restartDelay * 2, 30)
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    guard let self, !self.stopped else { return }
                    self.launch()
                }
            }
        }

        do {
            try p.run()
            process = p
        } catch {
            NSLog("Taraf: couldn't start Now Playing helper: \(error)")
        }
    }

    private func consume(_ data: Data) {
        buffer.append(data)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<newline]
            buffer.removeSubrange(buffer.startIndex...newline)
            guard let snap = try? JSONDecoder().decode(Snapshot.self, from: line) else { continue }
            restartDelay = 1
            onUpdate?(snap)
        }
    }

    // MARK: - Scripts

    private static let readerScript = #"""
    ObjC.import('Foundation');
    $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/').load;
    var R = $.NSClassFromString('MRNowPlayingRequest');
    var out = $.NSFileHandle.fileHandleWithStandardOutput;
    var lastKey = null, artSent = false;
    function some(v) { return v !== undefined && v !== null && !v.isNil(); }
    while (true) {
      var o = { playing: false };
      try {
        var item = R.localNowPlayingItem;
        var info = some(item) ? item.nowPlayingInfo : null;
        if (some(info)) {
          var g = function (k) {
            var v = info.objectForKey('kMRMediaRemoteNowPlayingInfo' + k);
            return some(v) ? ObjC.unwrap(v) : null;
          };
          o.title = g('Title'); o.artist = g('Artist'); o.album = g('Album');
          o.duration = g('Duration');
          o.playing = !!R.localIsPlaying;
          var elapsed = g('ElapsedTime') || 0;
          var rate = g('PlaybackRate');
          var ts = info.objectForKey('kMRMediaRemoteNowPlayingInfoTimestamp');
          if (o.playing && some(ts)) elapsed += -ts.timeIntervalSinceNow * (rate || 1);
          o.elapsed = elapsed;
          var key = o.title + '|' + o.artist + '|' + o.album;
          if (key !== lastKey) { lastKey = key; artSent = false; }
          if (!artSent) {
            var art = info.objectForKey('kMRMediaRemoteNowPlayingInfoArtworkData');
            if (some(art) && art.length > 0) {
              o.artwork = ObjC.unwrap(art.base64EncodedStringWithOptions(0));
              artSent = true;
            }
          }
        } else {
          lastKey = null; artSent = false;
        }
        var path = R.localNowPlayingPlayerPath;
        if (some(path) && some(path.client)) o.bundle = ObjC.unwrap(path.client.bundleIdentifier);
        var cmds = R.localSupportedCommands;
        if (some(cmds)) {
          o.canSeek = false;
          for (var i = 0; i < cmds.count; i++) {
            var d = ObjC.unwrap(cmds.objectAtIndex(i).description);
            if (/PlaybackPosition|SeekTo/i.test(d) && /enabled = 1/.test(d)) { o.canSeek = true; break; }
          }
        }
      } catch (e) { o.error = String(e); }
      out.writeData($(JSON.stringify(o) + '\n').dataUsingEncoding($.NSUTF8StringEncoding));
      delay(1);
    }
    """#

    private static func commandScript(_ command: Int) -> String {
        """
        ObjC.import('Foundation');
        $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/').load;
        ObjC.bindFunction('MRMediaRemoteSendCommand', ['bool', ['int', 'id']]);
        $.MRMediaRemoteSendCommand(\(command), $());
        // The command is delivered asynchronously; quitting right away drops it.
        delay(0.5);
        """
    }
}
