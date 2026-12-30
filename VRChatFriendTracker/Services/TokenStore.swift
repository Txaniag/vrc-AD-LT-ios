import Foundation

struct RequestTokens: Sendable {
    let authToken: String?
    let pendingAuthToken: String?
    let twoFactorToken: String?
}

final class TokenStore: @unchecked Sendable {
    private enum Keys {
        static let authToken = "vrc.authToken"
        static let pendingAuthToken = "vrc.pendingAuthToken"
        static let twoFactorToken = "vrc.twoFactorToken"
        static let username = "vrc.username"
        static let savedPassword = "vrc.savedPassword"
    }

    private let keychain: KeychainStore
    private let lock = NSLock()
    private var _authToken: String?
    private var _pendingAuthToken: String?
    private var _twoFactorToken: String?
    private var _username: String?
    private var _savedPassword: String?

    init(keychain: KeychainStore = KeychainStore()) {
        self.keychain = keychain
        _authToken = keychain.get(Keys.authToken)
        _pendingAuthToken = keychain.get(Keys.pendingAuthToken)
        _twoFactorToken = keychain.get(Keys.twoFactorToken)
        _username = keychain.get(Keys.username)
        _savedPassword = keychain.get(Keys.savedPassword)
    }

    var authToken: String? {
        get { locked { _authToken } }
        set { locked { _authToken = newValue; keychain.set(newValue, for: Keys.authToken) } }
    }

    var pendingAuthToken: String? {
        get { locked { _pendingAuthToken } }
        set { locked { _pendingAuthToken = newValue; keychain.set(newValue, for: Keys.pendingAuthToken) } }
    }

    var twoFactorToken: String? {
        get { locked { _twoFactorToken } }
        set { locked { _twoFactorToken = newValue; keychain.set(newValue, for: Keys.twoFactorToken) } }
    }

    var username: String? {
        get { locked { _username } }
        set {
            let trimmed = newValue?.trimmingCharacters(in: .whitespacesAndNewlines)
            locked {
                _username = (trimmed?.isEmpty ?? true) ? nil : trimmed
                keychain.set(_username, for: Keys.username)
            }
        }
    }

    var savedPassword: String? {
        get { locked { _savedPassword } }
        set { locked { _savedPassword = newValue; keychain.set(newValue, for: Keys.savedPassword) } }
    }

    func requestTokens() -> RequestTokens {
        locked {
            RequestTokens(
                authToken: _authToken,
                pendingAuthToken: _pendingAuthToken,
                twoFactorToken: _twoFactorToken
            )
        }
    }

    func prepareForLogin() {
        locked {
            _pendingAuthToken = nil
            _authToken = nil
            keychain.set(nil, for: Keys.pendingAuthToken)
            keychain.set(nil, for: Keys.authToken)
        }
    }

    func capture(
        setCookieHeaders: [String],
        isLoginAttempt: Bool,
        isVerifyTwoFA: Bool,
        isChallenge: Bool
    ) {
        locked {
            for header in setCookieHeaders {
                let first = header.split(separator: ";", maxSplits: 1, omittingEmptySubsequences: true).first.map(String.init) ?? header
                let parts = first.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                guard parts.count == 2 else { continue }
                let name = parts[0].trimmingCharacters(in: .whitespaces)
                let value = parts[1].trimmingCharacters(in: .whitespaces)
                guard !value.isEmpty else { continue }

                switch name {
                case "auth":
                    if isChallenge {
                        _pendingAuthToken = value
                        keychain.set(value, for: Keys.pendingAuthToken)
                    } else {
                        _authToken = value
                        keychain.set(value, for: Keys.authToken)
                        if isLoginAttempt {
                            _pendingAuthToken = nil
                            keychain.set(nil, for: Keys.pendingAuthToken)
                        }
                    }
                case "twoFactorAuth":
                    _twoFactorToken = value
                    keychain.set(value, for: Keys.twoFactorToken)
                default:
                    break
                }
            }

            if isVerifyTwoFA && _pendingAuthToken == nil && _authToken != nil && isChallenge {
                _pendingAuthToken = _authToken
                keychain.set(_authToken, for: Keys.pendingAuthToken)
                _authToken = nil
                keychain.set(nil, for: Keys.authToken)
            }
        }
    }

    func promotePendingAuth() {
        locked {
            guard let pending = _pendingAuthToken, !pending.isEmpty else { return }
            _authToken = pending
            keychain.set(pending, for: Keys.authToken)
            _pendingAuthToken = nil
            keychain.set(nil, for: Keys.pendingAuthToken)
        }
    }

    func saveCredentials(username: String, password: String) {
        self.username = username
        savedPassword = password
    }

    func clearSavedCredentials() {
        locked {
            _savedPassword = nil
            keychain.set(nil, for: Keys.savedPassword)
        }
    }

    func clearAuthSession(keepTwoFactor: Bool) {
        locked {
            _authToken = nil
            _pendingAuthToken = nil
            keychain.set(nil, for: Keys.authToken)
            keychain.set(nil, for: Keys.pendingAuthToken)
            if !keepTwoFactor {
                _twoFactorToken = nil
                keychain.set(nil, for: Keys.twoFactorToken)
            }
        }
    }

    func clearAll() {
        locked {
            _authToken = nil
            _pendingAuthToken = nil
            _twoFactorToken = nil
            _username = nil
            _savedPassword = nil
            for key in [
                Keys.authToken, Keys.pendingAuthToken, Keys.twoFactorToken,
                Keys.username, Keys.savedPassword,
            ] {
                keychain.set(nil, for: key)
            }
        }
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}
