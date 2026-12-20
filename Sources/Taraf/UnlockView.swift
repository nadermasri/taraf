import AppKit
import SwiftUI

/// The card that drops from the notch when you unlock your Mac or log in:
/// corner brackets snap in, a little face appears and winks, then it becomes a check.
struct UnlockCard: View {
    @EnvironmentObject var vm: NotchViewModel
    let welcome: Bool

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: vm.notchSize.height)
            VStack(spacing: 8) {
                WinkingFace(size: 46)
                Text(welcome ? "Welcome back\(name)" : "Unlocked")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
            }
            .frame(maxHeight: .infinity)
            .padding(.bottom, 4)
        }
    }

    private var name: String {
        let first = vm.previewName ?? NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? "" : ", \(first)"
    }
}

/// Taraf's own face glyph. Plays: brackets in → face in → wink → check.
struct WinkingFace: View {
    let size: CGFloat
    /// For still frames (README); nil plays the animation.
    var frozenPhase: Phase? = nil

    enum Phase: Int, Comparable {
        case start, brackets, face, wink, unwink, check
        static func < (a: Phase, b: Phase) -> Bool { a.rawValue < b.rawValue }
    }

    @State private var phase: Phase = .start
    @State private var started = false

    private var p: Phase { frozenPhase ?? phase }
    private var line: CGFloat { size * 0.07 }
    private let tint = Color.white

    var body: some View {
        ZStack {
            // Scanning brackets
            CornerBrackets()
                .stroke(tint, style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
                .scaleEffect(p >= .brackets ? (p >= .check ? 0.7 : 1) : 1.35)
                .opacity(p >= .brackets && p < .check ? 1 : 0)

            // The face
            ZStack {
                eye(x: -0.2, closed: false)
                eye(x: 0.2, closed: p == .wink)
                // Nose: a plain short line.
                Capsule()
                    .fill(tint)
                    .frame(width: line, height: size * 0.22)
                    .offset(y: -size * 0.045)
                Smile(depth: p == .wink ? 0.15 : 0.1)
                    .stroke(tint, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .frame(width: size * 0.32, height: size * 0.16)
                    .offset(y: size * 0.21)
            }
            .scaleEffect(p >= .face ? 1 : 0.6)
            .opacity(p >= .face && p < .check ? 1 : 0)

            // Done
            ZStack {
                Circle()
                    .trim(from: 0, to: p >= .check ? 1 : 0)
                    .stroke(Color.green, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                CheckMark()
                    .trim(from: 0, to: p >= .check ? 1 : 0)
                    .stroke(Color.green, style: StrokeStyle(lineWidth: line * 1.2, lineCap: .round, lineJoin: .round))
                    .frame(width: size * 0.46, height: size * 0.36)
            }
            .scaleEffect(p >= .check ? 1 : 0.6)
            .opacity(p >= .check ? 1 : 0)
        }
        .frame(width: size, height: size)
        .onAppear(perform: play)
    }

    private func eye(x: CGFloat, closed: Bool) -> some View {
        Capsule()
            .fill(tint)
            .frame(width: line, height: size * 0.14)
            // A wink squeezes the eye into a short flat line.
            .scaleEffect(x: closed ? 2.2 : 1, y: closed ? 0.18 : 1)
            .offset(x: size * x, y: -size * 0.1)
    }

    private func play() {
        guard frozenPhase == nil, !started else { return }
        started = true
        let steps: [(TimeInterval, Phase, Animation)] = [
            (0.0, .brackets, .spring(response: 0.28, dampingFraction: 0.6)),
            (0.18, .face, .spring(response: 0.28, dampingFraction: 0.7)),
            (0.48, .wink, .easeOut(duration: 0.1)),
            (0.68, .unwink, .spring(response: 0.22, dampingFraction: 0.6)),
            (0.92, .check, .spring(response: 0.4, dampingFraction: 0.75)),
        ]
        for (delay, next, animation) in steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                withAnimation(animation) { phase = next }
                if next == .check, AppSettings.shared.hapticsEnabled {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                }
            }
        }
    }
}

/// Four rounded corners of a square, like a viewfinder.
struct CornerBrackets: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height)
        let arm = s * 0.3, r = s * 0.15
        var p = Path()
        let corners: [(CGPoint, CGFloat, CGFloat)] = [
            (CGPoint(x: rect.minX, y: rect.minY), 1, 1),
            (CGPoint(x: rect.maxX, y: rect.minY), -1, 1),
            (CGPoint(x: rect.minX, y: rect.maxY), 1, -1),
            (CGPoint(x: rect.maxX, y: rect.maxY), -1, -1),
        ]
        for (c, dx, dy) in corners {
            p.move(to: CGPoint(x: c.x, y: c.y + dy * arm))
            p.addLine(to: CGPoint(x: c.x, y: c.y + dy * r))
            p.addQuadCurve(to: CGPoint(x: c.x + dx * r, y: c.y), control: c)
            p.addLine(to: CGPoint(x: c.x + dx * arm, y: c.y))
        }
        return p
    }
}

/// A smile whose depth can animate (it grows during the wink).
struct Smile: Shape {
    var depth: CGFloat
    var animatableData: CGFloat {
        get { depth }
        set { depth = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                       control: CGPoint(x: rect.midX, y: rect.minY + rect.width * depth * 2.2))
        return p
    }
}

struct CheckMark: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY + rect.height * 0.05))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.36, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return p
    }
}

// MARK: - When to play it

/// Notices when you unlock the Mac, and when you've just logged in.
final class UnlockWatcher {
    var onLock: (() -> Void)?
    var onUnlock: (() -> Void)?
    var onLogin: (() -> Void)?

    func start() {
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main
        ) { [weak self] _ in self?.onLock?() }
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main
        ) { [weak self] _ in
            self?.onUnlock?()
        }
        // Taraf opens at login; if this session started moments ago, say welcome back.
        if let login = Self.loginTime(), Date().timeIntervalSince(login) < 180 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.onLogin?() }
        }
    }

    /// When you logged in to this Mac (from the system's login records).
    static func loginTime() -> Date? {
        let me = NSUserName()
        var newest: Date?
        setutxent()
        defer { endutxent() }
        while let entry = getutxent() {
            let e = entry.pointee
            guard e.ut_type == USER_PROCESS else { continue }
            let user = withUnsafeBytes(of: e.ut_user) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            let line = withUnsafeBytes(of: e.ut_line) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            guard user == me, line == "console" else { continue }
            let t = Date(timeIntervalSince1970: TimeInterval(e.ut_tv.tv_sec))
            if newest == nil || t > newest! { newest = t }
        }
        return newest
    }
}

// MARK: - On the lock screen

/// Puts a small window at the notch that stays visible on the lock screen, so the face
/// is already there while you unlock and can wink the instant you get in.
/// Uses SkyLight's private "spaces" to sit above the lock screen; if that's not
/// available, `isAvailable` is false and Taraf plays the animation after unlocking instead.
final class LockScreenFace {
    final class Model: ObservableObject {
        @Published var phase: WinkingFace.Phase = .start
        @Published var open = false
    }

    private let model = Model()
    private var window: NSPanel?
    private var notch = CGSize(width: 185, height: 32)
    private var showing = false
    private var hideWork: DispatchWorkItem?

    var isAvailable: Bool { SkyLight.shared != nil }

    /// The Mac just locked: show the face, waiting.
    func locked(screen: NSScreen, notchSize: CGSize) {
        guard let sky = SkyLight.shared else { return }
        hideWork?.cancel()
        notch = notchSize
        let panel = window ?? makeWindow()
        window = panel
        let size = Self.cardSize(notch)
        panel.setFrame(NSRect(x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height,
                              width: size.width, height: size.height), display: false)
        panel.contentView = NSHostingView(rootView: LockFaceCard(model: model, notch: notch))
        model.phase = .start
        model.open = false
        panel.orderFrontRegardless()
        sky.moveToLockScreenSpace(panel)
        showing = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [model] in
            withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { model.open = true }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6).delay(0.12)) { model.phase = .brackets }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7).delay(0.3)) { model.phase = .face }
        }
    }

    /// The Mac just unlocked. Returns false if the face wasn't up (nothing played).
    func unlocked() -> Bool {
        guard showing, window != nil else { return false }
        showing = false
        let m = model
        if !m.open { withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { m.open = true } }
        if m.phase < .face { withAnimation(.spring(response: 0.25)) { m.phase = .face } }
        let steps: [(TimeInterval, WinkingFace.Phase, Animation)] = [
            (0.0, .wink, .easeOut(duration: 0.1)),
            (0.2, .unwink, .spring(response: 0.22, dampingFraction: 0.6)),
            (0.42, .check, .spring(response: 0.4, dampingFraction: 0.75)),
        ]
        for (delay, phase, animation) in steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                withAnimation(animation) { m.phase = phase }
                if phase == .check, AppSettings.shared.hapticsEnabled {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                }
            }
        }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { m.open = false }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                guard let self, !self.showing else { return }
                self.window?.orderOut(nil)
            }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
        return true
    }

    static func cardSize(_ notch: CGSize) -> CGSize {
        CGSize(width: max(notch.width + 40, 230), height: notch.height + 84)
    }

    private func makeWindow() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.isReleasedWhenClosed = false
        return p
    }
}

private struct LockFaceCard: View {
    @ObservedObject var model: LockScreenFace.Model
    let notch: CGSize

    var body: some View {
        let full = LockScreenFace.cardSize(notch)
        let w = model.open ? full.width : notch.width
        let h = model.open ? full.height : notch.height
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                NotchShape(topRadius: 6, bottomRadius: model.open ? 26 : 12)
                    .fill(.black)
                WinkingFace(size: 46, frozenPhase: model.phase)
                    .padding(.bottom, 16)
                    .opacity(model.open ? 1 : 0)
            }
            .frame(width: w, height: h)
            Spacer(minLength: 0)
        }
        .frame(width: full.width, height: full.height)
    }
}

/// The few private SkyLight calls needed to keep a window above the lock screen.
private final class SkyLight {
    typealias MainConnection = @convention(c) () -> Int32
    typealias SpaceCreate = @convention(c) (Int32, Int32, Int32) -> Int32
    typealias SetLevel = @convention(c) (Int32, Int32, Int32) -> Int32
    typealias ShowSpaces = @convention(c) (Int32, CFArray) -> Int32
    typealias AddWindows = @convention(c) (Int32, Int32, CFArray, Int32) -> Int32

    static let shared: SkyLight? = SkyLight()

    private let connection: Int32
    private let space: Int32
    private let addWindows: AddWindows

    private init?() {
        guard let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_NOW),
              let a = dlsym(h, "SLSMainConnectionID"),
              let b = dlsym(h, "SLSSpaceCreate"),
              let c = dlsym(h, "SLSSpaceSetAbsoluteLevel"),
              let d = dlsym(h, "SLSShowSpaces"),
              let e = dlsym(h, "SLSSpaceAddWindowsAndRemoveFromSpaces") else { return nil }
        connection = unsafeBitCast(a, to: MainConnection.self)()
        space = unsafeBitCast(b, to: SpaceCreate.self)(connection, 1, 0)
        guard space != 0 else { return nil }
        // Level 100 sits above the lock screen.
        _ = unsafeBitCast(c, to: SetLevel.self)(connection, space, 100)
        _ = unsafeBitCast(d, to: ShowSpaces.self)(connection, [space] as CFArray)
        addWindows = unsafeBitCast(e, to: AddWindows.self)
    }

    func moveToLockScreenSpace(_ window: NSWindow) {
        _ = addWindows(connection, space, [window.windowNumber] as CFArray, 7)
    }
}
