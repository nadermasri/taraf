import SwiftUI
import UniformTypeIdentifiers

struct NotchRootView: View {
    @EnvironmentObject var vm: NotchViewModel
    @EnvironmentObject var nowPlaying: NowPlayingService
    @EnvironmentObject var shelf: ShelfStore

    var body: some View {
        let expanded = vm.isExpanded
        let topR = expanded ? NotchViewModel.expandedTopRadius : NotchViewModel.collapsedTopRadius
        let bottomR = expanded ? NotchViewModel.expandedBottomRadius : NotchViewModel.collapsedBottomRadius
        let size = expanded
            ? vm.expandedSize
            : CGSize(width: vm.collapsedBodyWidth(liveActivity: nowPlaying.showsLiveActivity),
                     height: vm.notchSize.height)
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
            } else if nowPlaying.showsLiveActivity {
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
        .shadow(color: .black.opacity(expanded ? 0.5 : 0), radius: 20, y: 8)
        .onDrop(of: [.fileURL], isTargeted: dropBinding, perform: handleDrop)
        .animation(.spring(response: 0.42, dampingFraction: 0.8), value: nowPlaying.showsLiveActivity)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    private var dropBinding: Binding<Bool> {
        Binding(
            get: { vm.isDropTargeted },
            set: { targeted in
                vm.isDropTargeted = targeted
                if targeted { withAnimation(.snappy) { vm.tab = .shelf } }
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

    var body: some View {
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

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar()
                .frame(height: vm.notchSize.height)

            Group {
                switch vm.tab {
                case .home: HomeView()
                case .shelf: ShelfView()
                }
            }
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
    @Namespace private var tabSpace

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(NotchViewModel.Tab.allCases, id: \.self) { tab in
                    Button {
                        withAnimation(.snappy(duration: 0.25)) { vm.tab = tab }
                    } label: {
                        Image(systemName: tab.icon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(vm.tab == tab ? .white : .white.opacity(0.45))
                            .frame(width: 30, height: 22)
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
                Text(vm.greeting)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                if battery.hasBattery {
                    BatteryView(level: battery.level, charging: battery.isCharging || battery.isPluggedIn)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 20)
    }
}
