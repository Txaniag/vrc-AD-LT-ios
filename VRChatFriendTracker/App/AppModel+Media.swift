import Foundation

extension AppModel {
    func loadWorldFavorites(force: Bool = false) async {
        guard phase == .loggedIn, !favoritesLoading else { return }
        let generation = sessionGeneration
        if favoritesLoaded, !force, let loadedAt = lastWorldFavoritesLoadedAt,
           Date().timeIntervalSince(loadedAt) < 120 {
            return
        }

        favoritesLoading = true
        favoritesError = nil
        defer {
            if sessionGeneration == generation {
                favoritesLoading = false
            }
        }

        do {
            var favorites: [FavoriteDTO] = []
            var offset = 0
            while favorites.count < 300, offset < 1000 {
                let page = try await api.getFavorites(type: "world", offset: offset, limit: 100)
                favorites.append(contentsOf: page)
                if page.count < 100 { break }
                offset += page.count
            }

            var orderedIDs: [String] = []
            var seen = Set<String>()
            var groupByID: [String: String] = [:]
            for favorite in favorites {
                guard let id = favorite.favoriteId, !id.isEmpty, seen.insert(id).inserted else { continue }
                orderedIDs.append(id)
                groupByID[id] = favoriteGroupKey(favorite)
            }

            guard !orderedIDs.isEmpty else {
                guard isCurrentSession(generation) else { return }
                favoriteGroups = []
                favoritesLoaded = true
                lastWorldFavoritesLoadedAt = Date()
                return
            }

            let groupNames = (try? await api.getFavoriteGroups(type: "world")) ?? [:]
            guard isCurrentSession(generation) else { return }

            var snapshot = data
            var worldByID = Dictionary(
                snapshot.worlds.map { ($0.id, $0) },
                uniquingKeysWith: { _, newest in newest }
            )
            let idsToFetch = orderedIDs.filter { id in
                force || worldByID[id] == nil
            }
            let (outcomes, fatalError) = await engine.fetchWorlds(ids: idsToFetch)
            guard isCurrentSession(generation) else { return }
            if let fatalError {
                if fatalError.statusCode == 401 {
                    handleSessionExpired(message: "登录已过期，请重新登录")
                    return
                }
                favoritesError = fatalError.statusCode == 429
                    ? "请求过于频繁，收藏载入不完整"
                    : "部分世界载入失败：\(fatalError.localizedDescription)"
            }

            var changed = false
            for outcome in outcomes {
                if let dto = outcome.world {
                    let world = makeWorld(dto)
                    upsertWorld(world, snapshot: &snapshot)
                    worldByID[world.id] = world
                    changed = true
                } else if outcome.notFound {
                    let placeholder = World(
                        id: outcome.id,
                        name: "未知世界",
                        thumbnailURL: nil,
                        imageURL: nil,
                        authorName: nil,
                        description: nil,
                        capacity: nil,
                        releaseStatus: nil,
                        tags: [],
                        updatedAt: Date()
                    )
                    upsertWorld(placeholder, snapshot: &snapshot)
                    worldByID[placeholder.id] = placeholder
                    changed = true
                } else if let message = outcome.errorMessage {
                    logDiagnostic("FAV", "\(outcome.id): \(message)")
                }
            }

            var buckets: [String: [World]] = [:]
            for id in orderedIDs {
                guard let world = worldByID[id] else { continue }
                let key = groupByID[id] ?? "ungrouped"
                buckets[key, default: []].append(world)
            }
            let sortedKeys = buckets.keys.sorted { left, right in
                let leftIndex = favoriteGroupSortIndex(left)
                let rightIndex = favoriteGroupSortIndex(right)
                if leftIndex != rightIndex { return leftIndex < rightIndex }
                return left < right
            }
            let groups = sortedKeys.compactMap { key -> WorldFavoriteGroup? in
                guard let worlds = buckets[key], !worlds.isEmpty else { return nil }
                let displayName = nonEmpty(groupNames[key]?.displayName)
                    ?? defaultFavoriteGroupLabel(key)
                return WorldFavoriteGroup(key: key, name: displayName, worlds: worlds)
            }

            if changed {
                publishData(snapshot)
                persistSnapshot()
            }

            if groups.isEmpty {
                favoriteGroups = []
                favoritesLoaded = false
                if favoritesError == nil {
                    favoritesError = "地图信息获取失败，请重试"
                }
            } else {
                favoriteGroups = groups
                favoritesLoaded = true
                favoritesError = nil
            }
            lastWorldFavoritesLoadedAt = Date()
        } catch let error as APIError {
            guard isCurrentSession(generation) else { return }
            if error.statusCode == 401 {
                handleSessionExpired(message: "登录已过期，请重新登录")
            } else {
                favoritesError = error.statusCode == 429
                    ? "请求过于频繁，请稍后再试"
                    : "获取失败：\(error.localizedDescription)"
                logDiagnostic("FAV", favoritesError ?? "")
            }
        } catch {
            guard isCurrentSession(generation) else { return }
            favoritesError = "获取失败：\(error.localizedDescription)"
            logDiagnostic("FAV", "获取收藏失败：\(error.localizedDescription)")
        }
    }

    func loadOwnAvatars(force: Bool = false) async {
        guard phase == .loggedIn, !avatarsLoading else { return }
        let generation = sessionGeneration
        if avatarsLoaded, !force { return }

        avatarsLoading = true
        avatarsError = nil
        defer {
            if sessionGeneration == generation {
                avatarsLoading = false
            }
        }

        do {
            var all: [AvatarDTO] = []
            var seen = Set<String>()
            var offset = 0
            while offset < 1000 {
                let page = try await api.getOwnAvatars(offset: offset, limit: 100)
                for avatar in page where seen.insert(avatar.id).inserted {
                    all.append(avatar)
                }
                if page.count < 100 { break }
                offset += page.count
            }
            guard isCurrentSession(generation) else { return }
            ownAvatars = all
            avatarsLoaded = true
            avatarsError = nil
        } catch let error as APIError {
            guard isCurrentSession(generation) else { return }
            if error.statusCode == 401 {
                handleSessionExpired(message: "登录已过期，请重新登录")
            } else {
                avatarsError = "获取失败：\(error.localizedDescription)"
                logDiagnostic("AVATAR", avatarsError ?? "")
            }
        } catch {
            guard isCurrentSession(generation) else { return }
            avatarsError = "获取失败：\(error.localizedDescription)"
            logDiagnostic("AVATAR", "获取模型失败：\(error.localizedDescription)")
        }
    }

    @discardableResult
    func renameAvatar(id: String, newName: String) async -> Bool {
        guard phase == .loggedIn else { return false }
        let generation = sessionGeneration
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 64 else {
            showToast("名称不能为空且不能超过 64 个字符")
            return false
        }
        do {
            let updated = try await api.updateAvatar(id: id, name: name)
            guard isCurrentSession(generation) else { return false }
            if let index = ownAvatars.firstIndex(where: { $0.id == id }) {
                ownAvatars[index] = updated
            }
            showToast("已重命名")
            return true
        } catch let error as APIError {
            guard isCurrentSession(generation) else { return false }
            if error.statusCode == 401 {
                handleSessionExpired(message: "登录已过期，请重新登录")
            } else {
                showToast("重命名失败：\(error.localizedDescription)")
                logDiagnostic("AVATAR", "重命名失败：\(error.localizedDescription)")
            }
            return false
        } catch {
            guard isCurrentSession(generation) else { return false }
            showToast("重命名失败：\(error.localizedDescription)")
            return false
        }
    }

    func loadPrints(force: Bool = false) async {
        guard phase == .loggedIn, !printsLoading else { return }
        let generation = sessionGeneration
        if printsLoaded, !force { return }

        printsLoading = true
        printsError = nil
        defer {
            if sessionGeneration == generation {
                printsLoading = false
            }
        }

        do {
            var userID = data.ownUser?.id
            if userID?.isEmpty != false {
                let me = try await api.getCurrentUser()
                guard isCurrentSession(generation) else { return }
                userID = me.id
                var snapshot = data
                snapshot.ownUser = me
                publishData(snapshot)
                persistSnapshot()
            }
            guard let userID, !userID.isEmpty else {
                printsError = "无法获取用户信息，请重新登录"
                return
            }

            var firstError: APIError?
            func probe(useN: Bool) async -> [PrintDTO]? {
                do {
                    let page1 = try await api.getUserPrints(userID: userID, offset: 0, limit: 100, useN: useN)
                    let page2 = try await api.getUserPrints(userID: userID, offset: 10, limit: 100, useN: useN)
                    var seen = Set<String>()
                    return (page1 + page2).filter { seen.insert($0.id).inserted }
                } catch let error as APIError {
                    if firstError == nil { firstError = error }
                    return nil
                } catch {
                    return nil
                }
            }

            let byNumber = await probe(useN: false)
            let byN = await probe(useN: true)
            guard isCurrentSession(generation) else { return }

            let chosen: [PrintDTO]
            let useN: Bool
            if let byNumber, let byN {
                if byN.count > byNumber.count {
                    chosen = byN
                    useN = true
                } else {
                    chosen = byNumber
                    useN = false
                }
            } else if let byNumber {
                chosen = byNumber
                useN = false
            } else if let byN {
                chosen = byN
                useN = true
            } else {
                throw firstError ?? APIError(
                    statusCode: -1,
                    message: "无法读取拍立得列表",
                    requiresTwoFactorAuth: [],
                    bodyPreview: ""
                )
            }

            var all = chosen
            var seen = Set(all.map(\.id))
            var offset = 10
            var emptyPages = 0
            while offset < 2000, emptyPages < 2 {
                let page = try await api.getUserPrints(userID: userID, offset: offset, limit: 100, useN: useN)
                let fresh = page.filter { seen.insert($0.id).inserted }
                if fresh.isEmpty {
                    emptyPages += 1
                } else {
                    emptyPages = 0
                    all.append(contentsOf: fresh)
                }
                offset += max(page.count, 1)
            }
            guard isCurrentSession(generation) else { return }
            prints = all
            printsLoaded = true
            printsError = nil
        } catch let error as APIError {
            guard isCurrentSession(generation) else { return }
            if error.statusCode == 401 {
                handleSessionExpired(message: "登录已过期，请重新登录")
            } else {
                printsError = "获取失败：\(error.localizedDescription)"
                logDiagnostic("PRINTS", printsError ?? "")
            }
        } catch {
            guard isCurrentSession(generation) else { return }
            printsError = "获取失败：\(error.localizedDescription)"
            logDiagnostic("PRINTS", "获取拍立得失败：\(error.localizedDescription)")
        }
    }

    @discardableResult
    func uploadPrint(imageData: Data, mimeType: String, fileExtension: String) async -> Bool {
        guard phase == .loggedIn, !uploadPrintInProgress else { return false }
        let generation = sessionGeneration
        uploadPrintInProgress = true
        defer {
            if sessionGeneration == generation {
                uploadPrintInProgress = false
            }
        }
        do {
            _ = try await api.uploadPrint(
                imageData: imageData,
                mimeType: mimeType,
                fileExtension: fileExtension
            )
            guard isCurrentSession(generation) else { return false }
            showToast("上传成功")
            await loadPrints(force: true)
            return true
        } catch let error as APIError {
            guard isCurrentSession(generation) else { return false }
            if error.statusCode == 401 {
                handleSessionExpired(message: "登录已过期，请重新登录")
            } else {
                showToast("上传失败：\(error.localizedDescription)")
                logDiagnostic("PRINTS", "上传失败：\(error.localizedDescription)")
            }
            return false
        } catch {
            guard isCurrentSession(generation) else { return false }
            showToast("上传失败：\(error.localizedDescription)")
            logDiagnostic("PRINTS", "上传失败：\(error.localizedDescription)")
            return false
        }
    }

    @discardableResult
    func deletePrint(id: String) async -> Bool {
        guard phase == .loggedIn else { return false }
        let generation = sessionGeneration
        do {
            try await api.deletePrint(id: id)
            guard isCurrentSession(generation) else { return false }
            prints.removeAll { $0.id == id }
            showToast("已删除")
            return true
        } catch let error as APIError {
            guard isCurrentSession(generation) else { return false }
            if error.statusCode == 401 {
                handleSessionExpired(message: "登录已过期，请重新登录")
            } else {
                showToast("删除失败：\(error.localizedDescription)")
            }
            return false
        } catch {
            guard isCurrentSession(generation) else { return false }
            showToast("删除失败：\(error.localizedDescription)")
            return false
        }
    }

    func imageData(for urlString: String, requiresAuth: Bool) async -> Data? {
        let key = "\(requiresAuth ? "auth" : "public")|\(urlString)" as NSString
        if let cached = imageCache.object(forKey: key) {
            return cached as Data
        }
        do {
            let data = try await api.fetchImage(urlString: urlString, requiresAuth: requiresAuth)
            imageCache.setObject(data as NSData, forKey: key)
            return data
        } catch {
            logDiagnostic("IMAGE", "图片载入失败：\(error.localizedDescription)")
            return nil
        }
    }

    private func favoriteGroupKey(_ favorite: FavoriteDTO) -> String {
        if let name = nonEmpty(favorite.favoriteGroupName) { return name }
        if let tag = favorite.tags?.first(where: { nonEmpty($0) != nil }) { return tag }
        return "ungrouped"
    }

    private func favoriteGroupSortIndex(_ key: String) -> Int {
        guard key.hasPrefix("worlds") else { return Int.max }
        let suffix = String(key.dropFirst("worlds".count))
        return Int(suffix) ?? Int.max
    }

    private func defaultFavoriteGroupLabel(_ key: String) -> String {
        if key == "ungrouped" { return "未分类" }
        if key.hasPrefix("worlds") {
            let suffix = String(key.dropFirst("worlds".count))
            if !suffix.isEmpty { return "地图收藏 \(suffix)" }
        }
        return key
    }
}
