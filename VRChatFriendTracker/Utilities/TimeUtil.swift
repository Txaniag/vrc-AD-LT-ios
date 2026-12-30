import Foundation

enum TimeUtil {
    private static let fractionalISO: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let plainISO: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let fallbackISO: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter
    }()

    static func parseISO(_ iso: String?) -> Date? {
        guard let iso, !iso.isEmpty else { return nil }
        if let date = fractionalISO.date(from: iso) { return date }
        if let date = plainISO.date(from: iso) { return date }
        let noFraction = iso.split(separator: ".", maxSplits: 1).first.map(String.init) ?? iso
        let noZone = noFraction.hasSuffix("Z") ? String(noFraction.dropLast()) : noFraction
        return fallbackISO.date(from: noZone)
    }

    static func formatClock(_ date: Date?, now: Date = Date()) -> String {
        guard let date else { return "—" }
        let formatter = DateFormatter()
        if abs(now.timeIntervalSince(date)) < 24 * 3600 {
            formatter.dateFormat = "HH:mm"
        } else {
            formatter.dateFormat = "MM-dd HH:mm"
        }
        return formatter.string(from: date)
    }

    static func formatFull(_ date: Date?) -> String {
        guard let date else { return "—" }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    static func relative(_ date: Date?, now: Date = Date()) -> String {
        guard let date else { return "—" }
        let seconds = max(0, now.timeIntervalSince(date))
        let minutes = Int(seconds / 60)
        if minutes < 1 { return "刚刚" }
        if minutes < 60 { return "\(minutes)分钟前" }
        if minutes < 1440 { return "\(minutes / 60)小时前" }
        return "\(minutes / 1440)天前"
    }
}

