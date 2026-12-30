import Foundation

enum TrustRank: String, Codable, CaseIterable, Sendable {
    case visitor = "VISITOR"
    case newUser = "NEW_USER"
    case user = "USER"
    case knownUser = "KNOWN_USER"
    case trustedUser = "TRUSTED_USER"

    static func from(tags: [String]?) -> TrustRank {
        guard let tags, !tags.isEmpty else { return .visitor }
        if tags.contains("system_trust_veteran") { return .trustedUser }
        if tags.contains("system_trust_trusted") { return .knownUser }
        if tags.contains("system_trust_known") { return .user }
        if tags.contains("system_trust_basic") { return .newUser }
        return .visitor
    }

    static func isTroll(tags: [String]?) -> Bool {
        guard let tags else { return false }
        return tags.contains("system_troll") || tags.contains("system_probable_troll")
    }

    static func isModerator(tags: [String]?, developerType: String?) -> Bool {
        if let tags, tags.contains("admin_moderator") { return true }
        guard let developerType, !developerType.isEmpty else { return false }
        return developerType != "none"
    }

    var title: String {
        switch self {
        case .visitor: return "Visitor"
        case .newUser: return "New User"
        case .user: return "User"
        case .knownUser: return "Known User"
        case .trustedUser: return "Trusted User"
        }
    }

    var sortOrder: Int {
        switch self {
        case .visitor: return 0
        case .newUser: return 1
        case .user: return 2
        case .knownUser: return 3
        case .trustedUser: return 4
        }
    }
}

enum StatusLight {
    static let active = "active"
    static let joinMe = "join me"
    static let askMe = "ask me"
    static let busy = "busy"
    static let offline = "offline"

    static func label(status: String?, isOnline: Bool) -> String {
        guard isOnline else { return "离线" }
        switch status {
        case joinMe: return "Join Me"
        case askMe: return "Ask Me"
        case busy: return "Busy"
        default: return "在线"
        }
    }

    static func priority(status: String?, isOnline: Bool) -> Int {
        guard isOnline else { return 90 }
        switch status {
        case joinMe: return 0
        case askMe: return 2
        case busy: return 3
        default: return 1
        }
    }

    static func isOnline(location: String?, state: String?) -> Bool {
        if state == "online" || state == "active" { return true }
        guard let location, !location.isEmpty else { return false }
        return location != offline
    }
}

enum HistoryType: String, Codable, Sendable {
    case bio, rank, status, room
}

struct Friend: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var displayName: String
    var note: String?
    var avatarURL: String?
    var avatarFallbackURL: String?
    var bio: String?
    var bioLinks: [String]
    var pronouns: String?
    var tags: [String]
    var trustRank: TrustRank
    var isTroll: Bool
    var isModerator: Bool
    var status: String?
    var statusDescription: String?
    var location: String?
    var worldID: String?
    var instanceID: String?
    var isOnline: Bool
    var lastLogin: String?
    var lastActivity: String?
    var lastPlatform: String?
    var lastActiveAt: Date?
    var tagsCheckedAt: Date?
    var profileCheckedAt: Date?
    var lastSeenAt: Date
    var updatedAt: Date
    var pinned: Bool
    var notify: Bool

    static func empty(id: String, now: Date = Date()) -> Friend {
        Friend(
            id: id,
            displayName: id,
            note: nil,
            avatarURL: nil,
            avatarFallbackURL: nil,
            bio: nil,
            bioLinks: [],
            pronouns: nil,
            tags: [],
            trustRank: .visitor,
            isTroll: false,
            isModerator: false,
            status: nil,
            statusDescription: nil,
            location: nil,
            worldID: nil,
            instanceID: nil,
            isOnline: false,
            lastLogin: nil,
            lastActivity: nil,
            lastPlatform: nil,
            lastActiveAt: nil,
            tagsCheckedAt: nil,
            profileCheckedAt: nil,
            lastSeenAt: now,
            updatedAt: now,
            pinned: false,
            notify: false
        )
    }
}

struct World: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var thumbnailURL: String?
    var imageURL: String?
    var authorName: String?
    var description: String?
    var capacity: Int?
    var releaseStatus: String?
    var tags: [String]
    var updatedAt: Date
}

struct HistoryEvent: Codable, Hashable, Identifiable, Sendable {
    var id: Int64
    var friendID: String
    var type: HistoryType
    var oldValue: String?
    var newValue: String?
    var timestamp: Date
}

struct DiagnosticEntry: Codable, Hashable, Identifiable, Sendable {
    var id: String = UUID().uuidString
    var time: Date
    var tag: String
    var message: String
}

struct AppSnapshot: Codable, Sendable {
    var schemaVersion: Int
    var friends: [Friend]
    var worlds: [World]
    var history: [HistoryEvent]
    var nextHistoryID: Int64
    var lastFullSyncUsername: String?
    var notifyCursor: Int64
    var ownUser: UserDTO?
    var lastSyncAt: Date?
    var diagnostics: [DiagnosticEntry]

    static func empty() -> AppSnapshot {
        AppSnapshot(
            schemaVersion: 1,
            friends: [],
            worlds: [],
            history: [],
            nextHistoryID: 1,
            lastFullSyncUsername: nil,
            notifyCursor: 0,
            ownUser: nil,
            lastSyncAt: nil,
            diagnostics: []
        )
    }
}

enum ThemeMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case system, light, dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }
}

struct AppSettings: Codable, Equatable, Sendable {
    var themeMode: ThemeMode
    var friendCoverEnabled: Bool
    var autoRefreshEnabled: Bool
    var backgroundRefreshEnabled: Bool
    var autoLoginEnabled: Bool

    private enum CodingKeys: String, CodingKey {
        case themeMode
        case friendCoverEnabled
        case autoRefreshEnabled
        case backgroundRefreshEnabled
        case autoLoginEnabled
    }

    static let `default` = AppSettings(
        themeMode: .system,
        friendCoverEnabled: true,
        autoRefreshEnabled: true,
        backgroundRefreshEnabled: false,
        autoLoginEnabled: true
    )

    init(
        themeMode: ThemeMode,
        friendCoverEnabled: Bool,
        autoRefreshEnabled: Bool,
        backgroundRefreshEnabled: Bool,
        autoLoginEnabled: Bool
    ) {
        self.themeMode = themeMode
        self.friendCoverEnabled = friendCoverEnabled
        self.autoRefreshEnabled = autoRefreshEnabled
        self.backgroundRefreshEnabled = backgroundRefreshEnabled
        self.autoLoginEnabled = autoLoginEnabled
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        themeMode = try container.decodeIfPresent(ThemeMode.self, forKey: .themeMode) ?? .system
        friendCoverEnabled = try container.decodeIfPresent(Bool.self, forKey: .friendCoverEnabled) ?? true
        autoRefreshEnabled = try container.decodeIfPresent(Bool.self, forKey: .autoRefreshEnabled) ?? true
        backgroundRefreshEnabled = try container.decodeIfPresent(Bool.self, forKey: .backgroundRefreshEnabled) ?? false
        autoLoginEnabled = try container.decodeIfPresent(Bool.self, forKey: .autoLoginEnabled) ?? true
    }
}

struct WorldFavoriteGroup: Identifiable, Hashable, Sendable {
    let key: String
    let name: String
    let worlds: [World]

    var id: String { key }
}

struct FriendChangeNotice: Sendable {
    let friendID: String
    let title: String
    let text: String
    let isWatched: Bool
}

struct ToastMessage: Identifiable, Equatable, Sendable {
    let id = UUID()
    let text: String
}

struct TwoFactorChallenge: Equatable, Sendable {
    var methods: [String]
    var selectedMethod: String
}
