import Foundation

enum FriendListSorter {
    static func sorted(_ friends: [Friend]) -> [Friend] {
        let roomCounts = roomCountsOf(friends)
        let groupPriorities = groupPrioritiesOf(friends)
        return friends.sorted { left, right in
            if left.pinned != right.pinned { return left.pinned }
            let leftCategory = listCategory(left)
            let rightCategory = listCategory(right)
            let leftInRoom = leftCategory <= 1
            let rightInRoom = rightCategory <= 1

            if leftInRoom != rightInRoom { return leftInRoom }
            if leftInRoom {
                let leftCount = roomCounts[roomKey(left)] ?? 0
                let rightCount = roomCounts[roomKey(right)] ?? 0
                if leftCount != rightCount { return leftCount > rightCount }
                if leftCategory != rightCategory { return leftCategory < rightCategory }

                let leftGroupKey = friendGroupKey(left)
                let rightGroupKey = friendGroupKey(right)
                let leftPriority = groupPriorities[leftGroupKey] ?? 90
                let rightPriority = groupPriorities[rightGroupKey] ?? 90
                if leftPriority != rightPriority { return leftPriority < rightPriority }

                let leftWorld = left.worldID ?? ""
                let rightWorld = right.worldID ?? ""
                if leftWorld != rightWorld { return leftWorld < rightWorld }

                let leftInstance = left.instanceID ?? ""
                let rightInstance = right.instanceID ?? ""
                if leftInstance != rightInstance { return leftInstance < rightInstance }

                let leftStatus = StatusLight.priority(status: left.status, isOnline: left.isOnline)
                let rightStatus = StatusLight.priority(status: right.status, isOnline: right.isOnline)
                if leftStatus != rightStatus { return leftStatus < rightStatus }
                return left.displayName.localizedCaseInsensitiveCompare(right.displayName) == .orderedAscending
            }

            if leftCategory != rightCategory { return leftCategory < rightCategory }
            if leftCategory == 3 {
                let leftActive = offlineLastActiveAt(left)
                let rightActive = offlineLastActiveAt(right)
                if leftActive != rightActive { return leftActive > rightActive }
                return left.displayName.localizedCaseInsensitiveCompare(right.displayName) == .orderedAscending
            }

            let leftStatus = StatusLight.priority(status: left.status, isOnline: left.isOnline)
            let rightStatus = StatusLight.priority(status: right.status, isOnline: right.isOnline)
            if leftStatus != rightStatus { return leftStatus < rightStatus }
            return left.displayName.localizedCaseInsensitiveCompare(right.displayName) == .orderedAscending
        }
    }

    static func roomCounts(of friends: [Friend]) -> [String: Int] {
        roomCountsOf(friends)
    }

    static func groupKey(_ friend: Friend) -> String {
        InstanceUtil.friendGroupKey(
            id: friend.id,
            isOnline: friend.isOnline,
            worldID: friend.worldID,
            instanceID: friend.instanceID
        )
    }

    static func roomKey(_ friend: Friend) -> String {
        InstanceUtil.roomGroupKey(
            isOnline: friend.isOnline,
            worldID: friend.worldID,
            instanceID: friend.instanceID
        ) ?? ""
    }

    private static func roomCountsOf(_ friends: [Friend]) -> [String: Int] {
        var counts: [String: Int] = [:]
        for friend in friends {
            let key = roomKey(friend)
            guard !key.isEmpty else { continue }
            counts[key, default: 0] += 1
        }
        return counts
    }

    private static func groupPrioritiesOf(_ friends: [Friend]) -> [String: Int] {
        var priorities: [String: Int] = [:]
        for friend in friends {
            let key = groupKey(friend)
            let priority = StatusLight.priority(status: friend.status, isOnline: friend.isOnline)
            priorities[key] = min(priorities[key] ?? 90, priority)
        }
        return priorities
    }

    private static func friendGroupKey(_ friend: Friend) -> String {
        groupKey(friend)
    }

    private static func listCategory(_ friend: Friend) -> Int {
        if !friend.isOnline { return 3 }
        guard let worldID = friend.worldID, !worldID.isEmpty else { return 2 }
        _ = worldID
        return InstanceUtil.isPrivateAccess(instanceID: friend.instanceID) ? 1 : 0
    }

    private static func offlineLastActiveAt(_ friend: Friend) -> Date {
        TimeUtil.parseISO(friend.lastActivity)
            ?? TimeUtil.parseISO(friend.lastLogin)
            ?? friend.lastActiveAt
            ?? .distantPast
    }
}

