import SwiftUI

struct HomeView: View {
    var body: some View {
        HStack(spacing: 18) {
            NowPlayingCard()
                .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle()
                .fill(.white.opacity(0.08))
                .frame(width: 1)
                .padding(.vertical, 6)

            ClockCard()
                .frame(width: 200, alignment: .leading)
        }
    }
}

// MARK: - Now playing

struct NowPlayingCard: View {
    @EnvironmentObject var np: NowPlayingService

    var body: some View {
        HStack(spacing: 16) {
            ArtworkView(image: np.artwork, cornerRadius: 14)
                .frame(width: 112, height: 112)
                .shadow(color: np.accent.opacity(np.isPlaying ? 0.55 : 0.2), radius: 18)
                .scaleEffect(np.isPlaying ? 1 : 0.94)
                .animation(.spring(response: 0.45, dampingFraction: 0.65), value: np.isPlaying)
                .onTapGesture { np.openPlayer() }

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(np.hasTrack ? np.title : "Nothing playing")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if np.isPlaying {
                        EqualizerBars(color: np.accent, isPlaying: true)
                            .frame(width: 12, height: 10)
                    }
                }
                Text(np.hasTrack ? np.artist : "Play something in Anghami, Spotify or Music")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .padding(.top, 2)

                if np.hasTrack, let name = np.appName {
                    HStack(spacing: 4) {
                        if let icon = np.appIcon {
                            Image(nsImage: icon).resizable().frame(width: 12, height: 12)
                        }
                        Text(name)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.4))
                    }
                    .padding(.top, 4)
                    .onTapGesture { np.openPlayer() }
                }

                Spacer(minLength: 8)

                if np.hasTrack {
                    ProgressRow()
                        .padding(.bottom, 8)
                }

                HStack(spacing: 18) {
                    ControlButton(symbol: "backward.fill", size: 15) { np.previous() }
                    ControlButton(symbol: np.isPlaying ? "pause.fill" : "play.fill", size: 22, prominent: true) {
                        if np.hasTrack { np.playPause() } else { np.openPlayer() }
                    }
                    ControlButton(symbol: "forward.fill", size: 15) { np.next() }
                }
                .frame(maxWidth: .infinity)
            }
            .frame(height: 112)
        }
    }
}

struct ProgressRow: View {
    @EnvironmentObject var np: NowPlayingService
    @State private var hovering = false
    /// Where you're dragging to, 0...1, while the finger is down.
    @State private var scrub: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let live = np.currentPosition(at: context.date)
            let pos = scrub.map { $0 * np.duration } ?? live
            let fraction = np.duration > 0 ? pos / np.duration : 0
            HStack(spacing: 8) {
                Text(format(pos))
                    .foregroundStyle(.white.opacity(scrub == nil ? 0.5 : 0.9))
                if np.duration > 0 {
                    bar(fraction)
                    Text("-" + format(max(np.duration - pos, 0)))
                } else {
                    Spacer()
                }
            }
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.5))
            .animation(scrub == nil ? .linear(duration: 0.5) : nil, value: fraction)
        }
    }

    private func bar(_ fraction: Double) -> some View {
        let active = np.canSeek && (hovering || scrub != nil)
        return GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.15))
                Capsule()
                    .fill(LinearGradient(colors: [np.accent.opacity(0.7), np.accent],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(4, width * fraction))
                    .shadow(color: np.accent.opacity(0.6), radius: 4)
                Circle()
                    .fill(.white)
                    .frame(width: 10, height: 10)
                    .shadow(color: .black.opacity(0.4), radius: 2)
                    .offset(x: width * fraction - 5)
                    .opacity(active ? 1 : 0)
                    .scaleEffect(active ? 1 : 0.4)
            }
            .frame(height: active ? 6 : 4)
            .frame(maxHeight: .infinity)
            // Easier to grab than the thin line itself.
            .contentShape(Rectangle())
            .gesture(np.canSeek ?
                DragGesture(minimumDistance: 0)
                    .onChanged { g in scrub = min(max(g.location.x / width, 0), 1) }
                    .onEnded { g in
                        let f = min(max(g.location.x / width, 0), 1)
                        np.seek(to: f * np.duration)
                        scrub = nil
                    }
                : nil
            )
        }
        .frame(height: 14)
        .help(np.canSeek ? "" : "\(np.appName ?? "This player") doesn't let other apps jump within a song")
        .onHover { h in withAnimation(.spring(response: 0.25)) { hovering = h } }
        .animation(.spring(response: 0.25), value: active)
    }

    private func format(_ seconds: Double) -> String {
        let s = Int(seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct ControlButton: View {
    let symbol: String
    var size: CGFloat = 16
    var prominent = false
    let action: () -> Void

    @State private var hovering = false
    @State private var pressed = false

    var body: some View {
        Button(action: {
            action()
            pressed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { pressed = false }
        }) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(.white.opacity(hovering || prominent ? 1 : 0.8))
                .frame(width: prominent ? 40 : 32, height: prominent ? 40 : 32)
                .background(Circle().fill(.white.opacity(hovering ? 0.12 : 0)))
                .scaleEffect(pressed ? 0.85 : (hovering ? 1.08 : 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.spring(response: 0.25, dampingFraction: 0.6), value: hovering)
        .animation(.spring(response: 0.2, dampingFraction: 0.5), value: pressed)
    }
}

// MARK: - Clock

struct ClockCard: View {
    @EnvironmentObject var np: NowPlayingService

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(alignment: .leading, spacing: 2) {
                Text(context.date, format: .dateTime.hour().minute())
                    .font(.system(size: 42, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                Text(context.date, format: .dateTime.weekday(.wide).month(.wide).day())
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                Spacer(minLength: 8)
                WeekStrip(today: context.date, accent: np.accent)
            }
            .frame(height: 112)
        }
    }
}

struct WeekStrip: View {
    let today: Date
    let accent: Color

    var body: some View {
        let cal = Calendar.current
        let days = (-3...3).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
        HStack(spacing: 4) {
            ForEach(days, id: \.self) { day in
                let isToday = cal.isDate(day, inSameDayAs: today)
                VStack(spacing: 3) {
                    Text(day, format: .dateTime.weekday(.narrow))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(isToday ? 0.9 : 0.35))
                    Text(day, format: .dateTime.day())
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(isToday ? .black : .white.opacity(0.7))
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(isToday ? accent : .clear))
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: - Small shared pieces

struct ArtworkView: View {
    let image: NSImage?
    var cornerRadius: CGFloat = 10

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .transition(.opacity)
            } else {
                LinearGradient(colors: [Color.notchAccent.opacity(0.9), Color(red: 0.95, green: 0.4, blue: 0.7)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "music.note")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

struct EqualizerBars: View {
    let color: Color
    let isPlaying: Bool

    private let speeds: [Double] = [2.1, 3.3, 2.7, 3.9]
    private let offsets: [Double] = [0, 1.3, 2.6, 0.7]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isPlaying)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                HStack(alignment: .center, spacing: geo.size.width * 0.12) {
                    ForEach(0..<4, id: \.self) { i in
                        let wave = (sin(t * speeds[i] + offsets[i]) + sin(t * speeds[i] * 1.7 + offsets[i] * 2)) / 4 + 0.5
                        let h = isPlaying ? 0.25 + 0.75 * wave : 0.2
                        Capsule()
                            .fill(color)
                            .frame(height: geo.size.height * h)
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
    }
}

struct BatteryView: View {
    let level: Int
    let charging: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text("\(level)%")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.7))
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3).stroke(.white.opacity(0.4), lineWidth: 1)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(color)
                    .frame(width: max(2, 18 * CGFloat(level) / 100))
                    .padding(2)
                if charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .shadow(color: .black, radius: 1)
                }
            }
            .frame(width: 22, height: 11)
        }
    }

    private var color: Color {
        if charging { return .green }
        if level <= 20 { return .red }
        return .white.opacity(0.85)
    }
}
