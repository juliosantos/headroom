import Foundation
import Testing
@testable import HeadroomCore

@Suite("Codex freshness")
struct CodexFreshnessTests {
    @Test("Rollout entries with null rate limits don't mask an older real reading's age")
    func nullRateLimitsIgnored() async throws {
        let fm = FileManager.default
        let fakeHome = fm.temporaryDirectory.appendingPathComponent("headroom-home-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: fakeHome) }
        let sessions = fakeHome.appendingPathComponent(".codex/sessions/2026/12/09")
        try fm.createDirectory(at: sessions, withIntermediateDirectories: true)

        let now = Date().timeIntervalSince1970
        let iso = ISO8601DateFormatter()
        let old = iso.string(from: Date(timeIntervalSince1970: now - 5 * 3600))
        let fresh = iso.string(from: Date(timeIntervalSince1970: now - 30))
        let real = """
        {"timestamp":"\(old)","rate_limits":{"primary":{"used_percent":10,"window_minutes":10080,"resets_at":\(now + 20 * 3600)},"plan_type":"pro"}}
        """
        let empty = """
        {"timestamp":"\(fresh)","rate_limits":{"limit_id":"codex","primary":null,"secondary":null,"plan_type":null}}
        """
        try Data((real + "\n").utf8).write(to: sessions.appendingPathComponent("rollout-a.jsonl"))
        try Data((empty + "\n").utf8).write(to: sessions.appendingPathComponent("rollout-b.jsonl"))

        try HeadroomConfig(autoDiscover: true).save(to: HeadroomConfig.defaultConfigURL(home: fakeHome))
        let env = NativeQuotaEnvironment(homeURL: fakeHome, allowLiveCLI: false)
        let codex = try #require(await env.collect(forceLive: false).first { $0.id == "codex" })
        #expect(codex.window7d?.used == 10)
        #expect(codex.subtitle == "Pro")
        let age = try #require(codex.ageSeconds)
        #expect(age > 4 * 3600)
    }
}
