import Foundation

enum HTTPMethod: String {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case delete = "DELETE"
}

struct APIError: Error, LocalizedError, Sendable {
    let statusCode: Int
    let message: String
    let requiresTwoFactorAuth: [String]
    let bodyPreview: String

    var errorDescription: String? { message }
}

final class APIClient: @unchecked Sendable {
    static let supportedTwoFactorMethods = ["totp", "emailOtp", "otp"]
    static let userAgent = "VRCFD-iOS/\(AppInfo.version) (personal friend tracker)"

    private let tokenStore: TokenStore
    private let baseURL = URL(string: "https://api.vrchat.cloud/api/1/")!
    private let session: URLSession
    private let decoder = JSONDecoder()

    init(tokenStore: TokenStore) {
        self.tokenStore = tokenStore
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 60
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: configuration)
    }

    static func basicAuth(username: String, password: String) -> String {
        let raw = "\(formEncode(username)):\(formEncode(password))"
        return "Basic " + Data(raw.utf8).base64EncodedString()
    }

    func loginAttempt(username: String, password: String) async throws -> LoginAttemptResult {
        try await loginAttempt(basicAuth: Self.basicAuth(username: username, password: password))
    }

    func loginAttempt(basicAuth: String) async throws -> LoginAttemptResult {
        do {
            let data = try await perform(
                .get,
                path: "auth/user",
                basicAuth: basicAuth,
                isLoginAttempt: true
            )
            let user: UserDTO = try decode(UserDTO.self, from: data)
            let methods = (user.requiresTwoFactorAuth ?? []).filter {
                Self.supportedTwoFactorMethods.contains($0)
            }
            if !methods.isEmpty {
                return .needsTwoFactor(methods)
            }
            return .success(user)
        } catch let error as APIError {
            if error.statusCode == 401 {
                let methods = error.requiresTwoFactorAuth.filter {
                    Self.supportedTwoFactorMethods.contains($0)
                }
                if !methods.isEmpty {
                    return .needsTwoFactor(methods)
                }
            }
            throw error
        }
    }

    func verifyTwoFactor(method: String, code: String) async throws -> Verify2FAResult {
        let path: String
        switch method {
        case "otp": path = "auth/twofactorauth/otp/verify"
        case "emailOtp": path = "auth/twofactorauth/emailotp/verify"
        default: path = "auth/twofactorauth/totp/verify"
        }
        let body = try JSONEncoder().encode(["code": code])
        let data = try await perform(
            .post,
            path: path,
            body: body,
            contentType: "application/json",
            isVerifyTwoFA: true
        )
        if data.isEmpty {
            return Verify2FAResult(verified: true, enabled: nil)
        }
        return try decode(Verify2FAResult.self, from: data)
    }

    func getCurrentUser() async throws -> UserDTO {
        let data = try await perform(.get, path: "auth/user")
        return try decode(UserDTO.self, from: data)
    }

    func logout() async throws {
        _ = try await perform(.post, path: "logout")
    }

    func getFriends(offline: Bool, offset: Int, limit: Int = 100) async throws -> [LimitedUserDTO] {
        let data = try await perform(
            .get,
            path: "auth/user/friends",
            query: [
                URLQueryItem(name: "offline", value: offline ? "true" : "false"),
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "number", value: String(limit)),
            ]
        )
        return try decode([LimitedUserDTO].self, from: data)
    }

    func getUser(id: String) async throws -> UserDTO {
        let data = try await perform(.get, path: "users/\(id)")
        return try decode(UserDTO.self, from: data)
    }

    func getProfile(id: String, asSelf: Bool? = nil) async throws -> PublicProfileDTO {
        var query: [URLQueryItem] = []
        if let asSelf {
            query.append(URLQueryItem(name: "asSelf", value: asSelf ? "true" : "false"))
        }
        let data = try await perform(.get, path: "profile/\(id)", query: query)
        return try decode(PublicProfileDTO.self, from: data)
    }

    func updateUser(id: String, body: UpdateUserBody) async throws -> UserDTO {
        let data = try await perform(
            .put,
            path: "users/\(id)",
            body: try JSONEncoder().encode(body)
        )
        return try decode(UserDTO.self, from: data)
    }

    func updateProfile(id: String, body: UpdateProfileBody) async throws -> PublicProfileDTO {
        let data = try await perform(
            .put,
            path: "profile/\(id)",
            body: try JSONEncoder().encode(body)
        )
        return try decode(PublicProfileDTO.self, from: data)
    }

    func getUserNotes(offset: Int, number: Int = 100) async throws -> [UserNoteDTO] {
        let data = try await perform(
            .get,
            path: "userNotes",
            query: [
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "number", value: String(number)),
                URLQueryItem(name: "n", value: String(number)),
            ]
        )
        return try decode([UserNoteDTO].self, from: data)
    }

    func getMutualFriends(userID: String, offset: Int, limit: Int = 100) async throws -> [LimitedUserDTO] {
        let data = try await perform(
            .get,
            path: "users/\(userID)/mutuals/friends",
            query: [
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "n", value: String(limit)),
            ]
        )
        return try decode([LimitedUserDTO].self, from: data)
    }

    func getWorld(id: String) async throws -> WorldDTO {
        let data = try await perform(.get, path: "worlds/\(id)")
        return try decode(WorldDTO.self, from: data)
    }

    func getInstance(id: String) async throws -> InstanceDTO {
        let data = try await perform(.get, path: "instances/\(id)")
        return try decode(InstanceDTO.self, from: data)
    }

    func getOwnAvatars(offset: Int, limit: Int = 100) async throws -> [AvatarDTO] {
        let data = try await perform(
            .get,
            path: "avatars",
            query: [
                URLQueryItem(name: "user", value: "me"),
                URLQueryItem(name: "releaseStatus", value: "all"),
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "n", value: String(limit)),
            ]
        )
        return try decode([AvatarDTO].self, from: data)
    }

    func updateAvatar(id: String, name: String) async throws -> AvatarDTO {
        let data = try await perform(
            .put,
            path: "avatars/\(id)",
            body: try JSONEncoder().encode(UpdateAvatarBody(name: name))
        )
        return try decode(AvatarDTO.self, from: data)
    }

    func getFavorites(type: String, offset: Int, limit: Int = 100) async throws -> [FavoriteDTO] {
        let data = try await perform(
            .get,
            path: "favorites",
            query: [
                URLQueryItem(name: "type", value: type),
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "n", value: String(limit)),
            ]
        )
        return try decode([FavoriteDTO].self, from: data)
    }

    func getFavoriteGroups(type: String) async throws -> [String: FavoriteGroupDTO] {
        let data = try await perform(
            .get,
            path: "favorite/groups",
            query: [URLQueryItem(name: "type", value: type)]
        )
        return try decode([String: FavoriteGroupDTO].self, from: data)
    }

    func getUserPrints(
        userID: String,
        offset: Int,
        limit: Int = 100,
        useN: Bool
    ) async throws -> [PrintDTO] {
        let data = try await perform(
            .get,
            path: "prints/user/\(userID)",
            query: [
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: useN ? "n" : "number", value: String(limit)),
            ]
        )
        return try decode([PrintDTO].self, from: data)
    }

    func uploadPrint(imageData: Data, mimeType: String, fileExtension: String) async throws -> PrintDTO {
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        appendField(name: "timestamp", value: ISO8601DateFormatter().string(from: Date()), to: &body, boundary: boundary)
        body.appendUTF8("--\(boundary)\r\n")
        body.appendUTF8("Content-Disposition: form-data; name=\"image\"; filename=\"print.\(fileExtension)\"\r\n")
        body.appendUTF8("Content-Type: \(mimeType)\r\n\r\n")
        body.append(imageData)
        body.appendUTF8("\r\n--\(boundary)--\r\n")

        let data = try await perform(
            .post,
            path: "prints",
            body: body,
            contentType: "multipart/form-data; boundary=\(boundary)"
        )
        return try decode(PrintDTO.self, from: data)
    }

    func deletePrint(id: String) async throws {
        _ = try await perform(.delete, path: "prints/\(id)")
    }

    func fetchImage(urlString: String, requiresAuth: Bool) async throws -> Data {
        guard let url = URL(string: urlString), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            throw APIError(statusCode: -1, message: "图片地址无效", requiresTwoFactorAuth: [], bodyPreview: "")
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1",
            forHTTPHeaderField: "User-Agent"
        )
        if requiresAuth, let host = url.host?.lowercased(),
           host == "vrchat.cloud" || host.hasSuffix(".vrchat.cloud") {
            let tokens = tokenStore.requestTokens()
            var cookies: [String] = []
            if let auth = tokens.authToken, !auth.isEmpty { cookies.append("auth=\(auth)") }
            if let twoFactor = tokens.twoFactorToken, !twoFactor.isEmpty {
                cookies.append("twoFactorAuth=\(twoFactor)")
            }
            if !cookies.isEmpty {
                request.setValue(cookies.joined(separator: "; "), forHTTPHeaderField: "Cookie")
            }
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200 ..< 300).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw APIError(statusCode: code, message: "图片下载失败 (HTTP \(code))", requiresTwoFactorAuth: [], bodyPreview: "")
        }
        return data
    }

    private func perform(
        _ method: HTTPMethod,
        path: String,
        query: [URLQueryItem] = [],
        body: Data? = nil,
        contentType: String = "application/json",
        basicAuth: String? = nil,
        isLoginAttempt: Bool = false,
        isVerifyTwoFA: Bool = false
    ) async throws -> Data {
        let url = try makeURL(path: path, query: query)
        let tokens = tokenStore.requestTokens()
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let basicAuth {
            request.setValue(basicAuth, forHTTPHeaderField: "Authorization")
        }

        let authForCookie = (isLoginAttempt || isVerifyTwoFA) ? tokens.pendingAuthToken : tokens.authToken
        var cookies: [String] = []
        if let authForCookie, !authForCookie.isEmpty { cookies.append("auth=\(authForCookie)") }
        if let twoFactor = tokens.twoFactorToken, !twoFactor.isEmpty {
            cookies.append("twoFactorAuth=\(twoFactor)")
        }
        if !cookies.isEmpty {
            request.setValue(cookies.joined(separator: "; "), forHTTPHeaderField: "Cookie")
        }
        if let body {
            request.httpBody = body
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }

        let result: (Data, URLResponse)
        do {
            result = try await session.data(for: request)
        } catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled {
                throw CancellationError()
            }
            throw APIError(
                statusCode: -1,
                message: "网络错误：\(error.localizedDescription)",
                requiresTwoFactorAuth: [],
                bodyPreview: ""
            )
        }
        let data = result.0
        let response = result.1
        guard let http = response as? HTTPURLResponse else {
            throw APIError(statusCode: -1, message: "网络响应无效", requiresTwoFactorAuth: [], bodyPreview: "")
        }

        let setCookies = Self.setCookieHeaders(from: http)
        let challenge = (isLoginAttempt && (http.statusCode == 401 || Self.bodyRequiresTwoFactor(data)))
            || (isVerifyTwoFA && tokens.pendingAuthToken != nil)
        tokenStore.capture(
            setCookieHeaders: setCookies,
            isLoginAttempt: isLoginAttempt,
            isVerifyTwoFA: isVerifyTwoFA,
            isChallenge: challenge
        )

        guard (200 ..< 300).contains(http.statusCode) else {
            throw Self.parseError(data: data, statusCode: http.statusCode)
        }
        return data
    }

    private func makeURL(path: String, query: [URLQueryItem]) throws -> URL {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#%")
        let encodedPath = path.split(separator: "/", omittingEmptySubsequences: false).map { segment in
            String(segment).addingPercentEncoding(withAllowedCharacters: allowed) ?? String(segment)
        }.joined(separator: "/")
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw APIError(statusCode: -1, message: "API 地址无效", requiresTwoFactorAuth: [], bodyPreview: "")
        }
        components.percentEncodedPath = "/api/1/" + encodedPath
        if !query.isEmpty {
            components.queryItems = query
        }
        guard let url = components.url else {
            throw APIError(statusCode: -1, message: "请求地址无效", requiresTwoFactorAuth: [], bodyPreview: "")
        }
        return url
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw APIError(
                statusCode: -2,
                message: "响应解析失败：\(error.localizedDescription)",
                requiresTwoFactorAuth: [],
                bodyPreview: String(data: data.prefix(300), encoding: .utf8) ?? ""
            )
        }
    }

    private static func setCookieHeaders(from response: HTTPURLResponse) -> [String] {
        var raw: [String] = []
        for (key, value) in response.allHeaderFields {
            guard String(describing: key).lowercased() == "set-cookie" else { continue }
            if let values = value as? [String] {
                raw.append(contentsOf: values)
            } else {
                raw.append(String(describing: value))
            }
        }
        guard !raw.isEmpty else { return [] }
        let joined = raw.joined(separator: ",")
        guard let regex = try? NSRegularExpression(pattern: ",(?=\\s*[A-Za-z0-9_\\-]+=)") else {
            return [joined]
        }
        let ns = joined as NSString
        let matches = regex.matches(in: joined, range: NSRange(location: 0, length: ns.length))
        if matches.isEmpty { return [joined] }
        var result: [String] = []
        var start = 0
        for match in matches {
            if match.range.location > start {
                result.append(ns.substring(with: NSRange(location: start, length: match.range.location - start)))
            }
            start = match.range.location + match.range.length
        }
        if start < ns.length {
            result.append(ns.substring(from: start))
        }
        return result
    }

    private static func bodyRequiresTwoFactor(_ data: Data) -> Bool {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        return methods(in: object).contains(where: { supportedTwoFactorMethods.contains($0) })
            || ((object["error"] as? [String: Any]).map {
                methods(in: $0).contains(where: { supportedTwoFactorMethods.contains($0) })
            } ?? false)
    }

    private static func parseError(data: Data, statusCode: Int) -> APIError {
        let preview = String(data: data.prefix(500), encoding: .utf8)?
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ") ?? ""
        var message = "请求失败 (HTTP \(statusCode))"
        var twoFactorMethods: [String] = []
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let nested = object["error"] as? [String: Any] {
                if let text = nested["message"] as? String, !text.isEmpty { message = text }
                twoFactorMethods = methods(in: nested)
            }
            if let text = object["message"] as? String, !text.isEmpty {
                message = text
            }
            if twoFactorMethods.isEmpty {
                twoFactorMethods = methods(in: object)
            }
        }
        if statusCode == 429 { message = "请求过于频繁，请稍后再试" }
        return APIError(
            statusCode: statusCode,
            message: message,
            requiresTwoFactorAuth: twoFactorMethods,
            bodyPreview: String(preview.prefix(300))
        )
    }

    private static func methods(in object: [String: Any]) -> [String] {
        (object["requiresTwoFactorAuth"] as? [String]) ?? []
    }

    private static func formEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._*")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private func appendField(name: String, value: String, to body: inout Data, boundary: String) {
        body.appendUTF8("--\(boundary)\r\n")
        body.appendUTF8("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n")
        body.appendUTF8(value)
        body.appendUTF8("\r\n")
    }
}

private extension Data {
    mutating func appendUTF8(_ string: String) {
        append(Data(string.utf8))
    }
}
