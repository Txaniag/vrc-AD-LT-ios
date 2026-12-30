import Foundation

struct UpdateInfo: Identifiable, Equatable, Sendable {
    var id: String { versionName }
    let versionName: String
    let versionCode: Int64?
    let notes: String?
    let downloadURL: URL?
    let pageURL: URL
}

enum UpdateCheckResult: Sendable {
    case newer(UpdateInfo)
    case upToDate
    case failed(String)
}

enum UpdateChecker {
    private static let ownerRepo = "qingyangdada/vrc-AD-LT"
    private static let manifestURL = URL(string: "https://raw.githubusercontent.com/\(ownerRepo)/main/update.json")!
    private static let releasesAPIURL = URL(string: "https://api.github.com/repos/\(ownerRepo)/releases/latest")!
    private static let fallbackURL = URL(string: "https://github.com/\(ownerRepo)/releases")!

    static func check(
        currentVersion: String = AppInfo.version,
        currentBuild: Int64 = AppInfo.build
    ) async -> UpdateCheckResult {
        let manifestResult = await fetchManifest()
        if let info = manifestResult {
            return isNewer(info, currentVersion: currentVersion, currentBuild: currentBuild)
                ? .newer(info)
                : .upToDate
        }
        let releaseResult = await fetchLatestRelease()
        if let info = releaseResult {
            return isNewer(info, currentVersion: currentVersion, currentBuild: currentBuild)
                ? .newer(info)
                : .upToDate
        }
        return .failed("无法连接 GitHub 更新服务")
    }

    static func compareVersionNames(_ left: String, _ right: String) -> Int {
        let leftParts = trimmedVersion(left).split(whereSeparator: { ".-+".contains($0) })
        let rightParts = trimmedVersion(right).split(whereSeparator: { ".-+".contains($0) })
        let count = max(leftParts.count, rightParts.count)
        for index in 0 ..< count {
            let leftValue = index < leftParts.count ? leadingInteger(leftParts[index]) : 0
            let rightValue = index < rightParts.count ? leadingInteger(rightParts[index]) : 0
            if leftValue != rightValue { return leftValue - rightValue }
        }
        return 0
    }

    static func isNewer(_ info: UpdateInfo, currentVersion: String, currentBuild: Int64) -> Bool {
        if let remoteCode = info.versionCode, remoteCode > 0, currentBuild > 0 {
            return remoteCode > currentBuild
        }
        return compareVersionNames(info.versionName, currentVersion) > 0
    }

    private static func fetchManifest() async -> UpdateInfo? {
        guard let data = await fetchData(manifestURL),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = (object["versionName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.isEmpty else {
            return nil
        }
        let code = (object["versionCode"] as? NSNumber)?.int64Value
        let pageURL = (object["pageUrl"] as? String).flatMap(URL.init(string:)) ?? fallbackURL
        let ipaURL = (object["ipaUrl"] as? String).flatMap(URL.init(string:))
        let notes = (object["notes"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return UpdateInfo(
            versionName: name.replacingOccurrences(of: "^[vV]", with: "", options: .regularExpression),
            versionCode: code,
            notes: notes?.isEmpty == true ? nil : notes,
            downloadURL: ipaURL,
            pageURL: pageURL
        )
    }

    private static func fetchLatestRelease() async -> UpdateInfo? {
        guard let data = await fetchData(releasesAPIURL),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = (object["tag_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !tag.isEmpty else {
            return nil
        }
        let pageURL = (object["html_url"] as? String).flatMap(URL.init(string:)) ?? fallbackURL
        var ipaURL: URL?
        if let assets = object["assets"] as? [[String: Any]] {
            for asset in assets {
                if let name = asset["name"] as? String, name.lowercased().hasSuffix(".ipa"),
                   let urlString = asset["browser_download_url"] as? String,
                   let url = URL(string: urlString) {
                    ipaURL = url
                    break
                }
            }
        }
        let notes = (object["body"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return UpdateInfo(
            versionName: tag.replacingOccurrences(of: "^[vV]", with: "", options: .regularExpression),
            versionCode: nil,
            notes: notes?.isEmpty == true ? nil : notes,
            downloadURL: ipaURL,
            pageURL: pageURL
        )
    }

    private static func fetchData(_ url: URL) async -> Data? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("VRCFD-iOS", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200 ..< 300).contains(http.statusCode) else {
            return nil
        }
        return data
    }

    private static func leadingInteger(_ value: Substring) -> Int {
        Int(value.prefix(while: \.isNumber)) ?? 0
    }

    private static func trimmedVersion(_ value: String) -> String {
        guard let first = value.first, first == "v" || first == "V" else { return value }
        return String(value.dropFirst())
    }
}
