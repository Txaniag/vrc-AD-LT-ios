import SwiftUI

struct FriendDetailView: View {
    let friendID: String
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var colorScheme

    @State private var mutualFriends: [LimitedUserDTO] = []
    @State private var instance: InstanceDTO?
    @State private var loading = false
    @State private var errorText: String?

    private var friend: Friend? {
        model.friends.first(where: { $0.id == friendID })
    }

    private var events: [HistoryEvent] {
        model.history.filter { $0.friendID == friendID }
    }

    var body: some View {
        Group {
            if let friend {
                ScrollView {
                    VStack(spacing: 14) {
                        headerCard(friend)
                        bioCard(friend)
                        roomCard(friend)
                        if !mutualFriends.isEmpty {
                            mutualFriendsCard
                        }
                        historyCard(friend)
                    }
                    .padding(16)
                }
                .background(Color(uiColor: .systemGroupedBackground))
            } else if loading {
                ProgressView("正在读取好友资料…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(uiColor: .systemGroupedBackground))
            } else {
                ContentUnavailableView {
                    Label("好友资料不可用", systemImage: "person.fill.questionmark")
                } description: {
                    Text(errorText ?? "这个好友可能已被删除")
                } actions: {
                    Button("重试") {
                        Task { await load() }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .background(Color(uiColor: .systemGroupedBackground))
            }
        }
        .navigationTitle(friend?.note ?? friend?.displayName ?? "好友资料")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if loading {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Button {
                        Task { await load() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("刷新好友资料")
                }
            }
        }
        .task(id: friendID) {
            await load()
        }
    }

    private func headerCard(_ friend: Friend) -> some View {
        CardView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    AvatarView(
                        primaryURL: friend.avatarURL,
                        fallbackURL: friend.avatarFallbackURL,
                        name: friend.displayName,
                        size: 86
                    )
                    VStack(alignment: .leading, spacing: 7) {
                        Text(friend.displayName)
                            .font(.title2.bold())
                            .foregroundStyle(friend.trustRank.color(for: colorScheme))
                            .lineLimit(2)
                        if let pronouns = nonEmpty(friend.pronouns) {
                            Text(pronouns)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        HStack(spacing: 6) {
                            RankBadge(rank: friend.trustRank)
                            if friend.isModerator {
                                SmallTag(text: "管理员", color: .pink)
                            }
                            if friend.isTroll {
                                SmallTag(text: "Troll", color: .orange)
                            }
                        }
                        HStack(spacing: 6) {
                            StatusDot(status: friend.status, isOnline: friend.isOnline)
                            Text(StatusLight.label(status: friend.status, isOnline: friend.isOnline))
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(StatusLight.color(status: friend.status, isOnline: friend.isOnline))
                        }
                    }
                    Spacer(minLength: 0)
                }

                if let note = nonEmpty(friend.note) {
                    Label(note, systemImage: "note.text")
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 11))
                }

                if let description = nonEmpty(friend.statusDescription) {
                    Text(description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 8) {
                    Button {
                        model.setPinned(friendID: friend.id, pinned: !friend.pinned)
                    } label: {
                        Label(friend.pinned ? "已置顶" : "置顶", systemImage: friend.pinned ? "pin.fill" : "pin")
                    }
                    .buttonStyle(.bordered)
                    .tint(friend.pinned ? .orange : .accentColor)

                    Button {
                        model.setNotify(friendID: friend.id, notify: !friend.notify)
                    } label: {
                        Label(friend.notify ? "提醒中" : "提醒", systemImage: friend.notify ? "bell.fill" : "bell")
                    }
                    .buttonStyle(.bordered)
                    .tint(friend.notify ? .blue : .accentColor)

                    Button {
                        UIPasteboard.general.string = friend.id
                        model.showToast("用户 ID 已复制")
                    } label: {
                        Label("复制 ID", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(.bordered)
                }
                .font(.footnote)

                Link(destination: URL(string: "https://vrchat.com/home/user/\(friend.id)")!) {
                    Label("在 VRChat 网页打开主页", systemImage: "arrow.up.right.square")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .font(.footnote)
            }
        }
    }

    private func bioCard(_ friend: Friend) -> some View {
        CardView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("个人简介")
                        .font(.headline)
                    Spacer()
                    if let platform = nonEmpty(friend.lastPlatform) {
                        SmallTag(text: platform, color: .secondary)
                    }
                }

                if let bio = nonEmpty(friend.bio) {
                    LinkTextView(text: bio)
                } else {
                    Text("（无简介）")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                if !friend.bioLinks.isEmpty {
                    Divider()
                    Text("简介链接")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ForEach(friend.bioLinks, id: \.self) { rawLink in
                        if let url = normalizedURL(rawLink) {
                            Link(destination: url) {
                                Label(rawLink, systemImage: "link")
                                    .font(.subheadline)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }

                Divider()
                HStack(spacing: 14) {
                    Label(
                        "最近活跃 \(TimeUtil.relative(TimeUtil.parseISO(friend.lastActivity) ?? TimeUtil.parseISO(friend.lastLogin)))",
                        systemImage: "clock"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    Spacer()
                    Text(friend.id)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private func roomCard(_ friend: Friend) -> some View {
        CardView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("当前房间")
                        .font(.headline)
                    Spacer()
                    StatusDot(status: friend.status, isOnline: friend.isOnline)
                }

                if !friend.isOnline {
                    Label(
                        "当前离线 · 最近活跃 \(TimeUtil.relative(TimeUtil.parseISO(friend.lastActivity) ?? TimeUtil.parseISO(friend.lastLogin) ?? friend.lastActiveAt))",
                        systemImage: "moon.fill"
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                } else if let worldID = nonEmpty(friend.worldID) {
                    worldLink(worldID: worldID)
                    instanceLine(friend: friend)
                    if let world = model.worlds[worldID],
                       let description = nonEmpty(world.description) {
                        Text(description)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(6)
                    }
                } else {
                    switch InstanceUtil.parseLocation(friend.location) {
                    case .privateRoom:
                        placeholderState("好友正在私密房间中", systemImage: "lock.fill")
                    case .traveling:
                        placeholderState("好友正在传送中", systemImage: "sparkles")
                    case .local:
                        placeholderState("好友在本地场景", systemImage: "house.fill")
                    case .offline:
                        placeholderState("离线", systemImage: "moon.fill")
                    default:
                        placeholderState("未知状态", systemImage: "questionmark.circle")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func worldLink(worldID: String) -> some View {
        NavigationLink {
            WorldDetailView(worldID: worldID)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                if let world = model.worlds[worldID] {
                    AsyncImage(url: URL(string: world.thumbnailURL ?? world.imageURL ?? "")) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else if phase.error != nil {
                            ZStack {
                                Color(uiColor: .tertiarySystemFill)
                                Image(systemName: "photo").foregroundStyle(.secondary)
                            }
                        } else {
                            ZStack {
                                Color(uiColor: .tertiarySystemFill)
                                ProgressView()
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(world.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                            if let author = nonEmpty(world.authorName) {
                                Text(author)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .padding(.top, 2)
                    }
                } else {
                    HStack {
                        Label(worldID, systemImage: "globe")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer()
                        ProgressView().controlSize(.small)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func instanceLine(friend: Friend) -> some View {
        let type = InstanceUtil.instanceTypeLabel(friend.instanceID)
        let region = InstanceUtil.regionLabel(instance?.region)
        let occupied = instance?.nUsers ?? instance?.userCount
        var parts = [type]
        if let region { parts.append(region) }
        if let occupied {
            if let capacity = instance?.capacity {
                parts.append("\(occupied)/\(capacity) 人")
            } else {
                parts.append("\(occupied) 人")
            }
        }
        return Label(parts.joined(separator: " · "), systemImage: "person.2.fill")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private func placeholderState(_ text: String, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(.vertical, 4)
    }

    private var mutualFriendsCard: some View {
        CardView {
            VStack(alignment: .leading, spacing: 12) {
                Text("共同好友（\(mutualFriends.count)）")
                    .font(.headline)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(mutualFriends, id: \.id) { dto in
                            NavigationLink {
                                FriendDetailView(friendID: dto.id)
                            } label: {
                                VStack(spacing: 6) {
                                    AvatarView(
                                        primaryURL: mutualAvatarPrimary(dto),
                                        fallbackURL: mutualAvatarFallback(dto),
                                        name: dto.displayName,
                                        size: 54
                                    )
                                    Text(dto.displayName)
                                        .font(.caption)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                        .frame(width: 70)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func historyCard(_ friend: Friend) -> some View {
        CardView {
            VStack(alignment: .leading, spacing: 10) {
                Text("变化记录（\(events.count)）")
                    .font(.headline)
                if events.isEmpty {
                    Text("暂无变化记录")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    let shownEvents = Array(events.prefix(100))
                    ForEach(shownEvents) { event in
                        HistoryEventRow(event: event, friend: friend, worlds: model.worlds)
                        if event.id != shownEvents.last?.id {
                            Divider()
                        }
                    }
                }
            }
        }
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        errorText = nil
        defer { loading = false }

        await model.refreshFriendNow(friendID)
        guard let current = model.friends.first(where: { $0.id == friendID }) else {
            errorText = "好友可能已被删除或不在列表中"
            return
        }
        if let worldID = nonEmpty(current.worldID) {
            _ = await model.loadWorld(id: worldID)
            if let instanceID = nonEmpty(current.instanceID) {
                instance = await model.loadInstance(id: "\(worldID):\(instanceID)")
            } else {
                instance = nil
            }
        } else {
            instance = nil
        }
        mutualFriends = await model.loadMutualFriends(friendID: friendID)
    }

    private func mutualAvatarPrimary(_ dto: LimitedUserDTO) -> String? {
        if let cached = model.friends.first(where: { $0.id == dto.id }), let url = nonEmpty(cached.avatarURL) {
            return url
        }
        return [dto.profilePicOverrideThumbnail, dto.profilePicOverride, dto.currentAvatarThumbnailImageUrl, dto.currentAvatarImageUrl]
            .compactMap(nonEmpty)
            .first
    }

    private func mutualAvatarFallback(_ dto: LimitedUserDTO) -> String? {
        if let cached = model.friends.first(where: { $0.id == dto.id }) {
            return cached.avatarFallbackURL
        }
        return [dto.currentAvatarThumbnailImageUrl, dto.currentAvatarImageUrl]
            .compactMap(nonEmpty)
            .first
    }

    private func normalizedURL(_ value: String) -> URL? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://") {
            return URL(string: trimmed)
        }
        return URL(string: "https://\(trimmed)")
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
