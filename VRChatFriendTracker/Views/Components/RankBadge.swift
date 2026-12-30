import SwiftUI

struct RankBadge: View {
    let rank: TrustRank
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text(rank.title)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(rank.color(for: colorScheme))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(rank.color(for: colorScheme).opacity(0.14), in: Capsule())
            .overlay(Capsule().strokeBorder(rank.color(for: colorScheme).opacity(0.25), lineWidth: 0.5))
    }
}

struct StatusDot: View {
    let status: String?
    let isOnline: Bool
    var size: CGFloat = 9

    var body: some View {
        Circle()
            .fill(StatusLight.color(status: status, isOnline: isOnline))
            .frame(width: size, height: size)
            .shadow(color: StatusLight.color(status: status, isOnline: isOnline).opacity(isOnline ? 0.55 : 0), radius: 3)
            .accessibilityLabel(StatusLight.label(status: status, isOnline: isOnline))
    }
}

struct SmallTag: View {
    let text: String
    var color: Color = .accentColor

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: Capsule())
    }
}

