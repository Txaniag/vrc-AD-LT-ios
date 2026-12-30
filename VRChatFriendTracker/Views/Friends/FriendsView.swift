import SwiftUI

enum FriendsRoute: Hashable {
    case friend(String)
    case history
    case settings
}

struct FriendsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var searchText = ""
    @State private var offlineExpanded = false

    private let roomColors: [Color] = [
        .blue, .purple, .teal, .orange, .pink, .green, .indigo, .cyan,
    ]

    var body: some View {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = filteredFriends(query: query)
        let onlineAndPinned = filtered.filter { $0.isOnline || $0.pinned }
        let offline = filtered.filter { !$0.isOnline && !$0.pinned }
        let onlineCount = model.friends.filter(\.isOnline).count
        let greenCount = model.friends.filter {
            $0.isOnline && StatusLight.priority(status: $0.status, isOnline: true) <= 1
        }.count
        let yellowCount = model.friends.filter { $0.isOnline && $0.status == StatusLight.askMe }.count
        let redCount = model.friends.filter { $0.isOnline && $0.status == StatusLight.busy }.count
        let groupColors = roomColorMap(for: onlineAndPinned)

        NavigationStack {
            List {
                if let error = model.lastSyncError {
                    Section {
                        InlineErrorView(message: error) {
                            Task { await model.manualRefresh() }
                        }
                        .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                }

                if model.friends.isEmpty {
                    Section {
                        emptyState
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                } else if filtered.isEmpty {
                    Section {
                        ContentUnavailableView.search(text: query)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                } else {
                    if query.isEmpty {
                        recentSection
                    }

                    if query.isEmpty {
                        if !onlineAndPinned.isEmpty {
                            Section {
                                ForEach(onlineAndPinned) { friend in
                                    friendLink(friend, groupColors: groupColors)
                                }
                            } header: {
                                Text("在线与置顶（\(onlineAndPinned.count)）")
                                    .textCase(nil)
                            }
                        }

                        if !offline.isEmpty {
                            Section {
                                Button {
                                    withAnimation(.snappy) {
                                        offlineExpanded.toggle()
                                    }
                                } label: {
                                    HStack {
                                        Label("离线好友（\(offline.count)）", systemImage: "moon.fill")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        Image(systemName: offlineExpanded ? "chevron.up" : "chevron.down")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.vertical, 2)
                                }
                                .listRowBackground(Color(uiColor: .secondarySystemGroupedBackground))

                                if offlineExpanded {
                                    ForEach(offline) { friend in
                                        friendLink(friend, groupColors: groupColors)
                                    }
                                }
                            } header: {
                                Text("离线好友")
                                    .textCase(nil)
                            }
                        }
                    } else {
                        Section {
                            ForEach(filtered) { friend in
                                friendLink(friend, groupColors: groupColors)
                            }
                        } header: {
                            Text("搜索结果（\(filtered.count)）")
                                .textCase(nil)
                        }
                    }

                    Section {
                        HStack {
                            Spacer()
                            Text("上次同步：\(TimeUtil.formatClock(model.lastSyncAt))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "搜索好友昵称或备注…"
            )
            .refreshable {
                await model.manualRefresh()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink(value: FriendsRoute.settings) {
                        Image(systemName: "gearshape.fill")
                    }
                    .accessibilityLabel("设置")
                }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 2) {
                        Text(model.ownUser?.displayName ?? model.username ?? "VRC好友状态")
                            .font(.headline)
                            .lineLimit(1)
                        HStack(spacing: 5) {
                            Text("在线 \(onlineCount)/\(model.friends.count)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Circle().fill(Color(red: 0.18, green: 0.80, blue: 0.44)).frame(width: 6, height: 6)
                            Text("\(greenCount)").font(.caption2).foregroundStyle(.secondary)
                            Circle().fill(Color(red: 0.95, green: 0.77, blue: 0.06)).frame(width: 6, height: 6)
                            Text("\(yellowCount)").font(.caption2).foregroundStyle(.secondary)
                            Circle().fill(Color(red: 0.91, green: 0.30, blue: 0.24)).frame(width: 6, height: 6)
                            Text("\(redCount)").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if model.isManualRefreshing {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Button {
                            Task { await model.manualRefresh() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .accessibilityLabel("刷新")
                    }
                    NavigationLink(value: FriendsRoute.history) {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                    .accessibilityLabel("实时动态")
                }
            }
            .navigationDestination(for: FriendsRoute.self) { route in
                switch route {
                case .friend(let id):
                    FriendDetailView(friendID: id)
                case .history:
                    HistoryView()
                case .settings:
                    SettingsView()
                }
            }
        }
    }

    private var recentSection: some View {
        Section {
            if let latest = model.history.first {
                NavigationLink(value: FriendsRoute.history) {
                    HistoryEventRow(
                        event: latest,
                        friend: model.friends.first(where: { $0.id == latest.friendID }),
                        worlds: model.worlds
                    )
                }
                .listRowBackground(Color(uiColor: .secondarySystemGroupedBackground))
            } else {
                Text("等待变化…（好友上线、下线、换房间会显示在这里）")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            }
        } header: {
            HStack {
                Text("实时动态")
                    .textCase(nil)
                Spacer()
                NavigationLink(value: FriendsRoute.history) {
                    Text("查看全部 ›")
                        .font(.caption.weight(.medium))
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "person.2.slash")
                .font(.system(size: 44, weight: .medium))
                .foregroundStyle(.secondary)
            Text("还没有好友数据")
                .font(.headline)
            Text("首次全量同步完成后，好友会显示在这里")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                Task { await model.manualRefresh() }
            } label: {
                if model.isManualRefreshing {
                    ProgressView()
                } else {
                    Label("立即同步", systemImage: "arrow.clockwise")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.isManualRefreshing)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 80)
    }

    @ViewBuilder
    private func friendLink(_ friend: Friend, groupColors: [String: Color]) -> some View {
        let groupKey = FriendListSorter.groupKey(friend)
        let world = friend.worldID.flatMap { model.worlds[$0] }
        NavigationLink(value: FriendsRoute.friend(friend.id)) {
            FriendRow(
                friend: friend,
                world: world,
                groupColor: groupColors[groupKey],
                showCover: model.settings.friendCoverEnabled
            )
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                model.setPinned(friendID: friend.id, pinned: !friend.pinned)
            } label: {
                Label(friend.pinned ? "取消置顶" : "置顶", systemImage: friend.pinned ? "pin.slash" : "pin")
            }
            .tint(.orange)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                model.setNotify(friendID: friend.id, notify: !friend.notify)
            } label: {
                Label(friend.notify ? "关闭提醒" : "动态提醒", systemImage: friend.notify ? "bell.slash" : "bell")
            }
            .tint(friend.notify ? .gray : .blue)
        }
    }

    private func filteredFriends(query: String) -> [Friend] {
        guard !query.isEmpty else { return model.friends }
        return model.friends.filter { friend in
            friend.displayName.localizedCaseInsensitiveContains(query)
                || (friend.note?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    private func roomColorMap(for friends: [Friend]) -> [String: Color] {
        let counts = FriendListSorter.roomCounts(of: friends)
        var orderedKeys: [String] = []
        var seen = Set<String>()
        for friend in friends {
            let key = FriendListSorter.groupKey(friend)
            if counts[key, default: 0] >= 2, seen.insert(key).inserted {
                orderedKeys.append(key)
            }
        }
        var result: [String: Color] = [:]
        for (index, key) in orderedKeys.enumerated() {
            result[key] = roomColors[index % roomColors.count]
        }
        return result
    }
}

