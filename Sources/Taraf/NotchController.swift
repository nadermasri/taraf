import AppKit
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

    private let panel = NotchPanel()
    private var screen: NSScreen = NotchController.notchScreen()
    private var monitors: [Any] = []
    private var expandWork: DispatchWorkItem?
    private var collapseWork: DispatchWorkItem?
    private var watchdog: Timer?

    /// The panel is always this big; only the black shape inside it animates.
    private let windowSize = CGSize(width: 760, height: 320)

    init() {
        let root = NotchRootView()
            .environmentObject(vm)
            .environmentObject(nowPlaying)
            .environmentObject(battery)
            .environmentObject(shelf)

        let host = NSHostingView(rootView: root)
        host.sizingOptions = []
        panel.contentView = host

        reposition()
        panel.orderFrontRegardless()
        startMonitoring()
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
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handleMouse()
            return event
        }) { monitors.append(local) }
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
            let w = vm.collapsedBodyWidth(liveActivity: nowPlaying.showsLiveActivity) + 24
            let h = vm.notchSize.height + 4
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
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.07, execute: work)
            }
        } else {
            expandWork?.cancel()
            expandWork = nil
            if vm.isExpanded && collapseWork == nil {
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
        if Settings.hapticsEnabled {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
        nowPlaying.refresh()
        battery.update()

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
        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
            vm.isExpanded = false
        }
        panel.ignoresMouseEvents = true
        if vm.tab == .shelf && shelf.items.isEmpty { vm.tab = .home }
    }
}
