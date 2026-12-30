import SwiftUI

struct WorldDetailView: View {
    let worldID: String
    @EnvironmentObject private var model: AppModel
    @State private var fetchedWorld: World?
    @State private var loading = false
    @State private var errorText: String?

    private var world: World? {
        model.worlds[worldID] ?? fetchedWorld
    }

    var body: some View {
        ScrollView {
            if let world {
                VStack(alignment: .leading, spacing: 14) {
                    worldHeader(world)
                    worldInfo(world)
                    if let description = world.description, !description.isEmpty {
                        CardView {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("世界简介")
                                    .font(.headline)
                                Text(description)
                                    .font(.body)
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                    friendsInWorld(world)
                    actions(world)
                }
                .padding(16)
            } else if loading {
                ProgressView("正在读取世界资料…")
                    .padding(.top, 80)
            } else {
                ContentUnavailableView {
                    Label("无法读取世界", systemImage: "globe.desk")
                } description: {
                    Text(errorText ?? "世界可能已删除或当前账号无权查看")
                } actions: {
                    Button("重试") {
                        Task { await loadIfNeeded(force: true) }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.top, 60)
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(world?.name ?? "世界详情")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: worldID) {
            await loadIfNeeded(force: false)
        }
    }

    private func worldHeader(_ world: World) -> some View {
        CardView {
            VStack(alignment: .leading, spacing: 12) {
                AsyncImage(url: URL(string: world.thumbnailURL ?? world.imageURL ?? "")) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else if phase.error != nil {
                        ZStack {
                            Color(uiColor: .tertiarySystemFill)
                            Image(systemName: "photo")
                                .font(.largeTitle)
                                .foregroundStyle(.secondary)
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
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))

                Text(world.name)
                    .font(.title3.bold())
                    .textSelection(.enabled)

                HStack(spacing: 8) {
                    if let author = world.authorName, !author.isEmpty {
                        Label(author, systemImage: "hammer.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let capacity = world.capacity {
                        Label("\(capacity) 人", systemImage: "person.3.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let status = releaseStatusLabel(world.releaseStatus) {
                        SmallTag(text: status)
                    }
                }

                if !world.tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(world.tags.prefix(12), id: \.self) { tag in
                                SmallTag(text: tag, color: .secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private func worldInfo(_ world: World) -> some View {
        CardView {
            VStack(alignment: .leading, spacing: 8) {
                Text("世界信息")
                    .font(.headline)
                InfoLine(label: "World ID", value: world.id)
                InfoLine(label: "本地缓存时间", value: TimeUtil.formatFull(world.updatedAt))
                if let release = world.releaseStatus {
                    InfoLine(label: "发布状态", value: releaseStatusLabel(release) ?? release)
                }
            }
        }
    }

    @ViewBuilder
    private func friendsInWorld(_ world: World) -> some View {
        let friendsHere = model.friends
            .filter { $0.isOnline && $0.worldID == world.id }
            .sorted { left, right in
                let leftPriority = StatusLight.priority(status: left.status, isOnline: true)
                let rightPriority = StatusLight.priority(status: right.status, isOnline: true)
                if leftPriority != rightPriority { return leftPriority < rightPriority }
                return left.displayName.localizedCaseInsensitiveCompare(right.displayName) == .orderedAscending
            }
        if !friendsHere.isEmpty {
            CardView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("正在此世界的好友（\(friendsHere.count)）")
                        .font(.headline)
                    ForEach(friendsHere) { friend in
                        NavigationLink {
                            FriendDetailView(friendID: friend.id)
                        } label: {
                            HStack(spacing: 10) {
                                AvatarView(
                                    primaryURL: friend.avatarURL,
                                    fallbackURL: friend.avatarFallbackURL,
                                    name: friend.displayName,
                                    size: 38
                                )
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(friend.note ?? friend.displayName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(InstanceUtil.instanceTypeLabel(friend.instanceID))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                StatusDot(status: friend.status, isOnline: true)
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func actions(_ world: World) -> some View {
        VStack(spacing: 10) {
            if let url = URL(string: "https://vrchat.com/home/world/\(world.id)") {
                Link(destination: url) {
                    Label("在 VRChat 网页打开", systemImage: "safari.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
            Button {
                UIPasteboard.general.string = world.id
                model.showToast("World ID 已复制")
            } label: {
                Label("复制 World ID", systemImage: "doc.on.doc")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }

    private func loadIfNeeded(force: Bool) async {
        if !force, let existing = model.worlds[worldID], existing.name != "未知世界" {
            fetchedWorld = existing
            return
        }
        loading = true
        errorText = nil
        let result = await model.loadWorld(id: worldID)
        fetchedWorld = result
        loading = false
        if result == nil {
            errorText = "世界可能已删除或当前账号无权查看"
        }
    }

    private func releaseStatusLabel(_ status: String?) -> String? {
        switch status {
        case "public": return "公开"
        case "private": return "私密"
        case "hidden": return "隐藏"
        case let value? where !value.isEmpty: return value
        default: return nil
        }
    }
}

private struct InfoLine: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .font(.subheadline)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }
}
