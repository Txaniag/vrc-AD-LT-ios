import Combine
import Foundation

enum AppPhase: Equatable {
    case restoring
    case loggedOut
    case loggedIn
}

@MainActor
final class AppModel: ObservableObject {
    let tokenStore: TokenStore
    let api: APIClient
    let storage: AppStorage
    let engine: SyncEngine
    let presenceLock = AsyncLock()
    let imageCache = NSCache<NSString, NSData>()

    var data: AppSnapshot

    @Published var settings: AppSettings {
        didSet {
            guard oldValue != settings else { return }
            storage.saveSettings(settings)
            settingsDidChange(from: oldValue)
        }
    }

    @Published var phase: AppPhase = .restoring
    @Published var friends: [Friend] = []
    @Published var worlds: [String: World] = [:]
    @Published var history: [HistoryEvent] = []
    @Published var ownUser: UserDTO?
    @Published var username: String?
    @Published var lastSyncAt: Date?
    @Published var lastSyncError: String?
    @Published var isManualRefreshing = false
    @Published var diagnostics: [DiagnosticEntry] = []
    @Published var twoFactorChallenge: TwoFactorChallenge?
    @Published var isLoggingIn = false
    @Published var loginError: String?
    @Published var toast: ToastMessage?

    @Published var favoriteGroups: [WorldFavoriteGroup] = []
    @Published var favoritesLoading = false
    @Published var favoritesLoaded = false
    @Published var favoritesError: String?

    @Published var ownAvatars: [AvatarDTO] = []
    @Published var avatarsLoading = false
    @Published var avatarsLoaded = false
    @Published var avatarsError: String?

    @Published var prints: [PrintDTO] = []
    @Published var printsLoading = false
    @Published var printsLoaded = false
    @Published var printsError: String?
    @Published var uploadPrintInProgress = false

    var pollingTask: Task<Void, Never>?
    var detailTask: Task<Void, Never>?
    var toastTask: Task<Void, Never>?
    var isDetailSyncing = false
    var pollTick = 0
    var didBootstrap = false
    var missingOnlineStreak: [String: Int] = [:]
    var flapCooldowns: [String: Date] = [:]
    var sessionGeneration = 0
    var pendingDetailIDs: Set<String> = []
    var pendingDetailForceAll = false

    var pendingBasicAuth: String?
    var pendingMethod: String?
    var pendingUsername: String?
    var pendingPassword: String?
    var pendingRemember = false

    var lastWorldFavoritesLoadedAt: Date?

    init() {
        let storage = AppStorage()
        let tokenStore = TokenStore(keychain: KeychainStore())
        let api = APIClient(tokenStore: tokenStore)
        let loaded = storage.loadSnapshot()

        self.storage = storage
        self.tokenStore = tokenStore
        self.api = api
        self.engine = SyncEngine(api: api)
        self.data = loaded
        self.settings = storage.loadSettings()
        imageCache.countLimit = 100

        publishData(loaded)
        self.username = tokenStore.username
        self.lastSyncError = nil
    }

    var accountKey: String {
        (username ?? data.lastFullSyncUsername ?? "default")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    var hasSavedCredentials: Bool {
        guard settings.autoLoginEnabled,
              let savedUsername = tokenStore.username,
              let savedPassword = tokenStore.savedPassword else {
            return false
        }
        return !savedUsername.isEmpty && !savedPassword.isEmpty
    }

    func bootstrap() async {
        guard !didBootstrap else { return }
        didBootstrap = true
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            phase = .loggedOut
            return
        }

        if tokenStore.authToken != nil {
            phase = .loggedIn
            logDiagnostic("AUTH", "恢复本地会话")
            startPolling()
            Task { @MainActor [weak self] in
                await self?.refreshOwnProfile()
            }
            return
        }

        if settings.autoLoginEnabled,
           let savedUsername = tokenStore.username,
           let savedPassword = tokenStore.savedPassword,
           !savedUsername.isEmpty,
           !savedPassword.isEmpty {
            await performLogin(
                username: savedUsername,
                password: savedPassword,
                remember: true,
                isAutoLogin: true
            )
            return
        }

        phase = .loggedOut
    }

    func login(username: String, password: String, remember: Bool) async {
        await performLogin(username: username, password: password, remember: remember, isAutoLogin: false)
    }

    func autoLoginWithSavedCredentials() async {
        guard let savedUsername = tokenStore.username,
              let savedPassword = tokenStore.savedPassword,
              !savedUsername.isEmpty, !savedPassword.isEmpty else {
            loginError = "没有可用的已保存凭据"
            return
        }
        await performLogin(
            username: savedUsername,
            password: savedPassword,
            remember: true,
            isAutoLogin: true
        )
    }

    func selectTwoFactorMethod(_ method: String) {
        guard APIClient.supportedTwoFactorMethods.contains(method) else { return }
        pendingMethod = method
        if var challenge = twoFactorChallenge {
            challenge.selectedMethod = method
            twoFactorChallenge = challenge
        }
    }

    func verifyTwoFactor(code: String) async {
        let trimmedCode = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCode.isEmpty else {
            loginError = "请输入验证码"
            return
        }
        guard let basic = pendingBasicAuth, let challenge = twoFactorChallenge else {
            loginError = "登录状态已失效，请重新输入账号密码"
            return
        }

        isLoggingIn = true
        loginError = nil
        defer { isLoggingIn = false }

        let method = APIClient.supportedTwoFactorMethods.contains(challenge.selectedMethod)
            ? challenge.selectedMethod
            : (pendingMethod ?? "totp")
        pendingMethod = method

        do {
            if tokenStore.pendingAuthToken == nil {
                logDiagnostic("LOGIN", "2FA 会话丢失，重新发起登录")
                let retry = try await api.loginAttempt(basicAuth: basic)
                switch retry {
                case .success(let user):
                    completeLogin(user: user)
                    return
                case .needsTwoFactor(let methods):
                    let filtered = methods.filter { APIClient.supportedTwoFactorMethods.contains($0) }
                    if !filtered.isEmpty {
                        twoFactorChallenge = TwoFactorChallenge(methods: filtered, selectedMethod: method)
                    }
                }
            }
            guard tokenStore.pendingAuthToken != nil else {
                loginError = "两步验证会话已过期，请重新点击登录"
                return
            }

            _ = try await api.verifyTwoFactor(method: method, code: trimmedCode)
            tokenStore.promotePendingAuth()
            logDiagnostic("LOGIN", "2FA(\(method)) 验证通过")

            let user = try await api.getCurrentUser()
            let remaining = (user.requiresTwoFactorAuth ?? []).filter {
                APIClient.supportedTwoFactorMethods.contains($0)
            }
            guard !user.id.isEmpty, remaining.isEmpty else {
                loginError = "两步验证已完成，但会话没有建立，请重新登录"
                return
            }
            completeLogin(user: user)
        } catch let error as APIError {
            logDiagnostic("LOGIN", "2FA 失败 HTTP \(error.statusCode) \(error.bodyPreview)")
            if error.statusCode == 401 {
                let lower = error.message.lowercased()
                if lower.contains("missing credentials") {
                    loginError = "登录会话已失效，请返回重新输入账号密码"
                } else if lower.contains("invalid") {
                    loginError = "验证码错误或已过期，请确认验证方式"
                } else {
                    loginError = "验证码验证失败 (HTTP 401)"
                }
            } else if error.statusCode == 429 {
                loginError = "请求过于频繁，请稍后再试"
            } else {
                loginError = error.localizedDescription
            }
        } catch {
            loginError = "网络错误：\(error.localizedDescription)"
        }
    }

    func cancelTwoFactor() {
        twoFactorChallenge = nil
        loginError = nil
        clearPendingLogin()
    }

    func logout() async {
        logDiagnostic("AUTH", "退出登录")
        sessionGeneration += 1
        stopPolling()
        detailTask?.cancel()
        detailTask = nil
        try? await api.logout()

        tokenStore.clearAll()
        clearPendingLogin()
        resetMediaState()

        let diagnostics = Array(data.diagnostics.suffix(60))
        var fresh = AppSnapshot.empty()
        fresh.diagnostics = diagnostics
        publishData(fresh)
        persistSnapshot()

        username = nil
        lastSyncError = nil
        loginError = nil
        twoFactorChallenge = nil
        phase = .loggedOut
        BackgroundRefreshManager.shared.schedule(enabled: false)
    }

    func verifySession() async -> Bool {
        do {
            let user = try await api.getCurrentUser()
            if !user.id.isEmpty {
                showToast("当前登录会话有效")
                return true
            }
            showToast("会话响应无效")
            return false
        } catch let error as APIError {
            if error.statusCode == 401 {
                handleSessionExpired(message: "登录已过期，请重新登录")
            } else {
                showToast("检查失败：\(error.localizedDescription)")
            }
            return false
        } catch {
            showToast("检查失败：\(error.localizedDescription)")
            return false
        }
    }

    func handleSessionExpired(message: String) {
        guard phase == .loggedIn else { return }
        logDiagnostic("AUTH", "会话失效：\(message)")
        sessionGeneration += 1
        stopPolling()
        detailTask?.cancel()
        detailTask = nil
        tokenStore.clearAuthSession(keepTwoFactor: true)
        clearPendingLogin()
        resetMediaState()

        lastSyncError = nil
        phase = .loggedOut
        loginError = message
        BackgroundRefreshManager.shared.schedule(enabled: false)
        persistSnapshot()
    }

    func refreshOwnProfile() async {
        guard phase == .loggedIn else { return }
        let generation = sessionGeneration
        do {
            let authUser = try await api.getCurrentUser()
            let fullUser = try? await api.getUser(id: authUser.id)
            let profile = try? await api.getProfile(id: authUser.id, asSelf: true)
            guard isCurrentSession(generation) else { return }
            let merged = Self.mergeOwnUser(authUser, full: fullUser, profile: profile)
            var snapshot = data
            snapshot.ownUser = merged
            publishData(snapshot)
            persistSnapshot()
        } catch let error as APIError {
            guard isCurrentSession(generation) else { return }
            if error.statusCode == 401 {
                handleSessionExpired(message: "登录已过期，请重新登录")
            } else {
                logDiagnostic("ME", "获取本人资料失败：\(error.localizedDescription)")
            }
        } catch {
            guard isCurrentSession(generation) else { return }
            logDiagnostic("ME", "获取本人资料失败：\(error.localizedDescription)")
        }
    }

    @discardableResult
    func updateOwnStatus(_ status: String) async -> Bool {
        guard let userID = data.ownUser?.id else { return false }
        do {
            _ = try await api.updateUser(id: userID, body: UpdateUserBody(status: status))
            await refreshOwnProfile()
            showToast("状态已更新")
            return true
        } catch {
            await handleProfileMutationError(error, action: "设置状态")
            return false
        }
    }

    @discardableResult
    func updateOwnStatusDescription(_ text: String) async -> Bool {
        guard let userID = data.ownUser?.id else { return false }
        do {
            _ = try await api.updateUser(
                id: userID,
                body: UpdateUserBody(statusDescription: text.trimmingCharacters(in: .whitespacesAndNewlines))
            )
            await refreshOwnProfile()
            showToast("状态文字已更新")
            return true
        } catch {
            await handleProfileMutationError(error, action: "修改状态文字")
            return false
        }
    }

    @discardableResult
    func updateOwnPronouns(_ text: String) async -> Bool {
        guard let userID = data.ownUser?.id else { return false }
        do {
            _ = try await api.updateUser(
                id: userID,
                body: UpdateUserBody(pronouns: String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(32)))
            )
            await refreshOwnProfile()
            showToast("人称代词已更新")
            return true
        } catch {
            await handleProfileMutationError(error, action: "修改人称代词")
            return false
        }
    }

    @discardableResult
    func updateOwnBio(_ text: String) async -> Bool {
        guard let userID = data.ownUser?.id else { return false }
        do {
            _ = try await api.updateProfile(
                id: userID,
                body: UpdateProfileBody(bio: text.trimmingCharacters(in: .whitespacesAndNewlines))
            )
            await refreshOwnProfile()
            showToast("简介已更新")
            return true
        } catch {
            await handleProfileMutationError(error, action: "修改简介")
            return false
        }
    }

    func setPinned(friendID: String, pinned: Bool) {
        guard let index = data.friends.firstIndex(where: { $0.id == friendID }) else { return }
        data.friends[index].pinned = pinned
        data.friends[index].updatedAt = Date()
        publishData(data)
        persistSnapshot()
        showToast(pinned ? "已置顶" : "已取消置顶")
    }

    func setNotify(friendID: String, notify: Bool) {
        guard let index = data.friends.firstIndex(where: { $0.id == friendID }) else { return }
        data.friends[index].notify = notify
        data.friends[index].updatedAt = Date()
        publishData(data)
        persistSnapshot()
        if notify {
            Task { @MainActor [weak self] in
                let allowed = await NotificationService.shared.requestAuthorization()
                if !allowed {
                    self?.showToast("未获得通知权限，请在系统设置中开启")
                } else if self?.settings.backgroundRefreshEnabled != true {
                    self?.showToast("已开启提醒；建议同时开启“后台刷新”")
                } else {
                    self?.showToast("已开启该好友的动态提醒")
                }
            }
        } else {
            showToast("已关闭该好友的动态提醒")
        }
    }

    func clearHistory() {
        data.history = []
        data.notifyCursor = 0
        publishData(data)
        persistSnapshot()
        showToast("历史记录已清空")
    }

    func performBackgroundRefresh() async -> Bool {
        if phase == .restoring, tokenStore.authToken != nil {
            didBootstrap = true
            username = tokenStore.username
            phase = .loggedIn
        }
        guard phase == .loggedIn else { return false }
        let outcome = await syncPresence(
            light: true,
            forceOffline: false,
            manual: false,
            isBackground: true
        )
        BackgroundRefreshManager.shared.schedule(enabled: settings.backgroundRefreshEnabled)
        if case .done = outcome { return true }
        return false
    }

    func startPolling() {
        stopPolling()
        guard phase == .loggedIn, settings.autoRefreshEnabled else { return }
        pollingTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, self.phase == .loggedIn, self.settings.autoRefreshEnabled else { break }
                let outcome = await self.syncPresence(
                    light: true,
                    forceOffline: false,
                    manual: false,
                    isBackground: false
                )
                var delaySeconds: UInt64 = 5
                switch outcome {
                case .authExpired:
                    return
                case .failed(let message):
                    if message.contains("限流") { delaySeconds = 30 }
                case .done:
                    self.pollTick += 1
                    if self.pollTick % 12 == 0, !self.isDetailSyncing {
                        self.detailTask = Task { @MainActor [weak self] in
                            await self?.refreshDetails(forceIDs: nil, forceAll: false)
                        }
                    }
                }
                do {
                    try await Task.sleep(nanoseconds: delaySeconds * 1_000_000_000)
                } catch {
                    return
                }
            }
        }
    }

    func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    func showToast(_ text: String) {
        toastTask?.cancel()
        let message = ToastMessage(text: text)
        toast = message
        toastTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(nanoseconds: 2_700_000_000)
            } catch {
                return
            }
            guard let self, self.toast?.id == message.id else { return }
            self.toast = nil
        }
    }

    func logDiagnostic(_ tag: String, _ message: String) {
        let entry = DiagnosticEntry(time: Date(), tag: tag, message: message)
        var entries = data.diagnostics
        entries.append(entry)
        entries = Array(entries.suffix(60))
        data.diagnostics = entries
        diagnostics = entries
    }

    func clearDiagnostics() {
        data.diagnostics = []
        diagnostics = []
        persistSnapshot()
        showToast("诊断信息已清空")
    }

    func publishData(_ snapshot: AppSnapshot) {
        data = snapshot
        friends = FriendListSorter.sorted(snapshot.friends)
        worlds = Dictionary(snapshot.worlds.map { ($0.id, $0) }, uniquingKeysWith: { _, newest in newest })
        history = snapshot.history.sorted { $0.timestamp > $1.timestamp }
        ownUser = snapshot.ownUser
        lastSyncAt = snapshot.lastSyncAt
        diagnostics = snapshot.diagnostics
    }

    func persistSnapshot() {
        storage.saveSnapshot(data)
    }

    func isCurrentSession(_ generation: Int) -> Bool {
        phase == .loggedIn && sessionGeneration == generation
    }

    private func performLogin(
        username inputUsername: String,
        password: String,
        remember: Bool,
        isAutoLogin: Bool = false
    ) async {
        let trimmed = inputUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            loginError = "请输入 VRChat 账号"
            phase = .loggedOut
            return
        }
        guard !password.isEmpty else {
            loginError = "请输入密码"
            phase = .loggedOut
            return
        }

        isLoggingIn = true
        loginError = nil
        twoFactorChallenge = nil
        tokenStore.prepareForLogin()
        tokenStore.username = trimmed

        let basic = APIClient.basicAuth(username: trimmed, password: password)
        pendingBasicAuth = basic
        pendingUsername = trimmed
        pendingPassword = password
        pendingRemember = remember
        pendingMethod = nil
        logDiagnostic("LOGIN", "尝试登录账号 \(trimmed)")

        defer { isLoggingIn = false }

        do {
            let result = try await api.loginAttempt(basicAuth: basic)
            switch result {
            case .success(let user):
                completeLogin(user: user)
            case .needsTwoFactor(let methods):
                let filtered = methods.filter { APIClient.supportedTwoFactorMethods.contains($0) }
                guard let first = filtered.first else {
                    loginError = "账号要求不支持的验证方式"
                    phase = .loggedOut
                    clearPendingLogin()
                    return
                }
                pendingMethod = first
                twoFactorChallenge = TwoFactorChallenge(methods: filtered, selectedMethod: first)
                phase = .loggedOut
                logDiagnostic("LOGIN", "需要两步验证：\(filtered.joined(separator: ", "))")
            }
        } catch let error as APIError {
            logDiagnostic("LOGIN", "HTTP \(error.statusCode) \(error.bodyPreview)")
            if error.statusCode == 401 {
                loginError = "用户名或密码错误"
                if isAutoLogin {
                    tokenStore.clearSavedCredentials()
                }
            } else if error.statusCode == 429 {
                loginError = "请求过于频繁，请稍后再试"
            } else {
                loginError = error.localizedDescription
            }
            phase = .loggedOut
            clearPendingLogin()
        } catch {
            loginError = "网络错误：\(error.localizedDescription)"
            phase = .loggedOut
            clearPendingLogin()
        }
    }

    private func completeLogin(user: UserDTO) {
        tokenStore.promotePendingAuth()
        let methodCheck = (user.requiresTwoFactorAuth ?? []).filter {
            APIClient.supportedTwoFactorMethods.contains($0)
        }
        guard !user.id.isEmpty, methodCheck.isEmpty else {
            loginError = "登录未完成，请重试"
            phase = .loggedOut
            return
        }

        let account = pendingUsername ?? tokenStore.username ?? user.username ?? "default"
        let normalizedAccount = account
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let previousID = data.ownUser?.id
        let previousAccount = data.lastFullSyncUsername?.lowercased()
        if (previousID != nil && previousID != user.id)
            || (previousAccount != nil && previousAccount != normalizedAccount) {
            let diagnostics = data.diagnostics
            var fresh = AppSnapshot.empty()
            fresh.diagnostics = diagnostics
            data = fresh
            resetMediaState()
        }

        if pendingRemember, let password = pendingPassword {
            tokenStore.saveCredentials(username: account, password: password)
        } else {
            tokenStore.clearSavedCredentials()
            tokenStore.username = account
        }

        sessionGeneration += 1
        data.ownUser = user
        username = account
        pendingBasicAuth = nil
        pendingMethod = nil
        pendingUsername = nil
        pendingPassword = nil
        pendingRemember = false
        twoFactorChallenge = nil
        loginError = nil
        phase = .loggedIn
        publishData(data)
        persistSnapshot()
        logDiagnostic("LOGIN", "登录成功：\(user.displayName)")
        showToast("登录成功")
        startPolling()

        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.refreshOwnProfile()
            _ = await self.syncPresence(light: true, forceOffline: false, manual: false, isBackground: false)
            await self.refreshDetails(forceIDs: nil, forceAll: true)
        }
    }

    private func clearPendingLogin() {
        pendingBasicAuth = nil
        pendingMethod = nil
        pendingUsername = nil
        pendingPassword = nil
        pendingRemember = false
    }

    private func resetMediaState() {
        favoriteGroups = []
        favoritesLoading = false
        favoritesLoaded = false
        favoritesError = nil
        lastWorldFavoritesLoadedAt = nil
        ownAvatars = []
        avatarsLoading = false
        avatarsLoaded = false
        avatarsError = nil
        prints = []
        printsLoading = false
        printsLoaded = false
        printsError = nil
        uploadPrintInProgress = false
        isManualRefreshing = false
        isDetailSyncing = false
        pendingDetailIDs.removeAll()
        pendingDetailForceAll = false
    }

    private func settingsDidChange(from oldValue: AppSettings) {
        if oldValue.autoLoginEnabled && !settings.autoLoginEnabled {
            tokenStore.clearSavedCredentials()
        }
        if oldValue.autoRefreshEnabled != settings.autoRefreshEnabled, phase == .loggedIn {
            if settings.autoRefreshEnabled {
                startPolling()
            } else {
                stopPolling()
            }
        }
        if oldValue.backgroundRefreshEnabled != settings.backgroundRefreshEnabled {
            BackgroundRefreshManager.shared.schedule(enabled: settings.backgroundRefreshEnabled && phase == .loggedIn)
            if settings.backgroundRefreshEnabled {
                Task { @MainActor [weak self] in
                    let allowed = await NotificationService.shared.requestAuthorization()
                    if !allowed {
                        self?.showToast("未获得通知权限，请在系统设置中开启")
                    }
                }
            }
        }
    }

    private func handleProfileMutationError(_ error: Error, action: String) async {
        if let apiError = error as? APIError {
            if apiError.statusCode == 401 {
                handleSessionExpired(message: "登录已过期，请重新登录")
            } else {
                logDiagnostic("ME", "\(action)失败：\(apiError.localizedDescription)")
                showToast("\(action)失败：\(apiError.localizedDescription)")
            }
        } else {
            logDiagnostic("ME", "\(action)失败：\(error.localizedDescription)")
            showToast("\(action)失败：\(error.localizedDescription)")
        }
    }

    private static func mergeOwnUser(
        _ auth: UserDTO,
        full: UserDTO?,
        profile: PublicProfileDTO?
    ) -> UserDTO {
        let bio = profile?.bio ?? auth.bio
        let profileLinks = profile?.bioLinks
        let bioLinks = (profileLinks?.isEmpty == false) ? profileLinks : auth.bioLinks
        let pronouns = profile?.pronouns ?? auth.pronouns
        let fullTags = full?.tags
        let profileTags = profile?.trustTags
        let tags = (fullTags?.isEmpty == false)
            ? fullTags
            : ((profileTags?.isEmpty == false) ? profileTags : auth.tags)

        let states = [auth.state, full?.state].compactMap { $0 }
        let state = states.first(where: { $0 != StatusLight.offline }) ?? full?.state ?? auth.state
        let locations = [auth.location, full?.location].compactMap { $0 }
        let location = locations.first(where: { !$0.isEmpty && $0 != StatusLight.offline })
            ?? full?.location
            ?? auth.location

        return UserDTO(
            id: auth.id,
            displayName: auth.displayName,
            username: auth.username ?? full?.username,
            bio: bio,
            bioLinks: bioLinks,
            currentAvatarImageUrl: auth.currentAvatarImageUrl ?? full?.currentAvatarImageUrl,
            currentAvatarThumbnailImageUrl: auth.currentAvatarThumbnailImageUrl ?? full?.currentAvatarThumbnailImageUrl,
            profilePicOverride: auth.profilePicOverride ?? full?.profilePicOverride,
            profilePicOverrideThumbnail: auth.profilePicOverrideThumbnail ?? full?.profilePicOverrideThumbnail,
            lastLogin: full?.lastLogin ?? auth.lastLogin,
            lastActivity: full?.lastActivity ?? auth.lastActivity,
            lastPlatform: full?.lastPlatform ?? auth.lastPlatform,
            location: location,
            status: full?.status ?? auth.status,
            statusDescription: full?.statusDescription ?? auth.statusDescription,
            note: auth.note ?? full?.note,
            tags: tags,
            developerType: full?.developerType ?? auth.developerType,
            isFriend: auth.isFriend,
            state: state,
            pronouns: pronouns,
            requiresTwoFactorAuth: auth.requiresTwoFactorAuth
        )
    }
}
