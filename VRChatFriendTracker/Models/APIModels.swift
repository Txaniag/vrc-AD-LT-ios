import Foundation

struct LimitedUserDTO: Codable, Hashable, Sendable {
    let id: String
    let displayName: String
    let bio: String?
    let bioLinks: [String]?
    let currentAvatarImageUrl: String?
    let currentAvatarThumbnailImageUrl: String?
    let profilePicOverride: String?
    let profilePicOverrideThumbnail: String?
    let lastLogin: String?
    let lastActivity: String?
    let lastPlatform: String?
    let location: String?
    let status: String?
    let statusDescription: String?
    let pronouns: String?
    let note: String?
    let tags: [String]?
    let developerType: String?
    let isFriend: Bool?
    let friendKey: String?

    enum CodingKeys: String, CodingKey {
        case id, displayName, bio, bioLinks
        case currentAvatarImageUrl, currentAvatarThumbnailImageUrl
        case profilePicOverride, profilePicOverrideThumbnail
        case lastLogin = "last_login"
        case lastActivity = "last_activity"
        case lastPlatform = "last_platform"
        case location, status, statusDescription, pronouns, note, tags
        case developerType, isFriend, friendKey
    }
}

struct UserDTO: Codable, Hashable, Sendable {
    let id: String
    let displayName: String
    let username: String?
    let bio: String?
    let bioLinks: [String]?
    let currentAvatarImageUrl: String?
    let currentAvatarThumbnailImageUrl: String?
    let profilePicOverride: String?
    let profilePicOverrideThumbnail: String?
    let lastLogin: String?
    let lastActivity: String?
    let lastPlatform: String?
    let location: String?
    let status: String?
    let statusDescription: String?
    let note: String?
    let tags: [String]?
    let developerType: String?
    let isFriend: Bool?
    let state: String?
    let pronouns: String?
    let requiresTwoFactorAuth: [String]?

    enum CodingKeys: String, CodingKey {
        case id, displayName, username, bio, bioLinks
        case currentAvatarImageUrl, currentAvatarThumbnailImageUrl
        case profilePicOverride, profilePicOverrideThumbnail
        case lastLogin = "last_login"
        case lastActivity = "last_activity"
        case lastPlatform = "last_platform"
        case location, status, statusDescription, note, tags
        case developerType, isFriend, state, pronouns, requiresTwoFactorAuth
    }
}

struct PublicProfileDTO: Codable, Hashable, Sendable {
    let id: String?
    let displayName: String?
    let bio: String?
    let bioLinks: [String]?
    let pronouns: String?
    let status: String?
    let statusDescription: String?
    let trustTags: [String]?
    let currentAvatarImageUrl: String?
    let currentAvatarThumbnailImageUrl: String?
    let userIcon: String?
    let profilePicOverride: String?
    let tags: [String]?
}

struct UserNoteDTO: Codable, Hashable, Sendable {
    let id: String?
    let note: String?
    let targetUserId: String?
    let userId: String?
    let createdAt: String?
}

struct Verify2FAResult: Codable, Hashable, Sendable {
    let verified: Bool?
    let enabled: Bool?
}

struct UpdateUserBody: Codable, Sendable {
    let status: String?
    let statusDescription: String?
    let pronouns: String?

    init(status: String? = nil, statusDescription: String? = nil, pronouns: String? = nil) {
        self.status = status
        self.statusDescription = statusDescription
        self.pronouns = pronouns
    }
}

struct UpdateProfileBody: Codable, Sendable {
    let bio: String?
    let bioLinks: [String]?

    init(bio: String? = nil, bioLinks: [String]? = nil) {
        self.bio = bio
        self.bioLinks = bioLinks
    }
}

struct UpdateAvatarBody: Codable, Sendable {
    let name: String
}

struct PrintFilesDTO: Codable, Hashable, Sendable {
    let fileId: String?
    let image: String?
}

struct PrintDTO: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let authorId: String?
    let authorName: String?
    let createdAt: String?
    let note: String?
    let ownerId: String?
    let timestamp: String?
    let worldId: String?
    let worldName: String?
    let files: PrintFilesDTO?
}

struct FavoriteDTO: Codable, Hashable, Sendable {
    let id: String?
    let type: String?
    let favoriteId: String?
    let tags: [String]?
    let favoriteGroupName: String?
}

struct FavoriteGroupDTO: Codable, Hashable, Sendable {
    let name: String?
    let displayName: String?
    let type: String?
}

struct WorldDTO: Codable, Hashable, Sendable {
    let id: String
    let name: String?
    let description: String?
    let imageUrl: String?
    let thumbnailImageUrl: String?
    let authorName: String?
    let capacity: Int?
    let releaseStatus: String?
    let tags: [String]?
}

struct AvatarDTO: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let name: String?
    let description: String?
    let thumbnailImageUrl: String?
    let imageUrl: String?
    let authorId: String?
    let authorName: String?
    let releaseStatus: String?
}

struct InstanceDTO: Codable, Hashable, Sendable {
    let id: String?
    let name: String?
    let type: String?
    let worldId: String?
    let instanceId: String?
    let nUsers: Int?
    let userCount: Int?
    let capacity: Int?
    let region: String?
    let full: Bool?
    let ownerId: String?

    enum CodingKeys: String, CodingKey {
        case id, name, type, worldId, instanceId, nUsers = "n_users"
        case userCount, capacity, region, full, ownerId
    }
}

enum LoginAttemptResult: Sendable {
    case success(UserDTO)
    case needsTwoFactor([String])
}

extension LimitedUserDTO {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? ""
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        bio = try container.decodeIfPresent(String.self, forKey: .bio)
        bioLinks = try container.decodeIfPresent([String].self, forKey: .bioLinks)
        currentAvatarImageUrl = try container.decodeIfPresent(String.self, forKey: .currentAvatarImageUrl)
        currentAvatarThumbnailImageUrl = try container.decodeIfPresent(String.self, forKey: .currentAvatarThumbnailImageUrl)
        profilePicOverride = try container.decodeIfPresent(String.self, forKey: .profilePicOverride)
        profilePicOverrideThumbnail = try container.decodeIfPresent(String.self, forKey: .profilePicOverrideThumbnail)
        lastLogin = try container.decodeIfPresent(String.self, forKey: .lastLogin)
        lastActivity = try container.decodeIfPresent(String.self, forKey: .lastActivity)
        lastPlatform = try container.decodeIfPresent(String.self, forKey: .lastPlatform)
        location = try container.decodeIfPresent(String.self, forKey: .location)
        status = try container.decodeIfPresent(String.self, forKey: .status)
        statusDescription = try container.decodeIfPresent(String.self, forKey: .statusDescription)
        pronouns = try container.decodeIfPresent(String.self, forKey: .pronouns)
        note = try container.decodeIfPresent(String.self, forKey: .note)
        tags = try container.decodeIfPresent([String].self, forKey: .tags)
        developerType = try container.decodeIfPresent(String.self, forKey: .developerType)
        isFriend = try container.decodeIfPresent(Bool.self, forKey: .isFriend)
        friendKey = try container.decodeIfPresent(String.self, forKey: .friendKey)
    }
}

extension UserDTO {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? ""
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        username = try container.decodeIfPresent(String.self, forKey: .username)
        bio = try container.decodeIfPresent(String.self, forKey: .bio)
        bioLinks = try container.decodeIfPresent([String].self, forKey: .bioLinks)
        currentAvatarImageUrl = try container.decodeIfPresent(String.self, forKey: .currentAvatarImageUrl)
        currentAvatarThumbnailImageUrl = try container.decodeIfPresent(String.self, forKey: .currentAvatarThumbnailImageUrl)
        profilePicOverride = try container.decodeIfPresent(String.self, forKey: .profilePicOverride)
        profilePicOverrideThumbnail = try container.decodeIfPresent(String.self, forKey: .profilePicOverrideThumbnail)
        lastLogin = try container.decodeIfPresent(String.self, forKey: .lastLogin)
        lastActivity = try container.decodeIfPresent(String.self, forKey: .lastActivity)
        lastPlatform = try container.decodeIfPresent(String.self, forKey: .lastPlatform)
        location = try container.decodeIfPresent(String.self, forKey: .location)
        status = try container.decodeIfPresent(String.self, forKey: .status)
        statusDescription = try container.decodeIfPresent(String.self, forKey: .statusDescription)
        note = try container.decodeIfPresent(String.self, forKey: .note)
        tags = try container.decodeIfPresent([String].self, forKey: .tags)
        developerType = try container.decodeIfPresent(String.self, forKey: .developerType)
        isFriend = try container.decodeIfPresent(Bool.self, forKey: .isFriend)
        state = try container.decodeIfPresent(String.self, forKey: .state)
        pronouns = try container.decodeIfPresent(String.self, forKey: .pronouns)
        requiresTwoFactorAuth = try container.decodeIfPresent([String].self, forKey: .requiresTwoFactorAuth)
    }
}
