import AppKit
import Carbon

/// Notices the brightness keys without any permission, by registering just those two keys
/// as hotkeys. macOS still changes the brightness and shows its own pop-up; this only
/// reports the new level so the notch can show it too.
final class BrightnessKeys {
    private var hotKeys: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private var timer: Timer?
    private var held = false
    private var onChange: ((Float) -> Void)?

    func start(_ onChange: @escaping (Float) -> Void) {
        self.onChange = onChange
        guard handler == nil, Brightness.isAvailable else { return }
        var events = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]
        InstallEventHandler(GetApplicationEventTarget(), { _, event, info in
            guard let event, let info else { return OSStatus(eventNotHandledErr) }
            let me = Unmanaged<BrightnessKeys>.fromOpaque(info).takeUnretainedValue()
            me.key(down: GetEventKind(event) == UInt32(kEventHotKeyPressed))
            return noErr
        }, events.count, &events, Unmanaged.passUnretained(self).toOpaque(), &handler)
        for code: UInt32 in [144, 145] {   // brightness up, down
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x5452_4146, id: code)   // "TRAF"
            if RegisterEventHotKey(code, 0, id, GetApplicationEventTarget(), 0, &ref) == noErr, let ref { hotKeys.append(ref) }
        }
    }

    func stop() {
        hotKeys.forEach { UnregisterEventHotKey($0) }
        hotKeys = []
        if let handler { RemoveEventHandler(handler) }
        handler = nil
        timer?.invalidate()
        timer = nil
    }

    /// Follows the level while the key is held and for a moment after, as macOS fades it.
    private func key(down: Bool) {
        held = down
        onChange?(Brightness.level)
        timer?.invalidate()
        var ticksLeft = 8
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            self.onChange?(Brightness.level)
            if !self.held { ticksLeft -= 1 }
            if ticksLeft <= 0 { t.invalidate() }
        }
    }
}
