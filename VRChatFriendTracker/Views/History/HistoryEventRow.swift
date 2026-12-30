import SwiftUI

struct HistoryEventRow: View {
    let event: HistoryEvent
    let friend: Friend?
    let worlds: [String: World]

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            if let friend {
                AvatarView(
                    primaryURL: friend.avatarURL,
                    fallbackURL: friend.avatarFallbackURL,
                    name: friend.displayName,
                    size: 38
                )
            } else {
                Image(systemName: "person.fill.questionmark")
                    .font(.title3)
                    .frame(width: 38, height: 38)
                    .background(Color(uiColor: .tertiarySystemFill), in: Circle())
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(friend?.note ?? friend?.displayName ?? "已删除好友")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(TimeUtil.relative(event.timestamp))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(HistoryFormatter.format(event, worlds: worlds))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 3)
    }
}

