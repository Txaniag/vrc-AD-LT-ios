import Foundation

enum HistoryFormatter {
    static func format(_ event: HistoryEvent, worlds: [String: World]) -> String {
        let old = readableValue(type: event.type, value: event.oldValue, worlds: worlds)
        let new = readableValue(type: event.type, value: event.newValue, worlds: worlds)
        switch event.type {
        case .bio:
            return "简介已更新"
        case .rank:
            return old.isEmpty ? "Trust rank → \(new)" : "Trust rank \(old) → \(new)"
        case .status:
            return new == "在线" ? "上线了" : "下线了"
        case .room:
            if old.isEmpty && new.isEmpty { return "位置变更" }
            if old.isEmpty { return "进入「\(new)」" }
            if new.isEmpty { return "离开「\(old)」" }
            return "「\(old)」→「\(new)」"
        }
    }

    static func notificationBody(_ event: HistoryEvent, worlds: [String: World]) -> String? {
        switch event.type {
        case .status:
            return event.newValue == "在线" ? "上线了" : "下线了"
        case .room:
            let old = readableValue(type: .room, value: event.oldValue, worlds: worlds)
            let new = readableValue(type: .room, value: event.newValue, worlds: worlds)
            if old.isEmpty && new.isEmpty { return nil }
            if old.isEmpty { return "位置变化：进入「\(new)」" }
            if new.isEmpty { return "位置变化：离开「\(old)」" }
            return "位置变化：「\(old)」→「\(new)」"
        default:
            return nil
        }
    }

    static func readableValue(type: HistoryType, value: String?, worlds: [String: World]) -> String {
        guard let value, !value.isEmpty else { return "" }
        switch type {
        case .rank:
            return TrustRank(rawValue: value)?.title ?? value
        case .room:
            return worlds[value]?.name ?? value
        default:
            return value
        }
    }
}

