import Foundation
import Testing
@testable import HeadroomCore

@Suite("Reset credits")
struct ResetCreditsTests {
    let now: TimeInterval = 1_796_410_800

    @Test("Parses available Codex reset credits from the app-server reply, soonest expiry first")
    func codexAppServerReply() throws {
        let line = """
        {"id":2,"result":{"rateLimits":{"primary":{"usedPercent":3,"windowDurationMins":10080}},\
        "rateLimitResetCredits":{"availableCount":2,"credits":[\
        {"id":"a","resetType":"codexRateLimits","status":"available","grantedAt":1,"expiresAt":\(Int(now) + 900_000)},\
        {"id":"b","resetType":"codexRateLimits","status":"redeemed","grantedAt":1,"expiresAt":\(Int(now) + 100)},\
        {"id":"c","resetType":"codexRateLimits","status":"available","grantedAt":1,"expiresAt":\(Int(now) - 60)},\
        {"id":"d","resetType":"codexRateLimits","status":"available","grantedAt":1,"expiresAt":\(Int(now) + 3_600)}]}}}
        """
        let resets = try #require(ResetCreditParsers.parseCodexAppServerReply(line, now: now))
        #expect(resets == [now + 3_600, now + 900_000])
    }

    @Test("Falls back to Codex availableCount when credit details are left out")
    func codexCountOnly() throws {
        let line = #"{"id":2,"result":{"rateLimitResetCredits":{"availableCount":2}}}"#
        let resets = try #require(ResetCreditParsers.parseCodexAppServerReply(line, now: now))
        #expect(resets == [nil, nil])
    }

    @Test("Returns nil for Codex replies without a reset-credit block")
    func codexMissingBlock() {
        let line = #"{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":3}}}}"#
        #expect(ResetCreditParsers.parseCodexAppServerReply(line, now: now) == nil)
    }

    @Test("Parses Claude cedar_ember grants, skipping paused, unstarted, expired and used-up ones")
    func claudeGrants() throws {
        let json = """
        {"five_hour":{"utilization":11},"cedar_ember":{"eligible":true,"grants":[
          {"resets_left":1,"resets_total":1,"starts_at":"2026-11-10T21:30:00+00:00","ends_at":"2026-12-10T22:00:00.5+00:00","paused":false},
          {"resets_left":2,"resets_total":2,"starts_at":null,"ends_at":null,"paused":false},
          {"resets_left":1,"resets_total":1,"ends_at":"2026-12-20T00:00:00Z","paused":true},
          {"resets_left":1,"resets_total":1,"starts_at":"2027-01-01T00:00:00Z","paused":false},
          {"resets_left":1,"resets_total":1,"ends_at":"2026-12-01T00:00:00Z","paused":false},
          {"resets_left":0,"resets_total":1,"paused":false}
        ]}}
        """
        let resets = try #require(ResetCreditParsers.parseClaudeUsageResponse(Data(json.utf8), now: now))
        #expect(resets.count == 3)
        #expect(resets[0] == 1_796_940_000.5)
        #expect(resets[1] == nil)
        #expect(resets[2] == nil)
    }

    @Test("Returns nil when Claude reports no eligible reset block")
    func claudeIneligible() {
        let ineligible = #"{"cedar_ember":{"eligible":false,"grants":[]}}"#
        let missing = #"{"five_hour":{"utilization":11}}"#
        #expect(ResetCreditParsers.parseClaudeUsageResponse(Data(ineligible.utf8), now: now) == nil)
        #expect(ResetCreditParsers.parseClaudeUsageResponse(Data(missing.utf8), now: now) == nil)
    }

    @Test("Parses `agy -p /credits` output")
    func agyCredits() {
        #expect(ResetCreditParsers.parseAgyCredits("Remaining credits\t0\nUpgrade\thttps://example.com\n") == 0)
        #expect(ResetCreditParsers.parseAgyCredits("Remaining credits\t1,250\n") == 1_250)
        #expect(ResetCreditParsers.parseAgyCredits("Upgrade\thttps://example.com\n") == nil)
    }

    @Test("Drops resets that expired since they were fetched")
    func availableAtLaterTime() {
        let inventory = ResetCreditInventory(id: "codex", vendor: .codex, resets: [nil, now + 60, now + 7_200])
        #expect(inventory.resets == [now + 60, now + 7_200, nil])
        #expect(inventory.availableResets(at: now + 120) == [now + 7_200, nil])
    }

    @Test("Fetches reset credits only once the panel opens, and orders them like the seats")
    @MainActor
    func fetchedOnOpen() async {
        let model = HeadroomModel(environment: DemoQuotaEnvironment(), store: InMemoryPreferencesStore())
        await model.refresh(forceLive: false).value
        #expect(model.resetCredits.isEmpty)

        model.open()
        await model.refreshResetCredits(force: false).value
        #expect(model.resetCreditRows.map(\.seat.id) == ["agy", "claude", "codex"])
        #expect(model.resetCreditRows.last?.inventory.resets.count == 2)
    }

    @Test("Shows loading placeholders while the first fetch runs, then only seats that have resets")
    @MainActor
    func loadingPlaceholders() async throws {
        let model = HeadroomModel(environment: DemoQuotaEnvironment(), store: InMemoryPreferencesStore())
        await model.refresh(forceLive: false).value
        let seats = Dictionary(uniqueKeysWithValues: model.snapshot.seats.map { ($0.id, $0) })

        model.open()
        #expect(model.isRefreshingResetCredits)
        #expect(model.resetCreditLine(for: try #require(seats["codex"])) == .loading)
        #expect(model.resetCreditLine(for: try #require(seats["claude-team"])) == .loading)
        #expect(model.resetCreditLine(for: try #require(seats["agy-claude"])) == nil)
        #expect(model.resetCreditLineCount == 5)

        await model.refreshResetCredits(force: false).value
        #expect(!model.isRefreshingResetCredits)
        #expect(model.resetCreditLine(for: try #require(seats["claude-team"])) == nil)
        guard case let .loaded(codex)? = model.resetCreditLine(for: try #require(seats["codex"])) else {
            Issue.record("codex resets not loaded")
            return
        }
        #expect(codex.resets.count == 2)
        #expect(model.resetCreditLineCount == 3)

        // Later refreshes keep the last result rather than flashing placeholders.
        model.refreshResetCredits(force: true)
        #expect(model.isRefreshingResetCredits)
        #expect(model.resetCreditLine(for: try #require(seats["claude-team"])) == nil)
        #expect(model.resetCreditLineCount == 3)
    }
}
