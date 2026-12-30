import SwiftUI

struct FriendRow: View {
    let friend: Friend
    let world: World?
    let groupColor: Color?
    let showCover: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))

            if showCover, friend.isOnline, let coverURL = world?.thumbnailURL ?? world?.imageURL {
                GeometryReader { proxy in
                    AsyncImage(url: URL(string: coverURL)) { phase in
                        if let image = phase.image {
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(width: proxy.size.width, height: proxy.size.height)
                                .clipped()
                                .opacity(0.24)
                        }
                    }
                }
                .allowsHitTesting(false)
            }

            HStack(spacing: 10) {
                if let groupColor {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(groupColor)
                        .frame(width: 4)
                        .padding(.vertical, 4)
                }

                AvatarView(
                    primaryURL: friend.avatarURL,
                    fallbackURL: friend.avatarFallbackURL,
                    name: friend.displayName,
                    size: 52
                )

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(friend.displayName)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(friend.trustRank.color(for: colorScheme))
                            .lineLimit(1)
                        RankBadge(rank: friend.trustRank)
                        if friend.isModerator {
                            SmallTag(text: "管理员", color: .pink)
                        }
                        if friend.isTroll {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                        }
                        Spacer(minLength: 2)
                        if friend.pinned {
                            Image(systemName: "pin.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                        }
                        if friend.notify {
                            Image(systemName: "bell.fill")
                                .font(.caption2)
                                .foregroundStyle(.blue)
                        }
                    }

                    HStack(spacing: 6) {
                        StatusDot(status: friend.status, isOnline: friend.isOnline)
                        Text(statusLine)
                            .font(.caption)
                            .foregroundStyle(friend.isOnline ? Color.primary : Color.secondary)
                            .lineLimit(1)
                    }

                    if let description = nonEmpty(friend.statusDescription) {
                        Text(description)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    if let preview = bioSnippet {
                        Text(preview)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 10)
            .padding(.leading, 10)
            .padding(.trailing, 12)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.05), lineWidth: 0.5)
        )
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var statusLine: String {
        if !friend.isOnline {
            let date = TimeUtil.parseISO(friend.lastActivity)
                ?? TimeUtil.parseISO(friend.lastLogin)
                ?? friend.lastActiveAt
            return "离线 · \(TimeUtil.relative(date))"
        }
        if let worldName = nonEmpty(world?.name) {
            return "\(worldName) · \(InstanceUtil.instanceTypeLabel(friend.instanceID))"
        }
        if let worldID = nonEmpty(friend.worldID) {
            return "\(worldID) · \(InstanceUtil.instanceTypeLabel(friend.instanceID))"
        }
        switch InstanceUtil.parseLocation(friend.location) {
        case .privateRoom:
            return "私密房间"
        case .traveling:
            return "场景传送中"
        case .local:
            return "本地场景"
        default:
            return StatusLight.label(status: friend.status, isOnline: true)
        }
    }

    private var bioSnippet: String? {
        guard let raw = nonEmpty(friend.note) ?? nonEmpty(friend.bio) else { return nil }
        let compact = raw
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        if compact.count <= 120 { return compact }
        return String(compact.prefix(117)) + "…"
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
