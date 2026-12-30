import Foundation

enum AppInfo {
    static let version: String = {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.8.7"
    }()

    static let build: Int64 = {
        if let text = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
           let value = Int64(text) {
            return value
        }
        if let value = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? NSNumber {
            return value.int64Value
        }
        return 122
    }()

    static let displayVersion = "\(version) (\(build))"
    static let upstreamURL = URL(string: "https://github.com/qingyangdada/vrc-AD-LT")!
    static let upstreamReleasesURL = URL(string: "https://github.com/qingyangdada/vrc-AD-LT/releases")!
}

