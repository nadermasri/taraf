import AppKit
import AudioToolbox
import CoreAudio

/// Replaces the macOS volume and brightness pop-up with one in the notch.
///
/// It listens for the volume/brightness/mute keys with an event tap, which needs
/// Accessibility permission, swallows them, changes the value itself and tells
/// the notch to show its own HUD.
final class MediaKeyService {
    var onVolume: ((Float, Bool) -> Void)?
    var onBrightness: ((Float) -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var permissionTimer: Timer?
    private let volumeWatcher = VolumeWatcher()

    var isTrusted: Bool { AXIsProcessTrusted() }

    /// Starts if allowed; otherwise asks for Accessibility and starts once granted.
    func enable(prompt: Bool) {
        volumeWatcher.start { [weak self] level, muted in self?.onVolume?(level, muted) }
        if AXIsProcessTrusted() {
            installTap()
            return
        }
        if prompt {
            let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
        }
        permissionTimer?.invalidate()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
            guard AXIsProcessTrusted() else { return }
            t.invalidate()
            self?.installTap()
        }
    }

    func disable() {
        volumeWatcher.stop()
        permissionTimer?.invalidate()
        permissionTimer = nil
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
    }

    // MARK: - Event tap

    private static let systemDefined: UInt32 = 14   // NX_SYSDEFINED

    private enum Key: Int {
        case soundUp = 0, soundDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7
    }

    private func installTap() {
        guard tap == nil else { return }
        // Volume keys arrive as NX_SYSDEFINED media keys. On Apple Silicon MacBooks the
        // brightness keys (F1/F2) arrive as ordinary key presses instead, so listen for both.
        let mask = CGEventMask(1 << Self.systemDefined)
            | CGEventMask(1 << CGEventType.keyDown.rawValue)
            | CGEventMask(1 << CGEventType.keyUp.rawValue)
        let me = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, info in
                guard let info else { return Unmanaged.passUnretained(event) }
                let service = Unmanaged<MediaKeyService>.fromOpaque(info).takeUnretainedValue()
                return service.handle(type: type, event: event)
            },
            userInfo: me
        ) else {
            NSLog("Taraf: couldn't create the media key tap")
            return
        }
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = src
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        if type == .keyDown || type == .keyUp {
            return handleBrightnessKey(type: type, event: event)
        }
        guard type.rawValue == Self.systemDefined,
              let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == 8 else {
            return Unmanaged.passUnretained(event)
        }
        let data = ns.data1
        guard let key = Key(rawValue: (data & 0xFFFF0000) >> 16) else { return Unmanaged.passUnretained(event) }
        let isDown = ((data & 0x0000FF00) >> 8) == 0x0A

        // Option+Shift gives quarter steps, like macOS.
        let fine = ns.modifierFlags.contains(.option) && ns.modifierFlags.contains(.shift)
        let step: Float = fine ? 1 / 64 : 1 / 16

        switch key {
        case .soundUp, .soundDown, .mute:
            guard Volume.isAvailable else { return Unmanaged.passUnretained(event) }
            if isDown {
                if key == .mute {
                    Volume.muted.toggle()
                } else {
                    let delta = key == .soundUp ? step : -step
                    let v = min(max(Volume.level + delta, 0), 1)
                    Volume.level = v
                    Volume.muted = v == 0
                }
                onVolume?(Volume.level, Volume.muted)
            }
            return nil
        case .brightnessUp, .brightnessDown:
            guard Brightness.isAvailable else { return Unmanaged.passUnretained(event) }
            if isDown { changeBrightness(up: key == .brightnessUp, fine: fine) }
            return nil
        }
    }

    /// Key codes the built-in keyboard sends for the brightness keys.
    private static let brightnessUpKey: Int64 = 144
    private static let brightnessDownKey: Int64 = 145

    private func handleBrightnessKey(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        guard code == Self.brightnessUpKey || code == Self.brightnessDownKey, Brightness.isAvailable else {
            return Unmanaged.passUnretained(event)
        }
        // Holding the key repeats keyDown; the matching keyUp is swallowed too.
        if type == .keyDown {
            let flags = event.flags
            changeBrightness(up: code == Self.brightnessUpKey,
                             fine: flags.contains(.maskAlternate) && flags.contains(.maskShift))
        }
        return nil
    }

    private func changeBrightness(up: Bool, fine: Bool) {
        let step: Float = fine ? 1 / 64 : 1 / 16
        Brightness.level = min(max(Brightness.level + (up ? step : -step), 0), 1)
        onBrightness?(Brightness.level)
    }
}

// MARK: - Volume changes from anywhere

/// Notices volume changes that don't come from the keyboard: buttons on AirPods and
/// other headphones, the Control Center slider, other apps. Follows the output device
/// when you switch speakers or headphones.
final class VolumeWatcher {
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var last: (level: Float, muted: Bool)?
    private var onChange: ((Float, Bool) -> Void)?
    private var running = false

    private var defaultDeviceAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)
    private var volumeAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain)
    private var muteAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain)

    private lazy var deviceChanged: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.follow(notify: false)
    }
    private lazy var valueChanged: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.check()
    }

    func start(_ onChange: @escaping (Float, Bool) -> Void) {
        self.onChange = onChange
        guard !running else { return }
        running = true
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultDeviceAddress, .main, deviceChanged)
        follow(notify: false)
    }

    func stop() {
        guard running else { return }
        running = false
        AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultDeviceAddress, .main, deviceChanged)
        detach()
    }

    /// Moves the listeners to the current output device. Switching devices isn't a volume
    /// change, so it doesn't pop anything up.
    private func follow(notify: Bool) {
        detach()
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &defaultDeviceAddress, 0, nil, &size, &id)
        device = id
        guard id != kAudioObjectUnknown else { return }
        if AudioObjectHasProperty(id, &volumeAddress) {
            AudioObjectAddPropertyListenerBlock(id, &volumeAddress, .main, valueChanged)
        }
        if AudioObjectHasProperty(id, &muteAddress) {
            AudioObjectAddPropertyListenerBlock(id, &muteAddress, .main, valueChanged)
        }
        last = (Volume.level, Volume.muted)
    }

    private func detach() {
        guard device != kAudioObjectUnknown else { return }
        AudioObjectRemovePropertyListenerBlock(device, &volumeAddress, .main, valueChanged)
        AudioObjectRemovePropertyListenerBlock(device, &muteAddress, .main, valueChanged)
        device = AudioObjectID(kAudioObjectUnknown)
    }

    private var pending: DispatchWorkItem?

    private func check() {
        let now = (level: Volume.level, muted: Volume.muted)
        defer { last = now }
        guard let last, abs(now.level - last.level) > 0.001 || now.muted != last.muted else { return }
        // Headphone buttons make macOS show its own pop-up, which apps can't hide.
        // Give it a moment to appear, and only show Taraf's if macOS didn't, so
        // there is never a double pop-up.
        pending?.cancel()
        var tries = 0
        func decide() {
            tries += 1
            if Self.systemVolumeHUDVisible() { return }
            if tries < 3 {
                let work = DispatchWorkItem { decide() }
                pending = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: work)
            } else {
                onChange?(Volume.level, Volume.muted)
            }
        }
        decide()
    }

    /// The macOS volume/brightness pop-up: a small MenuBarAgent window under the menu bar.
    static func systemVolumeHUDVisible() -> Bool {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.contains { w in
            guard (w[kCGWindowOwnerName as String] as? String) == "MenuBarAgent",
                  let layer = w[kCGWindowLayer as String] as? Int, layer >= 100,
                  let b = w[kCGWindowBounds as String] as? [String: Double],
                  let height = b["Height"], let width = b["Width"] else { return false }
            return height < 260 && width < 500
        }
    }
}

// MARK: - Volume (CoreAudio)

enum Volume {
    private static var device: AudioObjectID {
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id)
        return id
    }

    private static var volumeAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain)

    private static var muteAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain)

    /// False for outputs like HDMI whose volume macOS can't change.
    static var isAvailable: Bool {
        var settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(device, &volumeAddress, &settable) == noErr && settable.boolValue
    }

    static var level: Float {
        get {
            var v: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            AudioObjectGetPropertyData(device, &volumeAddress, 0, nil, &size, &v)
            return v
        }
        set {
            var v = Float32(newValue)
            AudioObjectSetPropertyData(device, &volumeAddress, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
        }
    }

    static var muted: Bool {
        get {
            var m: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            AudioObjectGetPropertyData(device, &muteAddress, 0, nil, &size, &m)
            return m != 0
        }
        set {
            var m: UInt32 = newValue ? 1 : 0
            AudioObjectSetPropertyData(device, &muteAddress, 0, nil, UInt32(MemoryLayout<UInt32>.size), &m)
        }
    }
}

// MARK: - Built-in display brightness (DisplayServices)

enum Brightness {
    private typealias Getter = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Setter = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static let getter: Getter? = dlsym(handle, "DisplayServicesGetBrightness").map { unsafeBitCast($0, to: Getter.self) }
    private static let setter: Setter? = dlsym(handle, "DisplayServicesSetBrightness").map { unsafeBitCast($0, to: Setter.self) }

    private static var builtInDisplay: CGDirectDisplayID? {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)
        return ids.first { CGDisplayIsBuiltin($0) != 0 }
    }

    static var isAvailable: Bool { getter != nil && setter != nil && builtInDisplay != nil }

    static var level: Float {
        get {
            guard let id = builtInDisplay, let getter else { return 0 }
            var v: Float = 0
            _ = getter(id, &v)
            return v
        }
        set {
            guard let id = builtInDisplay, let setter else { return }
            _ = setter(id, newValue)
        }
    }
}
