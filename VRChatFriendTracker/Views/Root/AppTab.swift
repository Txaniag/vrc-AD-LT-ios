import CoreGraphics
import Foundation

/// Top-level tabs shown in the floating navigation bar.
enum AppTab: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case friends
    case favorites
    case avatars
    case prints
    case profile

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .friends: return "好友"
        case .favorites: return "收藏"
        case .avatars: return "模型"
        case .prints: return "拍立得"
        case .profile: return "我的"
        }
    }

    /// Maps a horizontal pointer coordinate inside the tab bar to the corresponding tab.
    static func tab(atLocationX x: CGFloat, barWidth: CGFloat) -> AppTab {
        let tabs = allCases
        guard barWidth > 0, !tabs.isEmpty else { return .friends }
        let clamped = min(max(x, 0), barWidth - 0.001)
        let index = Int((clamped / barWidth) * CGFloat(tabs.count))
        let safeIndex = min(max(index, 0), tabs.count - 1)
        return tabs[safeIndex]
    }
}
