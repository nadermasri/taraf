import SwiftUI
import UniformTypeIdentifiers

struct NotchRootView: View {
    @EnvironmentObject var vm: NotchViewModel
    @EnvironmentObject var nowPlaying: NowPlayingService
    @EnvironmentObject var shelf: ShelfStore
    @EnvironmentObject var calendar: CalendarService

    private var hasLiveActivity: Bool {
        nowPlaying.showsLiveActivity || calendar.soonEvent != nil
    }

    var body: some View {
        let expanded = vm.isExpanded
        let topR = expanded ? NotchViewModel.expandedTopRadius : NotchViewModel.collapsedTopRadius
        let isCard = !expanded && vm.activity?.isCard == true
        let bottomR = expanded ? NotchViewModel.expandedBottomRadius
            : (isCard ? 26 : NotchViewModel.collapsedBottomRadius)
        let size = expanded ? vm.expandedSize : vm.collapsedSize(liveActivity: hasLiveActivity)
        let shape = NotchShape(topRadius: topR, bottomRadius: bottomR)

        ZStack(alignment: .top) {
            shape.fill(Color.black)

            if expanded {
                ExpandedView()
                    .padding(.horizontal, topR)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.92, anchor: .top))
                            .animation(.spring(response: 0.4, dampingFraction: 0.8).delay(0.05)),
                        removal: .opacity.animation(.easeOut(duration: 0.12))
                    ))
            } else if let activity = vm.activity {
                ActivityView(activity: activity)
                    .padding(.horizontal, topR)
                    .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .top)))
                    .id(activityKind(activity))
            } else if hasLiveActivity {
                CollapsedLiveActivity()
                    .padding(.horizontal, topR)
                    .frame(height: vm.notchSize.height)
                    .transition(.opacity)
            }
        }
        .frame(width: size.width + 2 * topR, height: size.height)
        .clipShape(shape)
        .overlay {
            if vm.isDropTargeted {
                shape.stroke(nowPlaying.accent.opacity(0.9), lineWidth: 2)
            }
        }
        .shadow(color: .black.opacity(expanded || isCard ? 0.5 : 0), radius: 20, y: 8)
        .onDrop(of: [.fileURL], isTargeted: dropBinding, perform: handleDrop)
        .animation(.spring(response: 0.42, dampingFraction: 0.8), value: hasLiveActivity)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    private func activityKind(_ a: NotchViewModel.Activity) -> String {
        switch a {
        case .charging: return "charging"
        case .lowBattery: return "low"
        case .volume: return "volume"
        case .brightness: return "brightness"
        case .device: return "device"
        case .unlock: return "unlock"
        }
    }

    private var dropBinding: Binding<Bool> {
        Binding(
            get: { vm.isDropTargeted },
            set: { targeted in
                vm.isDropTargeted = targeted
                if targeted { vm.select(.shelf) }
            }
        )
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                DispatchQueue.main.async {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { shelf.add(url) }
                }
            }
        }
        return true
    }
}

// MARK: - Closed state: album art on the left, dancing bars on the right

struct CollapsedLiveActivity: View {
    @EnvironmentObject var vm: NotchViewModel
    @EnvironmentObject var nowPlaying: NowPlayingService
    @EnvironmentObject var calendar: CalendarService

    var body: some View {
        if let event = calendar.soonEvent {
            MeetingCountdown(event: event)
        } else {
            music
        }
    }

    private var music: some View {
        HStack(spacing: 0) {
            ArtworkView(image: nowPlaying.artwork, cornerRadius: 5)
                .frame(width: vm.notchSize.height - 10, height: vm.notchSize.height - 10)
                .frame(width: vm.wingWidth, alignment: .center)
            Spacer(minLength: 0)
            EqualizerBars(color: nowPlaying.accent, isPlaying: nowPlaying.isPlaying)
                .frame(width: 18, height: 13)
                .frame(width: vm.wingWidth, alignment: .center)
        }
    }
}

// MARK: - Open state

struct ExpandedView: View {
    @EnvironmentObject var vm: NotchViewModel

    private var slide: AnyTransition {
        let forward = vm.tabDirection > 0
        return .asymmetric(
            insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar()
                .frame(height: vm.notchSize.height)

            ZStack {
                switch vm.tab {
                case .home: HomeView().transition(slide)
                case .today: TodayView().transition(slide)
                case .notes: NotesView().transition(slide)
                case .shortcuts: ShortcutsView().transition(slide)
                case .clipboard: ClipboardView().transition(slide)
                case .shelf: ShelfView().transition(slide)
                case .mirror: MirrorView().transition(slide)
                }
            }
            .clipped()
            .padding(.horizontal, 22)
            .padding(.top, 12)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct HeaderBar: View {
    @EnvironmentObject var vm: NotchViewModel
    @EnvironmentObject var battery: BatteryService
    @EnvironmentObject var nowPlaying: NowPlayingService
    @EnvironmentObject var settings: AppSettings
    @Namespace private var tabSpace
    @State private var gearHover = false

    var body: some View {
        HStack(spacing: 0) {
            let crowded = vm.visibleTabs.count > 6
            HStack(spacing: crowded ? 1 : 4) {
                ForEach(vm.visibleTabs, id: \.self) { tab in
                    Button {
                        vm.select(tab)
                    } label: {
                        Image(systemName: tab.icon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(vm.tab == tab ? .white : .white.opacity(0.45))
                            .frame(width: crowded ? 26 : 30, height: 22)
                            .background {
                                if vm.tab == tab {
                                    Capsule()
                                        .fill(.white.opacity(0.14))
                                        .matchedGeometryEffect(id: "tab", in: tabSpace)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Keep the camera housing clear.
            Color.clear.frame(width: vm.notchSize.width + 16)

            HStack(spacing: 10) {
                if let hud = levelHUD {
                    // Volume / brightness keys pressed while the notch is open.
                    hud.transition(.opacity.combined(with: .scale(scale: 0.9)))
                } else {
                    Group {
                        if settings.showGreeting {
                            Text(vm.greeting)
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.6))
                                .lineLimit(1)
                        }
                        if battery.hasBattery {
                            BatteryView(level: battery.level, charging: battery.isCharging || battery.isPluggedIn)
                        }
                    }
                    .transition(.opacity)
                }
                Button {
                    SettingsWindowController.shared.show()
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(gearHover ? 0.9 : 0.45))
                        .rotationEffect(.degrees(gearHover ? 45 : 0))
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { h in withAnimation(.spring(response: 0.3)) { gearHover = h } }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 20)
    }

    private var levelHUD: AnyView? {
        let symbol: String, value: Float, color: Color
        switch vm.activity {
        case .volume(let level, let muted):
            symbol = muted || level == 0 ? "speaker.slash.fill"
                : level < 0.34 ? "speaker.wave.1.fill" : level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
            value = muted ? 0 : level
            color = nowPlaying.accent
        case .brightness(let level):
            symbol = level < 0.5 ? "sun.min.fill" : "sun.max.fill"
            value = level
            color = .yellow
        default:
            return nil
        }
        return AnyView(HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(color == .yellow ? .yellow : .white)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 16)
            LevelBar(value: value, color: color, width: 90)
            Text("\(Int((value * 100).rounded()))")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 24, alignment: .trailing)
        })
    }
}

// MARK: - Closed state: meeting countdown

struct MeetingCountdown: View {
    @EnvironmentObject var vm: NotchViewModel
    let event: CalendarService.Event
    @State private var pulse = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let secs = event.start.timeIntervalSince(context.date)
            HStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(event.color.opacity(0.35))
                        .scaleEffect(pulse ? 1.5 : 0.9)
                        .opacity(pulse ? 0 : 1)
                    Image(systemName: event.meetingURL != nil ? "video.fill" : "calendar")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(event.color)
                }
                .frame(width: vm.wingWidth)
                Spacer(minLength: 0)
                Text(label(secs))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(secs <= 60 ? event.color : .white)
                    .contentTransition(.numericText())
                    .frame(width: vm.wingWidth)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { pulse = true }
        }
        .help(event.title)
    }

    private func label(_ secs: TimeInterval) -> String {
        if secs <= 0 { return "Now" }
        if secs < 60 { return "\(Int(secs))s" }
        return "\(Int((secs / 60).rounded(.up)))m"
    }
}

// MARK: - Closed state: pop-ups (charging, volume, brightness, AirPods)

struct ActivityView: View {
    @EnvironmentObject var vm: NotchViewModel
    @EnvironmentObject var np: NowPlayingService
    let activity: NotchViewModel.Activity

    var body: some View {
        switch activity {
        case .device(let device):
            DeviceCard(device: device)
        case .unlock(let welcome):
            UnlockCard(welcome: welcome)
        default:
            HStack(spacing: 0) {
                leading
                    .frame(width: NotchViewModel.hudWingWidth)
                Spacer(minLength: 0)
                trailing
                    .frame(width: NotchViewModel.hudWingWidth)
            }
            .frame(height: vm.notchSize.height)
        }
    }

    @ViewBuilder private var leading: some View {
        switch activity {
        case .charging(_, let plugged):
            Image(systemName: plugged ? "bolt.fill" : "powerplug")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(plugged ? .green : .white.opacity(0.8))
                .symbolEffect(.bounce, value: plugged)
        case .lowBattery:
            Image(systemName: "battery.25percent")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.red)
                .symbolEffect(.pulse)
        case .volume(let level, let muted):
            Image(systemName: muted || level == 0 ? "speaker.slash.fill"
                  : level < 0.34 ? "speaker.wave.1.fill" : level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
        case .brightness(let level):
            Image(systemName: level < 0.5 ? "sun.min.fill" : "sun.max.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.yellow)
                .contentTransition(.symbolEffect(.replace))
        case .device, .unlock:
            EmptyView()
        }
    }

    @ViewBuilder private var trailing: some View {
        switch activity {
        case .charging(let level, let plugged):
            Text("\(level)%")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(plugged ? .green : .white)
        case .lowBattery(let level):
            Text("\(level)%")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.red)
        case .volume(let level, let muted):
            LevelBar(value: muted ? 0 : level, color: np.accent)
        case .brightness(let level):
            LevelBar(value: level, color: .yellow)
        case .device, .unlock:
            EmptyView()
        }
    }
}

struct LevelBar: View {
    let value: Float
    let color: Color
    var width: CGFloat = 50

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.18))
                Capsule()
                    .fill(color)
                    .frame(width: max(5, geo.size.width * CGFloat(value)))
                    .shadow(color: color.opacity(0.6), radius: 4)
            }
        }
        .frame(width: width, height: 5)
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: value)
    }
}

struct DeviceCard: View {
    @EnvironmentObject var vm: NotchViewModel
    let device: NotchViewModel.Device
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: vm.notchSize.height)
            HStack(spacing: 14) {
                Image(systemName: device.symbol)
                    .font(.system(size: 30, weight: .regular))
                    .foregroundStyle(.white)
                    .scaleEffect(appeared ? 1 : 0.6)
                    .opacity(appeared ? 1 : 0)
                VStack(alignment: .leading, spacing: 2) {
                    Text(device.name)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(device.connected ? "Connected" : "Disconnected")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(device.connected ? .green : .white.opacity(0.5))
                }
                Spacer(minLength: 8)
                HStack(spacing: 10) {
                    if let l = device.left { BatteryRing(label: "L", level: l) }
                    if let r = device.right { BatteryRing(label: "R", level: r) }
                    if let c = device.caseLevel { BatteryRing(label: "Case", level: c) }
                    if device.left == nil, device.right == nil, let m = device.main { BatteryRing(label: "", level: m) }
                }
            }
            .padding(.horizontal, 22)
            .frame(maxHeight: .infinity)
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.6).delay(0.1)) { appeared = true }
        }
    }
}

struct BatteryRing: View {
    let label: String
    let level: Int

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                Circle().stroke(.white.opacity(0.15), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: CGFloat(level) / 100)
                    .stroke(level <= 20 ? Color.red : .green, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(level)")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: 28, height: 28)
            if !label.isEmpty {
                Text(label)
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
        .transition(.scale.combined(with: .opacity))
    }
}
