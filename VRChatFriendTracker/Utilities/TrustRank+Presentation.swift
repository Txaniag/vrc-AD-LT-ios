import SwiftUI

extension ThemeMode {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

extension TrustRank {
    func color(for colorScheme: ColorScheme) -> Color {
        let isDark = colorScheme == .dark
        switch self {
        case .visitor:
            return isDark ? .white : Color(red: 0.37, green: 0.39, blue: 0.41)
        case .newUser:
            return isDark ? Color(red: 0.39, green: 0.71, blue: 0.96) : Color(red: 0.10, green: 0.46, blue: 0.82)
        case .user:
            return isDark ? Color(red: 0.40, green: 0.73, blue: 0.42) : Color(red: 0.18, green: 0.49, blue: 0.20)
        case .knownUser:
            return isDark ? Color(red: 1.00, green: 0.84, blue: 0.31) : Color(red: 0.98, green: 0.66, blue: 0.15)
        case .trustedUser:
            return isDark ? Color(red: 0.81, green: 0.58, blue: 0.85) : Color(red: 0.48, green: 0.12, blue: 0.64)
        }
    }
}

extension StatusLight {
    static func color(status: String?, isOnline: Bool) -> Color {
        guard isOnline else { return Color(uiColor: .systemGray) }
        switch status {
        case joinMe: return Color(red: 0.20, green: 0.60, blue: 0.86)
        case askMe: return Color(red: 0.95, green: 0.77, blue: 0.06)
        case busy: return Color(red: 0.91, green: 0.30, blue: 0.24)
        default: return Color(red: 0.18, green: 0.80, blue: 0.44)
        }
    }
}
