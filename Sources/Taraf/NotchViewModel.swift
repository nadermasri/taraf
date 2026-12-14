import SwiftUI

final class NotchViewModel: ObservableObject {
    enum Tab: String, CaseIterable {
        case home, shelf

        var icon: String {
            switch self {
            case .home: return "house.fill"
            case .shelf: return "tray.full.fill"
            }
        }
    }

    @Published var isExpanded = false
    @Published var tab: Tab = .home
    @Published var notchSize = CGSize(width: 185, height: 32)
    @Published var hasPhysicalNotch = true
    @Published var isDropTargeted = false

    static let collapsedTopRadius: CGFloat = 6
    static let expandedTopRadius: CGFloat = 14
    static let collapsedBottomRadius: CGFloat = 12
    static let expandedBottomRadius: CGFloat = 32

    /// Size of the black body (not counting the little top flares) when open.
    var expandedSize: CGSize {
        CGSize(width: 640, height: notchSize.height + 178)
    }

    /// Width of the closed notch; it grows "wings" when music is playing.
    func collapsedBodyWidth(liveActivity: Bool) -> CGFloat {
        notchSize.width + (liveActivity ? 2 * wingWidth : 0)
    }

    var wingWidth: CGFloat { notchSize.height + 14 }

    var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let part: String
        switch hour {
        case 5..<12: part = "Good morning"
        case 12..<17: part = "Good afternoon"
        case 17..<22: part = "Good evening"
        default: part = "Up late"
        }
        let first = NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? part : "\(part), \(first)"
    }
}
