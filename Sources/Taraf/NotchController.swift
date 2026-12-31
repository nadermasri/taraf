import AppKit
import Combine
import SwiftUI

/// A borderless, transparent panel that floats above the menu bar.
final class NotchPanel: NSPanel {
    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        acceptsMouseMovedEvents = true
        // Take the keyboard only when a text field is clicked.
        becomesKeyOnlyIfNeeded = true
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // Don't let AppKit push the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

/// Owns the panel, watches the mouse, and decides when the notch opens and closes.
final class NotchController {
    let vm = NotchViewModel()
    let nowPlaying = NowPlayingService()
    let battery = BatteryService()
    let shelf = ShelfStore()
    let settings = AppSettings.shared
    let calendar = CalendarService()
    let todos = TodoStore()
    let notes = NotesStore()
    private let unlock = UnlockWatcher()
    private let lockFace = LockScreenFace()
    /// Lets Settings play the animation on demand.
    static var previewUnlock: (() -> Void)?
    let clipboard = ClipboardStore()
    let mediaKeys = MediaKeyService()
    let bluetooth = BluetoothService()
    private var settingsObserver: Any?

    private let panel = NotchPanel()
    private var screen: NSScreen = NotchController.notchScreen()
    private var monitors: [Any] = []
    private var expandWork: DispatchWorkItem?
    private var collapseWork: DispatchWorkItem?
    private var watchdog: Timer?

    /// The panel is always this big; only the black shape inside it animates.
    private let windowSize = CGSize(width: 760, height: 320)

    init() {
        SettingsWindowController.shared.todos = todos
        SettingsWindowController.shared.calendar = calendar
        let root = NotchRootView()
            .environmentObject(vm)
            .environmentObject(nowPlaying)
            .environmentObject(battery)
            .environmentObject(shelf)
            .environmentObject(settings)
            .environmentObject(calendar)
            .environmentObject(todos)
            .environmentObject(notes)
            .environmentObject(clipboard)

        let host = NSHostingView(rootView: root)
        host.sizingOptions = []
        panel.contentView = host

        reposition()
        panel.orderFrontRegardless()
        startMonitoring()
        startActivities()
    }

    // MARK: - Pop-ups

    private func startActivities() {
        battery.onEvent = { [weak self] event in
            guard let self, self.settings.chargingAlerts else { return }
            switch event {
            case .pluggedIn(let level): self.vm.show(.charging(level: level, pluggedIn: true), for: 3)
            case .unplugged(let level): self.vm.show(.charging(level: level, pluggedIn: false), for: 2)
            case .low(let level): self.vm.show(.lowBattery(level: level), for: 4)
            }
        }

        mediaKeys.onVolume = { [weak self] level, muted in self?.vm.show(.volume(level: level, muted: muted)) }
        mediaKeys.onBrightness = { [weak self] level in self?.vm.show(.brightness(level: level)) }
        if settings.replaceSystemHUD { mediaKeys.enable(alongside: settings.hudAlongsideSystem) }

        bluetooth.onDevice = { [weak self] device in
            guard let self, self.settings.deviceAlerts else { return }
            self.vm.show(.device(device), for: device.connected ? 5 : 2.5)
        }
        bluetooth.onBatteryUpdate = { [weak self] device in
            guard let self, case .device(let shown)? = self.vm.activity, shown.name == device.name else { return }
            self.vm.update(.device(device))
        }
        bluetooth.start()

        unlock.onLock = { [weak self] in
            guard let self, self.settings.unlockAnimation else { return }
            self.lockFace.locked(screen: Self.notchScreen(), notchSize: self.vm.notchSize)
        }
        unlock.onUnlock = { [weak self] in
            guard let self, self.settings.unlockAnimation else { return }
            // Already winking on the lock screen? Then the notch doesn't need to.
            if self.lockFace.unlocked() { return }
            guard !self.vm.isExpanded else { return }
            self.vm.show(.unlock(welcome: false), for: 2.1)
        }
        unlock.onLogin = { [weak self] in
            guard let self, self.settings.welcomeBack, !self.vm.isExpanded else { return }
            self.vm.show(.unlock(welcome: true), for: 3.2)
        }
        unlock.start()
        Self.previewUnlock = { [weak self] in self?.vm.show(.unlock(welcome: false), for: 2.1) }

        // Follow the volume/brightness settings when they change.
        settingsObserver = settings.$replaceSystemHUD.combineLatest(settings.$hudAlongsideSystem).dropFirst().sink { [weak self] on, alongside in
            if on { self?.mediaKeys.enable(alongside: alongside) } else { self?.mediaKeys.disable() }
        }
    }

    static func notchScreen() -> NSScreen {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 }
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }

    func reposition() {
        screen = Self.notchScreen()
        let frame = screen.frame

        if screen.safeAreaInsets.top > 0,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            vm.notchSize = CGSize(width: frame.width - left.width - right.width,
                                  height: screen.safeAreaInsets.top)
            vm.hasPhysicalNotch = true
        } else {
            // No notch: draw a small virtual one in the menu bar.
            let menuBar = max(frame.maxY - screen.visibleFrame.maxY, 24)
            vm.notchSize = CGSize(width: 190, height: menuBar)
            vm.hasPhysicalNotch = false
        }

        panel.setFrame(
            NSRect(x: frame.midX - windowSize.width / 2,
                   y: frame.maxY - windowSize.height,
                   width: windowSize.width,
                   height: windowSize.height),
            display: true
        )
    }

    // MARK: - Mouse tracking

    private func startMonitoring() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            self?.handleMouse()
        }) { monitors.append(global) }

        // A click anywhere else closes the notch (useful after typing a to-do).
        if let click = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            guard let self, self.vm.isExpanded, !self.activeRect().contains(NSEvent.mouseLocation) else { return }
            self.collapse()
        }) { monitors.append(click) }

        // Escape closes it too, while it has keyboard focus.
        if let esc = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard let self, event.keyCode == 53, self.vm.isExpanded, !self.vm.isEditing else { return event }
            self.collapse()
            return nil
        }) { monitors.append(esc) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handleMouse()
            return event
        }) { monitors.append(local) }

        // Two-finger horizontal swipe on the open notch switches tabs.
        if let scroll = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel, handler: { [weak self] event in
            guard let self else { return event }
            return self.handleScroll(event) ? nil : event
        }) { monitors.append(scroll) }
    }

    private var swipeAccumulator: CGFloat = 0
    private var swipeConsumed = false

    /// Returns true when the event was used for a tab swipe.
    private func handleScroll(_ event: NSEvent) -> Bool {
        guard vm.isExpanded, settings.swipeBetweenTabs, event.hasPreciseScrollingDeltas else { return false }

        if event.phase == .began {
            swipeAccumulator = 0
            swipeConsumed = false
        }
        if event.phase == .ended || event.phase == .cancelled || event.momentumPhase != [] {
            if event.phase == .ended || event.phase == .cancelled { swipeAccumulator = 0 }
            return swipeConsumed
        }

        // The shelf scrolls sideways itself once it's full; leave it alone there.
        if vm.tab == .shelf && shelf.items.count > 5 { return false }
        // The notes row scrolls sideways once it is wider than the panel.
        if vm.tab == .notes && notes.notes.count > 3 { return false }

        let dx = event.scrollingDeltaX
        guard abs(dx) > abs(event.scrollingDeltaY) else { return false }
        swipeAccumulator += dx

        if !swipeConsumed && abs(swipeAccumulator) > 45 {
            swipeConsumed = true
            // Fingers moving left (content moves left) goes to the next tab.
            let natural = event.isDirectionInvertedFromDevice
            let forward = natural ? swipeAccumulator < 0 : swipeAccumulator > 0
            if vm.step(forward ? 1 : -1), settings.hapticsEnabled {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
        }
        return true
    }

    /// The area (in screen coordinates) that counts as "on the notch" right now.
    private func activeRect() -> NSRect {
        let frame = screen.frame
        if vm.isExpanded {
            let size = vm.expandedSize
            let w = size.width + 2 * NotchViewModel.expandedTopRadius
            return NSRect(x: frame.midX - w / 2, y: frame.maxY - size.height, width: w, height: size.height + 10)
                .insetBy(dx: -12, dy: -14)
        } else {
            let size = vm.collapsedSize(liveActivity: nowPlaying.showsLiveActivity || calendar.soonEvent != nil)
            let w = size.width + 24
            let h = size.height + 4
            return NSRect(x: frame.midX - w / 2, y: frame.maxY - h, width: w, height: h + 10)
        }
    }

    private func handleMouse() {
        let inside = activeRect().contains(NSEvent.mouseLocation)

        if inside {
            collapseWork?.cancel()
            collapseWork = nil
            if !vm.isExpanded && expandWork == nil {
                let work = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.expandWork = nil
                    if self.activeRect().contains(NSEvent.mouseLocation) { self.expand() }
                }
                expandWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + settings.hoverDelay, execute: work)
            }
        } else {
            expandWork?.cancel()
            expandWork = nil
            // While typing, stay open until a click elsewhere or Escape.
            if vm.isExpanded && collapseWork == nil && !vm.isEditing {
                let work = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.collapseWork = nil
                    if !self.activeRect().contains(NSEvent.mouseLocation) { self.collapse() }
                }
                collapseWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: work)
            }
        }

        panel.ignoresMouseEvents = !(inside || vm.isExpanded)
    }

    private func expand() {
        guard !vm.isExpanded else { return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.74)) {
            vm.isExpanded = true
        }
        panel.ignoresMouseEvents = false
        if settings.hapticsEnabled {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
        battery.update()
        calendar.reload()

        // Safety net in case a mouse-exit event is missed.
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            self?.handleMouse()
        }
    }

    private func collapse() {
        guard vm.isExpanded else { return }
        watchdog?.invalidate()
        watchdog = nil
        vm.isEditing = false
        panel.makeFirstResponder(nil)
        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
            vm.isExpanded = false
        }
        panel.ignoresMouseEvents = true
        if !vm.visibleTabs.contains(vm.tab) || (vm.tab == .shelf && shelf.items.isEmpty) { vm.tab = .home }
    }
}
