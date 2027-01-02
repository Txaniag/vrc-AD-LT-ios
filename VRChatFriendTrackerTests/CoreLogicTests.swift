import XCTest
@testable import VRChatFriendTracker

final class CoreLogicTests: XCTestCase {
    func testTrustRankFromSystemTags() {
        XCTAssertEqual(TrustRank.from(tags: nil), .visitor)
        XCTAssertEqual(TrustRank.from(tags: ["system_trust_basic"]), .newUser)
        XCTAssertEqual(TrustRank.from(tags: ["system_trust_known"]), .user)
        XCTAssertEqual(TrustRank.from(tags: ["system_trust_trusted"]), .knownUser)
        XCTAssertEqual(TrustRank.from(tags: ["system_trust_veteran"]), .trustedUser)
        XCTAssertTrue(TrustRank.isTroll(tags: ["system_probable_troll"]))
        XCTAssertTrue(TrustRank.isModerator(tags: ["admin_moderator"], developerType: nil))
        XCTAssertTrue(TrustRank.isModerator(tags: [], developerType: "internal"))
        XCTAssertFalse(TrustRank.isModerator(tags: [], developerType: "none"))
    }

    func testLocationParsingAndInstanceLabels() {
        let world = InstanceUtil.parseLocation("wrld_123:12345~region(jp)")
        XCTAssertEqual(world, .onlineWorld(worldID: "wrld_123", instanceID: "12345~region(jp)"))
        XCTAssertTrue(world.isOnline)
        XCTAssertEqual(InstanceUtil.parseLocation("private"), .privateRoom)
        XCTAssertEqual(InstanceUtil.parseLocation("traveling"), .traveling)
        XCTAssertEqual(InstanceUtil.parseLocation("offline"), .offline)
        XCTAssertTrue(InstanceUtil.isPrivateAccess(instanceID: "12345~hidden(owner)"))
        XCTAssertFalse(InstanceUtil.isPrivateAccess(instanceID: "12345~region(us)"))
        XCTAssertEqual(InstanceUtil.instanceTypeLabel("12345~hidden(owner)"), "好友+")
        XCTAssertEqual(InstanceUtil.instanceTypeLabel("12345~friends(owner)"), "好友")
        XCTAssertEqual(InstanceUtil.instanceTypeLabel("12345~private(owner)~canRequestInvite"), "私密+")
        XCTAssertEqual(
            InstanceUtil.instanceTypeLabel("12345~group(grp)~groupAccessType(public)"),
            "群组公开"
        )
        XCTAssertEqual(InstanceUtil.regionLabel("jp"), "日本")
    }

    func testHistoryFormatting() {
        let worlds = [
            "wrld_a": World(
                id: "wrld_a",
                name: "世界 A",
                thumbnailURL: nil,
                imageURL: nil,
                authorName: nil,
                description: nil,
                capacity: nil,
                releaseStatus: nil,
                tags: [],
                updatedAt: Date()
            ),
            "wrld_b": World(
                id: "wrld_b",
                name: "世界 B",
                thumbnailURL: nil,
                imageURL: nil,
                authorName: nil,
                description: nil,
                capacity: nil,
                releaseStatus: nil,
                tags: [],
                updatedAt: Date()
            ),
        ]
        let event = HistoryEvent(
            id: 1,
            friendID: "usr_1",
            type: .room,
            oldValue: "wrld_a",
            newValue: "wrld_b",
            timestamp: Date()
        )
        XCTAssertEqual(HistoryFormatter.format(event, worlds: worlds), "「世界 A」→「世界 B」")

        let rank = HistoryEvent(
            id: 2,
            friendID: "usr_1",
            type: .rank,
            oldValue: TrustRank.visitor.rawValue,
            newValue: TrustRank.newUser.rawValue,
            timestamp: Date()
        )
        XCTAssertEqual(HistoryFormatter.format(rank, worlds: worlds), "Trust rank Visitor → New User")
    }

    func testFriendSorterPinsAndClustersRooms() {
        var pinned = Friend.empty(id: "pinned")
        pinned.displayName = "Pinned"
        pinned.pinned = true

        var alpha = Friend.empty(id: "alpha")
        alpha.displayName = "Alpha"
        alpha.isOnline = true
        alpha.status = StatusLight.active
        alpha.worldID = "wrld_a"
        alpha.instanceID = "123~region(us)"

        var beta = Friend.empty(id: "beta")
        beta.displayName = "Beta"
        beta.isOnline = true
        beta.status = StatusLight.joinMe
        beta.worldID = "wrld_a"
        beta.instanceID = "123~region(us)"

        var solo = Friend.empty(id: "solo")
        solo.displayName = "Solo"
        solo.isOnline = true
        solo.status = StatusLight.active
        solo.worldID = "wrld_b"
        solo.instanceID = "456~private(owner)"

        var offline = Friend.empty(id: "offline")
        offline.displayName = "Offline"
        offline.isOnline = false
        offline.lastActiveAt = Date(timeIntervalSince1970: 100)

        let sorted = FriendListSorter.sorted([offline, solo, beta, alpha, pinned])
        XCTAssertEqual(sorted.map(\.id), ["pinned", "beta", "alpha", "solo", "offline"])
    }

    func testUpdateVersionComparison() {
        XCTAssertGreaterThan(UpdateChecker.compareVersionNames("1.7.10", "1.7.9"), 0)
        XCTAssertEqual(UpdateChecker.compareVersionNames("v1.8.7", "1.8.7"), 0)
        XCTAssertLessThan(UpdateChecker.compareVersionNames("1.8.7", "1.9.0"), 0)
        let info = UpdateInfo(
            versionName: "1.9.0",
            versionCode: 130,
            notes: nil,
            downloadURL: nil,
            pageURL: URL(string: "https://example.com")!
        )
        XCTAssertTrue(UpdateChecker.isNewer(info, currentVersion: "1.8.7", currentBuild: 122))
    }

    func testMixedCamelAndSnakeJSONDecoding() throws {
        let json = """
        {
          "id": "usr_test",
          "displayName": "Tester",
          "bio": "hello",
          "bioLinks": ["https://example.com"],
          "currentAvatarThumbnailImageUrl": "https://example.com/avatar.png",
          "last_login": "2026-01-01T12:00:00.123Z",
          "last_activity": "2026-01-02T12:00:00Z",
          "last_platform": "standalonewindows",
          "location": "wrld_a:123~region(jp)",
          "status": "active",
          "statusDescription": "hi",
          "tags": ["system_trust_trusted"],
          "requiresTwoFactorAuth": []
        }
        """
        let user = try JSONDecoder().decode(UserDTO.self, from: Data(json.utf8))
        XCTAssertEqual(user.id, "usr_test")
        XCTAssertEqual(user.lastLogin, "2026-01-01T12:00:00.123Z")
        XCTAssertEqual(user.lastActivity, "2026-01-02T12:00:00Z")
        XCTAssertEqual(user.lastPlatform, "standalonewindows")
        XCTAssertEqual(user.bioLinks, ["https://example.com"])
        XCTAssertNotNil(TimeUtil.parseISO(user.lastLogin))
        XCTAssertNotNil(TimeUtil.parseISO(user.lastActivity))
    }

    func testTwoFactorChallengeWithoutUserFieldsStillDecodes() throws {
        let json = """
        {
          "requiresTwoFactorAuth": ["totp", "emailOtp", "otp"]
        }
        """
        let challenge = try JSONDecoder().decode(UserDTO.self, from: Data(json.utf8))
        XCTAssertEqual(challenge.id, "")
        XCTAssertEqual(challenge.displayName, "")
        XCTAssertEqual(challenge.requiresTwoFactorAuth, ["totp", "emailOtp", "otp"])
    }

    func testSettingsDecodeUsesDefaultsForMissingFields() throws {
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(settings.themeMode, .system)
        XCTAssertTrue(settings.friendCoverEnabled)
        XCTAssertTrue(settings.autoRefreshEnabled)
        XCTAssertFalse(settings.backgroundRefreshEnabled)
        XCTAssertTrue(settings.autoLoginEnabled)
    }

    func testAppTabOrderTitlesAndHitMapping() {
        XCTAssertEqual(AppTab.allCases.map(\.title), ["好友", "收藏", "模型", "拍立得", "我的"])
        XCTAssertEqual(AppTab.tab(atLocationX: -10, barWidth: 350), .friends)
        XCTAssertEqual(AppTab.tab(atLocationX: 35, barWidth: 350), .friends)
        XCTAssertEqual(AppTab.tab(atLocationX: 105, barWidth: 350), .favorites)
        XCTAssertEqual(AppTab.tab(atLocationX: 175, barWidth: 350), .avatars)
        XCTAssertEqual(AppTab.tab(atLocationX: 245, barWidth: 350), .prints)
        XCTAssertEqual(AppTab.tab(atLocationX: 340, barWidth: 350), .profile)
        XCTAssertEqual(AppTab.tab(atLocationX: 400, barWidth: 350), .profile)
        XCTAssertEqual(AppTab.tab(atLocationX: 50, barWidth: 0), .friends)
    }
}
