import Foundation

struct PresenceFetch: Sendable {
    let online: [LimitedUserDTO]
    let offline: [LimitedUserDTO]?
}

struct ProfileFetchOutcome: Sendable {
    let id: String
    let user: UserDTO?
    let profile: PublicProfileDTO?
    let gone: Bool
    let errorMessage: String?
    let fatalError: APIError?
}

struct WorldFetchOutcome: Sendable {
    let id: String
    let world: WorldDTO?
    let notFound: Bool
    let errorMessage: String?
    let fatalError: APIError?
}

struct NotesFetchResult: Sendable {
    let notes: [UserNoteDTO]?
    let message: String?
}

final class SyncEngine: @unchecked Sendable {
    private let api: APIClient
    private let detailConcurrency = 3

    init(api: APIClient) {
        self.api = api
    }

    func fetchPresence(fullList: Bool) async throws -> PresenceFetch {
        if fullList {
            async let onlineTask = fetchAllFriends(offline: false)
            async let offlineTask = fetchAllFriends(offline: true)
            return PresenceFetch(online: try await onlineTask, offline: try await offlineTask)
        }
        return PresenceFetch(online: try await fetchAllFriends(offline: false), offline: nil)
    }

    func fetchAllFriends(offline: Bool) async throws -> [LimitedUserDTO] {
        var all: [LimitedUserDTO] = []
        var seen = Set<String>()
        var offset = 0
        while offset < 1000 {
            let page = try await api.getFriends(offline: offline, offset: offset, limit: 100)
            for item in page where seen.insert(item.id).inserted {
                all.append(item)
            }
            if page.count < 100 { break }
            offset += page.count
        }
        return all
    }

    func fetchNotes() async -> NotesFetchResult {
        var all: [UserNoteDTO] = []
        var offset = 0
        do {
            while offset < 1000 {
                let page = try await api.getUserNotes(offset: offset, number: 100)
                all.append(contentsOf: page)
                if page.count < 100 { break }
                offset += page.count
            }
            return NotesFetchResult(notes: all, message: nil)
        } catch let error as APIError {
            return NotesFetchResult(notes: nil, message: "HTTP \(error.statusCode) \(error.bodyPreview)")
        } catch {
            return NotesFetchResult(notes: nil, message: error.localizedDescription)
        }
    }

    func fetchWorlds(ids: [String]) async -> ([WorldFetchOutcome], APIError?) {
        let results = await boundedMap(ids) { [api] id in
            do {
                let world = try await api.getWorld(id: id)
                return WorldFetchOutcome(id: id, world: world, notFound: false, errorMessage: nil, fatalError: nil)
            } catch let error as APIError {
                if error.statusCode == 401 || error.statusCode == 429 {
                    return WorldFetchOutcome(id: id, world: nil, notFound: false, errorMessage: nil, fatalError: error)
                }
                if error.statusCode == 404 {
                    return WorldFetchOutcome(id: id, world: nil, notFound: true, errorMessage: nil, fatalError: nil)
                }
                return WorldFetchOutcome(id: id, world: nil, notFound: false, errorMessage: error.localizedDescription, fatalError: nil)
            } catch {
                return WorldFetchOutcome(id: id, world: nil, notFound: false, errorMessage: error.localizedDescription, fatalError: nil)
            }
        }
        return (results, results.compactMap(\.fatalError).first)
    }

    func fetchProfiles(ids: [String]) async -> ([ProfileFetchOutcome], APIError?) {
        let results = await boundedMap(ids) { [api] id in
            await Self.fetchProfile(id: id, api: api)
        }
        return (results, results.compactMap(\.fatalError).first)
    }

    static func fetchProfile(id: String, api: APIClient) async -> ProfileFetchOutcome {
        var user: UserDTO?
        var profile: PublicProfileDTO?
        var errors: [String] = []
        var gone = false
        var fatal: APIError?

        do {
            user = try await api.getUser(id: id)
        } catch let error as APIError {
            if error.statusCode == 404 {
                gone = true
            } else if error.statusCode == 401 || error.statusCode == 429 {
                fatal = error
            } else {
                errors.append(error.localizedDescription)
            }
        } catch {
            errors.append(error.localizedDescription)
        }

        if !gone && fatal == nil {
            do {
                profile = try await api.getProfile(id: id)
            } catch let error as APIError {
                if error.statusCode == 401 || error.statusCode == 429 {
                    fatal = error
                } else if error.statusCode != 404 {
                    errors.append(error.localizedDescription)
                }
            } catch {
                errors.append(error.localizedDescription)
            }
        }

        return ProfileFetchOutcome(
            id: id,
            user: user,
            profile: profile,
            gone: gone,
            errorMessage: errors.isEmpty ? nil : errors.joined(separator: "；"),
            fatalError: fatal
        )
    }

    private func boundedMap<T: Sendable>(
        _ ids: [String],
        operation: @escaping @Sendable (String) async -> T
    ) async -> [T] {
        var results: [T] = []
        var index = 0
        while index < ids.count {
            let end = min(index + detailConcurrency, ids.count)
            let batch = Array(ids[index..<end])
            await withTaskGroup(of: T.self) { group in
                for id in batch {
                    group.addTask { await operation(id) }
                }
                for await value in group {
                    results.append(value)
                }
            }
            index = end
        }
        return results
    }
}

