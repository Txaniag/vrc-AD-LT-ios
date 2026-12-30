import Foundation

enum SyncOutcome: Sendable {
    case done(changed: Int, friendCount: Int, initial: Bool)
    case authExpired
    case failed(String)
}

private struct NotificationPayload: Sendable {
    let friendID: String
    let title: String
    let body: String
}

extension AppModel {
    func manualRefresh() async {
        guard phase == .loggedIn, !isManualRefreshing else { return }
        isManualRefreshing = true
        let outcome = await syncPresence(
            light: false,
            forceOffline: true,
            manual: true,
            isBackground: false
        )
        isManualRefreshing = false
        if case .done = outcome {
            detailTask = Task { @MainActor [weak self] in
                await self?.refreshDetails(forceIDs: nil, forceAll: true)
            }
        }
    }

    func syncPresence(
        light: Bool,
        forceOffline: Bool,
        manual: Bool,
        isBackground: Bool
    ) async -> SyncOutcome {
        await presenceLock.withLock {
            await performPresenceSync(
                light: light,
                forceOffline: forceOffline,
                manual: manual,
                isBackground: isBackground
            )
        }
    }

    func refreshFriendNow(_ friendID: String) async {
        await refreshDetails(forceIDs: [friendID], forceAll: false)
    }

    func loadWorld(id: String) async -> World? {
        if let cached = worlds[id], cached.name != "未知世界" { return cached }
        let generation = sessionGeneration
        do {
            let dto = try await api.getWorld(id: id)
            guard isCurrentSession(generation) else { return nil }
            let world = makeWorld(dto)
            var snapshot = data
            upsertWorld(world, snapshot: &snapshot)
            publishData(snapshot)
            persistSnapshot()
            return world
        } catch let error as APIError {
            guard isCurrentSession(generation) else { return worlds[id] }
            if error.statusCode == 401 {
                handleSessionExpired(message: "登录已过期，请重新登录")
            } else {
                logDiagnostic("WORLD", "获取世界 \(id) 失败：\(error.localizedDescription)")
            }
            return worlds[id]
        } catch {
            guard isCurrentSession(generation) else { return worlds[id] }
            logDiagnostic("WORLD", "获取世界 \(id) 失败：\(error.localizedDescription)")
            return worlds[id]
        }
    }

    func loadInstance(id: String) async -> InstanceDTO? {
        do {
            return try await api.getInstance(id: id)
        } catch let error as APIError {
            if error.statusCode == 401 {
                handleSessionExpired(message: "登录已过期，请重新登录")
            } else {
                logDiagnostic("WORLD", "获取房间详情失败：\(error.localizedDescription)")
            }
            return nil
        } catch {
            logDiagnostic("WORLD", "获取房间详情失败：\(error.localizedDescription)")
            return nil
        }
    }

    func loadMutualFriends(friendID: String) async -> [LimitedUserDTO] {
        var result: [LimitedUserDTO] = []
        var seen = Set<String>()
        var offset = 0
        do {
            while offset < 300 {
                let page = try await api.getMutualFriends(userID: friendID, offset: offset, limit: 100)
                for item in page where seen.insert(item.id).inserted {
                    result.append(item)
                }
                if page.count < 100 { break }
                offset += page.count
            }
            return result
        } catch let error as APIError {
            if error.statusCode == 401 {
                handleSessionExpired(message: "登录已过期，请重新登录")
            } else {
                logDiagnostic("FRIEND", "获取共同好友失败：\(error.localizedDescription)")
            }
            return result
        } catch {
            logDiagnostic("FRIEND", "获取共同好友失败：\(error.localizedDescription)")
            return result
        }
    }

    func refreshDetails(forceIDs: [String]?, forceAll: Bool) async {
        guard phase == .loggedIn else { return }
        if isDetailSyncing {
            if forceAll { pendingDetailForceAll = true }
            if let forceIDs { pendingDetailIDs.formUnion(forceIDs) }
            return
        }
        let generation = sessionGeneration
        isDetailSyncing = true
        defer {
            isDetailSyncing = false
            let retryIDs = pendingDetailIDs
            let retryAll = pendingDetailForceAll
            pendingDetailIDs.removeAll()
            pendingDetailForceAll = false
            if phase == .loggedIn, retryAll || !retryIDs.isEmpty {
                detailTask = Task { @MainActor [weak self] in
                    await self?.refreshDetails(
                        forceIDs: retryIDs.isEmpty ? nil : Array(retryIDs),
                        forceAll: retryAll
                    )
                }
            }
        }

        let startSnapshot = data
        let worldCache = Set(startSnapshot.worlds.map(\.id))
        let worldIDs = Array(Set(startSnapshot.friends.compactMap { friend -> String? in
            guard friend.isOnline, let worldID = friend.worldID, !worldCache.contains(worldID) else { return nil }
            return worldID
        })).prefix(20)
        let fetchedWorldIDs = Array(worldIDs)

        let profileIDs: [String]
        if let forceIDs {
            profileIDs = Array(Set(forceIDs))
        } else {
            let now = Date()
            let candidates = startSnapshot.friends
                .filter { needsProfileRefresh($0, now: now) }
                .sorted(by: profilePriority)
            profileIDs = Array(candidates.prefix(forceAll ? 24 : 8).map(\.id))
        }

        let notesResult = await engine.fetchNotes()
        guard isCurrentSession(generation) else { return }
        let (worldOutcomes, worldFatal) = await engine.fetchWorlds(ids: fetchedWorldIDs)
        guard isCurrentSession(generation) else { return }
        if let worldFatal {
            if worldFatal.statusCode == 401 {
                handleSessionExpired(message: "登录已过期，请重新登录")
            } else {
                lastSyncError = worldFatal.statusCode == 429
                    ? "请求过于频繁（限流），稍后自动重试"
                    : worldFatal.localizedDescription
                logDiagnostic("SYNC", "世界详情刷新中止：\(worldFatal.localizedDescription)")
            }
            return
        }
        let (profileOutcomes, profileFatal) = await engine.fetchProfiles(ids: profileIDs)
        guard isCurrentSession(generation) else { return }

        if let fatal = profileFatal {
            if fatal.statusCode == 401 {
                handleSessionExpired(message: "登录已过期，请重新登录")
            } else {
                lastSyncError = fatal.statusCode == 429
                    ? "请求过于频繁（限流），稍后自动重试"
                    : fatal.localizedDescription
                logDiagnostic("SYNC", "详情刷新中止：\(fatal.localizedDescription)")
            }
            return
        }

        var snapshot = data
        let now = Date()

        if let notes = notesResult.notes {
            applyNotes(notes, snapshot: &snapshot, now: now)
        } else if let message = notesResult.message {
            logDiagnostic("SYNC", "NOTES: \(message)")
        }

        for outcome in worldOutcomes {
            if let worldDTO = outcome.world {
                upsertWorld(makeWorld(worldDTO, now: now), snapshot: &snapshot)
            } else if outcome.notFound {
                upsertWorld(
                    World(
                        id: outcome.id,
                        name: "未知世界",
                        thumbnailURL: nil,
                        imageURL: nil,
                        authorName: nil,
                        description: nil,
                        capacity: nil,
                        releaseStatus: nil,
                        tags: [],
                        updatedAt: now
                    ),
                    snapshot: &snapshot
                )
            } else if let message = outcome.errorMessage {
                logDiagnostic("WORLD", "\(outcome.id): \(message)")
            }
        }

        for outcome in profileOutcomes {
            applyProfileOutcome(outcome, snapshot: &snapshot, now: now)
        }

        publishData(snapshot)
        persistSnapshot()
        if forceAll {
            logDiagnostic("SYNC", "资料刷新完成：目标 \(profileIDs.count) 位，世界 \(fetchedWorldIDs.count) 个")
        }
    }

    private func performPresenceSync(
        light: Bool,
        forceOffline: Bool,
        manual: Bool,
        isBackground: Bool
    ) async -> SyncOutcome {
        guard phase == .loggedIn else { return .authExpired }
        let generation = sessionGeneration
        let startedAt = Date()
        let accountKey = self.accountKey
        let initialBootstrap = data.friends.isEmpty || data.lastFullSyncUsername != accountKey
        let fullList = forceOffline || initialBootstrap

        do {
            if !light {
                let me = try await api.getCurrentUser()
                var snapshot = data
                if snapshot.ownUser == nil, !me.id.isEmpty {
                    snapshot.ownUser = me
                    publishData(snapshot)
                }
            }

            let fetched = try await engine.fetchPresence(fullList: fullList)
            guard isCurrentSession(generation), tokenStore.authToken != nil else { return .authExpired }
            let onlineIDs = Set(fetched.online.map(\.id))

            var snapshot = data
            var changes = 0
            var notices: [FriendChangeNotice] = []

            for dto in fetched.online {
                changes += applyLimited(dto, snapshot: &snapshot, notices: &notices)
            }

            if fullList {
                let offlineOnly = (fetched.offline ?? []).filter { !onlineIDs.contains($0.id) }
                for dto in offlineOnly {
                    changes += applyLimited(dto, snapshot: &snapshot, notices: &notices)
                }
                if let offlineList = fetched.offline {
                    let allKnownIDs = onlineIDs.union(Set(offlineList.map(\.id)))
                    let removedIDs = Set(
                        snapshot.friends
                            .filter { !allKnownIDs.contains($0.id) }
                            .map(\.id)
                    )
                    if !removedIDs.isEmpty {
                        snapshot.friends.removeAll { removedIDs.contains($0.id) }
                        snapshot.history.removeAll { removedIDs.contains($0.friendID) }
                        logDiagnostic("SYNC", "移除已不在好友列表的缓存 \(removedIDs.count) 位")
                    }
                }
                snapshot.lastFullSyncUsername = accountKey
                logDiagnostic(
                    "SYNC",
                    "全量同步：在线 \(fetched.online.count) 位，离线/全量返回 \(fetched.offline?.count ?? 0) 位"
                )
            }

            if !forceOffline {
                changes += markMissingOffline(
                    onlineIDs: onlineIDs,
                    requiredStrikes: isBackground ? 1 : 2,
                    snapshot: &snapshot,
                    notices: &notices
                )
            }

            let notificationPayloads = prepareWatchedNotifications(
                snapshot: &snapshot,
                isBackground: isBackground
            )
            snapshot.lastSyncAt = Date()
            publishData(snapshot)
            persistSnapshot()
            lastSyncError = nil

            if !isBackground {
                notifyForeground(notices)
            }
            for payload in notificationPayloads {
                Task {
                    await NotificationService.shared.post(
                        friendID: payload.friendID,
                        title: payload.title,
                        body: payload.body
                    )
                }
            }

            if initialBootstrap, !isBackground {
                Task { @MainActor [weak self] in
                    await self?.refreshDetails(forceIDs: nil, forceAll: true)
                }
            }

            let elapsed = Int(Date().timeIntervalSince(startedAt) * 1000)
            if manual || elapsed > 3000 {
                logDiagnostic("SYNC", "presence 用时 \(elapsed)ms，变化 \(changes) 条")
            }
            return .done(changed: changes, friendCount: snapshot.friends.count, initial: initialBootstrap)
        } catch is CancellationError {
            return .failed("已取消")
        } catch let error as APIError {
            guard isCurrentSession(generation) else { return .authExpired }
            if error.statusCode == 401 {
                handleSessionExpired(message: "登录已过期，请重新登录")
                return .authExpired
            }
            let message: String
            if error.statusCode == 429 {
                message = "请求过于频繁（限流），稍后自动重试"
            } else {
                message = error.localizedDescription
            }
            lastSyncError = message
            logDiagnostic("SYNC", "同步失败：\(message)")
            persistSnapshot()
            return .failed(message)
        } catch {
            guard isCurrentSession(generation) else { return .failed("已取消") }
            let message = error.localizedDescription
            lastSyncError = message
            logDiagnostic("SYNC", "同步失败：\(message)")
            persistSnapshot()
            return .failed(message)
        }
    }

    @discardableResult
    private func applyLimited(
        _ dto: LimitedUserDTO,
        snapshot: inout AppSnapshot,
        notices: inout [FriendChangeNotice]
    ) -> Int {
        let now = Date()
        let index = snapshot.friends.firstIndex(where: { $0.id == dto.id })
        let old = index.map { snapshot.friends[$0] }
        var friend = old ?? Friend.empty(id: dto.id, now: now)

        friend.displayName = nonEmpty(dto.displayName) ?? old?.displayName ?? dto.id
        if let avatar = resolvedAvatar(from: dto) {
            friend.avatarURL = avatar
            friend.avatarFallbackURL = resolvedAvatarFallback(from: dto) ?? old?.avatarFallbackURL
        }
        if let bio = dto.bio, !bio.isEmpty { friend.bio = bio }
        if let links = dto.bioLinks, !links.isEmpty { friend.bioLinks = links }
        if let pronouns = dto.pronouns, !pronouns.isEmpty { friend.pronouns = pronouns }
        if let note = dto.note, !note.isEmpty { friend.note = note }
        if let status = dto.status, !status.isEmpty { friend.status = status }
        if let description = dto.statusDescription {
            friend.statusDescription = description.isEmpty ? nil : description
        }
        if let lastLogin = dto.lastLogin { friend.lastLogin = lastLogin }
        if let lastActivity = dto.lastActivity { friend.lastActivity = lastActivity }
        if let lastPlatform = dto.lastPlatform { friend.lastPlatform = lastPlatform }

        if let location = dto.location {
            friend.location = location
            let parsed = InstanceUtil.parseLocation(location)
            friend.worldID = parsed.worldID
            friend.instanceID = parsed.instanceID
            friend.isOnline = parsed.isOnline
        } else if old == nil {
            friend.isOnline = StatusLight.isOnline(location: dto.location, state: nil)
        }

        if old == nil, let developerType = dto.developerType {
            friend.isModerator = TrustRank.isModerator(tags: nil, developerType: developerType)
        }

        if friend.isOnline {
            if old?.isOnline != true { friend.lastActiveAt = now }
        } else if let active = TimeUtil.parseISO(dto.lastActivity) ?? TimeUtil.parseISO(dto.lastLogin) {
            friend.lastActiveAt = active
        }
        friend.lastSeenAt = now
        friend.updatedAt = now

        let changes = recordTransitions(
            old: old,
            new: friend,
            snapshot: &snapshot,
            notices: &notices,
            now: now
        )

        if let index {
            snapshot.friends[index] = friend
        } else {
            snapshot.friends.append(friend)
        }
        return changes
    }

    private func markMissingOffline(
        onlineIDs: Set<String>,
        requiredStrikes: Int,
        snapshot: inout AppSnapshot,
        notices: inout [FriendChangeNotice]
    ) -> Int {
        let now = Date()
        var changes = 0
        for index in snapshot.friends.indices where snapshot.friends[index].isOnline {
            let id = snapshot.friends[index].id
            if onlineIDs.contains(id) {
                missingOnlineStreak.removeValue(forKey: id)
                continue
            }
            let streak = (missingOnlineStreak[id] ?? 0) + 1
            if streak < max(1, requiredStrikes) {
                missingOnlineStreak[id] = streak
                continue
            }
            missingOnlineStreak.removeValue(forKey: id)
            let old = snapshot.friends[index]
            var offline = old
            offline.isOnline = false
            offline.location = StatusLight.offline
            offline.worldID = nil
            offline.instanceID = nil
            offline.lastSeenAt = now
            offline.updatedAt = now
            changes += recordTransitions(
                old: old,
                new: offline,
                snapshot: &snapshot,
                notices: &notices,
                now: now
            )
            snapshot.friends[index] = offline
        }
        return changes
    }

    @discardableResult
    private func recordTransitions(
        old: Friend?,
        new: Friend,
        snapshot: inout AppSnapshot,
        notices: inout [FriendChangeNotice],
        now: Date
    ) -> Int {
        guard let old else { return 0 }
        var changes = 0
        let displayName = nonEmpty(new.note) ?? new.displayName

        if old.isOnline != new.isOnline {
            let oldValue = old.isOnline ? "在线" : "离线"
            let newValue = new.isOnline ? "在线" : "离线"
            changes += recordEvent(
                friendID: new.id,
                type: .status,
                oldValue: oldValue,
                newValue: newValue,
                snapshot: &snapshot,
                now: now
            )
            notices.append(
                FriendChangeNotice(
                    friendID: new.id,
                    title: displayName,
                    text: new.isOnline ? "上线了" : "下线了",
                    isWatched: new.notify
                )
            )
        }

        if old.isOnline && new.isOnline && old.worldID != new.worldID {
            changes += recordEvent(
                friendID: new.id,
                type: .room,
                oldValue: old.worldID,
                newValue: new.worldID,
                snapshot: &snapshot,
                now: now
            )
            let worldName = new.worldID.flatMap { id in
                snapshot.worlds.first(where: { $0.id == id })?.name
            } ?? "私密房间"
            notices.append(
                FriendChangeNotice(
                    friendID: new.id,
                    title: displayName,
                    text: "进入 \(worldName)",
                    isWatched: new.notify
                )
            )
        }
        return changes
    }

    @discardableResult
    private func recordEvent(
        friendID: String,
        type: HistoryType,
        oldValue: String?,
        newValue: String?,
        snapshot: inout AppSnapshot,
        now: Date
    ) -> Int {
        if let latest = snapshot.history.first(where: { $0.friendID == friendID && $0.type == type }),
           latest.oldValue == oldValue, latest.newValue == newValue {
            return 0
        }
        let values = [oldValue ?? "", newValue ?? ""].sorted()
        let key = "\(friendID)|\(type.rawValue)|\(values[0])|\(values[1])"
        if let last = flapCooldowns[key], now.timeIntervalSince(last) < 60 {
            return 0
        }
        flapCooldowns[key] = now
        if flapCooldowns.count > 2000 {
            flapCooldowns = flapCooldowns.filter { now.timeIntervalSince($0.value) < 300 }
        }

        let event = HistoryEvent(
            id: snapshot.nextHistoryID,
            friendID: friendID,
            type: type,
            oldValue: oldValue,
            newValue: newValue,
            timestamp: now
        )
        snapshot.nextHistoryID += 1
        snapshot.history.insert(event, at: 0)
        if snapshot.history.count > 5000 {
            snapshot.history.removeLast(snapshot.history.count - 5000)
        }
        return 1
    }

    private func prepareWatchedNotifications(
        snapshot: inout AppSnapshot,
        isBackground: Bool
    ) -> [NotificationPayload] {
        let pending = snapshot.history
            .filter { $0.id > snapshot.notifyCursor }
            .sorted { $0.id < $1.id }
        guard let newestID = pending.last?.id else { return [] }
        snapshot.notifyCursor = newestID

        guard isBackground, settings.backgroundRefreshEnabled else { return [] }
        let watched = Dictionary(
            snapshot.friends.filter(\.notify).map { ($0.id, $0) },
            uniquingKeysWith: { _, newest in newest }
        )
        guard !watched.isEmpty else { return [] }
        let worldMap = Dictionary(
            snapshot.worlds.map { ($0.id, $0) },
            uniquingKeysWith: { _, newest in newest }
        )
        var payloads: [NotificationPayload] = []
        for event in pending {
            guard let friend = watched[event.friendID],
                  let body = HistoryFormatter.notificationBody(event, worlds: worldMap) else { continue }
            payloads.append(
                NotificationPayload(
                    friendID: friend.id,
                    title: nonEmpty(friend.note) ?? friend.displayName,
                    body: body
                )
            )
        }
        return payloads
    }

    private func notifyForeground(_ notices: [FriendChangeNotice]) {
        guard let first = notices.first else { return }
        if notices.count == 1 {
            showToast("\(first.title) \(first.text)")
        } else {
            showToast("\(first.title) \(first.text)（另有 \(notices.count - 1) 条变化）")
        }
    }

    private func needsProfileRefresh(_ friend: Friend, now: Date) -> Bool {
        let activeAge: TimeInterval
        if let active = friend.lastActiveAt {
            activeAge = now.timeIntervalSince(active)
        } else {
            activeAge = .greatestFiniteMagnitude
        }
        if friend.avatarURL?.isEmpty != false {
            if !friend.isOnline, activeAge > 30 * 24 * 3600,
               friend.profileCheckedAt != nil, friend.tagsCheckedAt != nil {
                return false
            }
            return true
        }
        guard let profileChecked = friend.profileCheckedAt,
              let tagsChecked = friend.tagsCheckedAt else {
            return true
        }
        if !friend.isOnline, activeAge > 30 * 24 * 3600 { return false }

        let tagTTL: TimeInterval = friend.isOnline ? 24 * 3600 : 72 * 3600
        if now.timeIntervalSince(tagsChecked) > tagTTL { return true }
        let profileTTL: TimeInterval = friend.isOnline ? 2 * 3600 : 24 * 3600
        if now.timeIntervalSince(profileChecked) > profileTTL { return true }
        if friend.bio?.isEmpty != false {
            let blankTTL: TimeInterval = friend.isOnline ? 30 * 60 : 24 * 3600
            if now.timeIntervalSince(profileChecked) > blankTTL { return true }
        }
        return false
    }

    private func profilePriority(_ left: Friend, _ right: Friend) -> Bool {
        if left.isOnline != right.isOnline { return left.isOnline }
        if left.notify != right.notify { return left.notify }
        if left.pinned != right.pinned { return left.pinned }
        let leftActive = left.lastActiveAt ?? .distantPast
        let rightActive = right.lastActiveAt ?? .distantPast
        if leftActive != rightActive { return leftActive > rightActive }
        return (left.tagsCheckedAt ?? .distantPast) < (right.tagsCheckedAt ?? .distantPast)
    }

    private func applyNotes(_ notes: [UserNoteDTO], snapshot: inout AppSnapshot, now: Date) {
        var byTarget: [String: String] = [:]
        for note in notes {
            guard let target = note.targetUserId ?? note.userId, !target.isEmpty else { continue }
            let trimmed = note.note?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let trimmed, !trimmed.isEmpty { byTarget[target] = trimmed }
        }
        for index in snapshot.friends.indices {
            let friendID = snapshot.friends[index].id
            let newNote = byTarget[friendID]
            if snapshot.friends[index].note != newNote {
                snapshot.friends[index].note = newNote
                snapshot.friends[index].updatedAt = now
            }
        }
    }

    private func applyProfileOutcome(
        _ outcome: ProfileFetchOutcome,
        snapshot: inout AppSnapshot,
        now: Date
    ) {
        if outcome.gone {
            snapshot.friends.removeAll { $0.id == outcome.id }
            snapshot.history.removeAll { $0.friendID == outcome.id }
            logDiagnostic("FRIEND", "好友已不存在，移除 \(outcome.id)")
            return
        }
        guard let index = snapshot.friends.firstIndex(where: { $0.id == outcome.id }) else { return }
        let old = snapshot.friends[index]
        var friend = old
        let user = outcome.user
        let profile = outcome.profile

        if let name = nonEmpty(profile?.displayName) ?? nonEmpty(user?.displayName) {
            friend.displayName = name
        }

        if let primary = publicProfileAvatar(profile) {
            friend.avatarURL = primary
            friend.avatarFallbackURL = publicProfileAvatarFallback(profile) ?? old.avatarFallbackURL
        } else if let primary = resolvedAvatar(from: user) {
            friend.avatarURL = primary
            friend.avatarFallbackURL = resolvedAvatarFallback(from: user) ?? old.avatarFallbackURL
        }

        if let links = profile?.bioLinks, !links.isEmpty { friend.bioLinks = links }
        if let pronouns = profile?.pronouns, !pronouns.isEmpty { friend.pronouns = pronouns }

        let tags = firstNonEmptyList([profile?.trustTags, profile?.tags, user?.tags])
        if let tags {
            let newRank = TrustRank.from(tags: tags)
            let tagsWereKnown = old.tagsCheckedAt != nil
            if tagsWereKnown, old.trustRank != newRank {
                recordEvent(
                    friendID: friend.id,
                    type: .rank,
                    oldValue: old.trustRank.rawValue,
                    newValue: newRank.rawValue,
                    snapshot: &snapshot,
                    now: now
                )
            }
            friend.tags = tags
            friend.trustRank = newRank
            friend.isTroll = TrustRank.isTroll(tags: tags)
            friend.isModerator = TrustRank.isModerator(tags: tags, developerType: user?.developerType)
            friend.tagsCheckedAt = now
        } else if let developerType = user?.developerType {
            friend.isModerator = TrustRank.isModerator(tags: friend.tags, developerType: developerType)
        }

        if let profile {
            friend.profileCheckedAt = now
            if let bio = profile.bio, bio != old.bio {
                recordEvent(
                    friendID: friend.id,
                    type: .bio,
                    oldValue: old.bio,
                    newValue: bio,
                    snapshot: &snapshot,
                    now: now
                )
                friend.bio = bio
            }
        }

        if let message = outcome.errorMessage {
            logDiagnostic("PROFILE", "\(old.displayName): \(message)")
        }
        friend.updatedAt = now
        snapshot.friends[index] = friend
    }

    func makeWorld(_ dto: WorldDTO, now: Date = Date()) -> World {
        World(
            id: dto.id,
            name: nonEmpty(dto.name) ?? dto.id,
            thumbnailURL: nonEmpty(dto.thumbnailImageUrl) ?? nonEmpty(dto.imageUrl),
            imageURL: nonEmpty(dto.imageUrl),
            authorName: dto.authorName,
            description: dto.description,
            capacity: dto.capacity,
            releaseStatus: dto.releaseStatus,
            tags: dto.tags ?? [],
            updatedAt: now
        )
    }

    func upsertWorld(_ world: World, snapshot: inout AppSnapshot) {
        if let index = snapshot.worlds.firstIndex(where: { $0.id == world.id }) {
            snapshot.worlds[index] = world
        } else {
            snapshot.worlds.append(world)
        }
    }

    private func resolvedAvatar(from dto: LimitedUserDTO?) -> String? {
        guard let dto else { return nil }
        return firstNonEmpty([
            dto.profilePicOverrideThumbnail,
            dto.profilePicOverride,
            dto.currentAvatarThumbnailImageUrl,
            dto.currentAvatarImageUrl,
        ])
    }

    private func resolvedAvatarFallback(from dto: LimitedUserDTO?) -> String? {
        guard let dto else { return nil }
        let usesOverride = nonEmpty(dto.profilePicOverrideThumbnail) != nil || nonEmpty(dto.profilePicOverride) != nil
        guard usesOverride else { return nil }
        return firstNonEmpty([dto.currentAvatarThumbnailImageUrl, dto.currentAvatarImageUrl])
    }

    private func resolvedAvatar(from dto: UserDTO?) -> String? {
        guard let dto else { return nil }
        return firstNonEmpty([
            dto.profilePicOverrideThumbnail,
            dto.profilePicOverride,
            dto.currentAvatarThumbnailImageUrl,
            dto.currentAvatarImageUrl,
        ])
    }

    private func resolvedAvatarFallback(from dto: UserDTO?) -> String? {
        guard let dto else { return nil }
        let usesOverride = nonEmpty(dto.profilePicOverrideThumbnail) != nil || nonEmpty(dto.profilePicOverride) != nil
        guard usesOverride else { return nil }
        return firstNonEmpty([dto.currentAvatarThumbnailImageUrl, dto.currentAvatarImageUrl])
    }

    private func publicProfileAvatar(_ profile: PublicProfileDTO?) -> String? {
        guard let profile else { return nil }
        return firstNonEmpty([
            profile.profilePicOverride,
            profile.userIcon,
            profile.currentAvatarThumbnailImageUrl,
            profile.currentAvatarImageUrl,
        ])
    }

    private func publicProfileAvatarFallback(_ profile: PublicProfileDTO?) -> String? {
        guard let profile else { return nil }
        let usesOverride = nonEmpty(profile.profilePicOverride) != nil || nonEmpty(profile.userIcon) != nil
        guard usesOverride else { return nil }
        return firstNonEmpty([profile.currentAvatarThumbnailImageUrl, profile.currentAvatarImageUrl])
    }

    private func firstNonEmpty(_ values: [String?]) -> String? {
        for value in values {
            if let value = nonEmpty(value) { return value }
        }
        return nil
    }

    private func firstNonEmptyList(_ lists: [[String]?]) -> [String]? {
        for list in lists {
            if let list, !list.isEmpty { return list }
        }
        return nil
    }

    func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
