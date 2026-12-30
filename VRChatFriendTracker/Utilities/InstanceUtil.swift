import Foundation

enum LocationKind: Equatable, Sendable {
    case onlineWorld(worldID: String, instanceID: String?)
    case offline
    case privateRoom
    case traveling
    case local
    case unknown

    var isOnline: Bool {
        switch self {
        case .onlineWorld, .privateRoom, .traveling, .local: return true
        case .offline, .unknown: return false
        }
    }

    var worldID: String? {
        if case let .onlineWorld(worldID, _) = self { return worldID }
        return nil
    }

    var instanceID: String? {
        if case let .onlineWorld(_, instanceID) = self { return instanceID }
        return nil
    }
}

enum InstanceUtil {
    static func parseLocation(_ location: String?) -> LocationKind {
        guard let location, !location.isEmpty else { return .unknown }
        let lower = location.lowercased()
        if lower.hasPrefix("local") { return .local }
        switch location {
        case "offline", "offline:offline", "offline:": return .offline
        case "private", "private:private": return .privateRoom
        case "traveling", "traveling:traveling": return .traveling
        case "local", "local:local": return .local
        default:
            guard let colon = location.firstIndex(of: ":") else { return .unknown }
            let worldID = String(location[..<colon])
            guard !worldID.isEmpty else { return .unknown }
            let rest = String(location[location.index(after: colon)...])
            return .onlineWorld(worldID: worldID, instanceID: rest.isEmpty ? nil : rest)
        }
    }

    static func roomGroupKey(isOnline: Bool, worldID: String?, instanceID: String?) -> String? {
        guard isOnline, let worldID, !worldID.isEmpty else { return nil }
        return "room:\(worldID):\(instanceID ?? "")"
    }

    static func friendGroupKey(id: String, isOnline: Bool, worldID: String?, instanceID: String?) -> String {
        roomGroupKey(isOnline: isOnline, worldID: worldID, instanceID: instanceID) ?? "solo:\(id)"
    }

    private static let nonPublicTags = [
        "~private(", "~friends(", "~hidden(", "~group(", "~grouppublic(",
        "~invite(", "~inviteplus(", "~canrequestinvite",
    ]

    private static let legacyNonPublicPrefixes = [
        "private(", "friends(", "hidden(", "group(", "grouppublic(",
        "invite(", "inviteplus(", "canrequestinvite",
    ]

    static func isPrivateAccess(instanceID: String?) -> Bool {
        guard let instanceID, !instanceID.isEmpty else { return false }
        let id = instanceID.lowercased()
        if nonPublicTags.contains(where: { id.contains($0) }) { return true }
        return legacyNonPublicPrefixes.contains(where: { id.hasPrefix($0) })
    }

    static func instanceTypeLabel(_ instanceID: String?) -> String {
        guard let instanceID, !instanceID.isEmpty else { return "未知" }
        let id = instanceID.lowercased()
        let isPrivate = id.contains("~private(") || id.contains("~invite(") || id.contains("~inviteplus(")
            || id.hasPrefix("private(") || id.hasPrefix("invite(") || id.hasPrefix("inviteplus(")
        let asksToJoin = id.contains("~canrequestinvite") || id.hasPrefix("canrequestinvite")
        let isGroup = id.contains("~group(") || id.contains("~grouppublic(")
            || id.hasPrefix("group(") || id.hasPrefix("grouppublic(")
        if isPrivate && asksToJoin { return "私密+" }
        if isPrivate { return "私密" }
        if id.contains("~friends(") || id.hasPrefix("friends(") { return "好友" }
        if id.contains("~hidden(") || id.hasPrefix("hidden(") { return "好友+" }
        if isGroup {
            if id.contains("~groupaccesstype(public)") || id.contains("~grouppublic(") || id.hasPrefix("grouppublic(") {
                return "群组公开"
            }
            if id.contains("~groupaccesstype(plus)") { return "群组+" }
            return "群组"
        }
        if asksToJoin { return "可请求加入" }
        return "公开"
    }

    static func regionLabel(_ region: String?) -> String? {
        guard let region, !region.isEmpty else { return nil }
        switch region.lowercased() {
        case "us": return "美西"
        case "use": return "美东"
        case "eu": return "欧洲"
        case "jp": return "日本"
        case "kr": return "韩国"
        default: return region
        }
    }
}

