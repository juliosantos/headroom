import Foundation
import Testing
@testable import HeadroomCore

@Suite("Remote usage")
struct RemoteUsageTests {
    private let now: TimeInterval = 1_000_000

    private func export(generatedAt: TimeInterval? = nil) throws -> Data {
        let readings = [
            SeatReading(
                id: "claude", vendor: .claude, name: "claude", subtitle: "Personal",
                windows: [
                    QuotaWindow(used: 18, lengthHours: 5, resetsAt: now + 3_600),
                    QuotaWindow(used: 7, lengthHours: 168, resetsAt: now + 86_400),
                ],
                extraQuota: ModelQuotaLabel(name: "Opus", used: 12.5),
                ageSeconds: 60,
                command: "claude"
            ),
            SeatReading(
                id: "agy-claude", vendor: .antigravity, name: "agy-claude", subtitle: "Claude + GPT",
                windows: [QuotaWindow(used: 0, lengthHours: 168, resetsAt: nil)],
                ageSeconds: 0, command: "agy", isAuxiliaryPool: true
            ),
            SeatReading(
                id: "codex", vendor: .codex, name: "codex", subtitle: "Pro",
                windows: [], note: "no data", command: "codex"
            ),
        ]
        return try SnapshotExporter.encode(
            HeadroomScorer.score(readings: readings, now: generatedAt ?? now),
            config: .default,
            resetCredits: [ResetCreditInventory(id: "claude", vendor: .claude, resets: [now + 7_200, nil])],
            resetCreditsCheckedAt: now
        )
    }

    private func temporaryCache() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("headroom-remote-\(UUID().uuidString)/cache.json")
    }

    private func source(cache: URL, fetch: @escaping RemoteUsageSource.Fetch) -> RemoteUsageSource {
        RemoteUsageSource(baseURL: URL(string: "https://mac.example.net/")!, cacheURL: cache, fetch: fetch)
    }

    @Test("An export scores the same on the reading Mac as on the exporting one")
    func roundTrips() throws {
        let document = try #require(RemoteUsageSource.decode(try export()))
        let snapshot = HeadroomScorer.score(readings: document.readings(now: now), now: now)
        #expect(snapshot.seats.map(\.id) == ["agy-claude", "claude", "codex"])
        #expect(snapshot.seats.map { ExportSeat($0).score } == document.seats.map(\.score))
        #expect(snapshot.seats.map { ExportSeat($0).state } == document.seats.map(\.state))
        #expect(snapshot.seats.map { ExportSeat($0).badge } == document.seats.map(\.badge))
        #expect(snapshot.bestSeat?.id == "claude")
        #expect(snapshot.seats[0].reading.isAuxiliaryPool)
        #expect(snapshot.seats[1].reading.extraQuota == ModelQuotaLabel(name: "Opus", used: 12.5))
        #expect(document.resetCreditInventories.first?.resets == [now + 7_200, nil])
    }

    @Test("An old export ages, and windows that reset since then roll over")
    func agesAndRolls() throws {
        let document = try #require(RemoteUsageSource.decode(try export()))
        let claude = try #require(document.readings(now: now + 7_200).first { $0.id == "claude" })
        #expect(claude.ageSeconds == 7_260)
        #expect(claude.window5h?.used == 0)
        #expect(claude.window5h?.rolled == true)
        #expect(claude.window7d?.used == 7)
    }

    @Test("Refresh asks for a live check, then falls back to the latest export")
    func refreshFallsBack() async throws {
        let cache = temporaryCache()
        defer { try? FileManager.default.removeItem(at: cache.deletingLastPathComponent()) }
        let live = try export(generatedAt: now + 5)
        let latest = try export()

        let ok = source(cache: cache) { request in
            request.httpMethod == "POST" && request.url?.path == "/refresh"
                && request.value(forHTTPHeaderField: "X-Headroom-Refresh") == "1" ? live : nil
        }
        #expect(await ok.document(forceLive: true)?.generatedAt == now + 5)

        let limited = source(cache: cache) { request in
            request.httpMethod == "GET" && request.url?.path == "/usage.json" ? latest : nil
        }
        #expect(await limited.document(forceLive: true)?.generatedAt == now)
        #expect(await limited.document(forceLive: false)?.generatedAt == now)
    }

    @Test("Unreachable or invalid responses keep the last good export")
    func keepsLastExport() async throws {
        let cache = temporaryCache()
        defer { try? FileManager.default.removeItem(at: cache.deletingLastPathComponent()) }
        #expect(await source(cache: cache) { _ in nil }.document(forceLive: false) == nil)

        let data = try export()
        _ = await source(cache: cache) { _ in data }.document(forceLive: false)
        #expect(await source(cache: cache) { _ in nil }.document(forceLive: true)?.generatedAt == now)
        #expect(await source(cache: cache) { _ in Data("<html>".utf8) }.document(forceLive: false)?.generatedAt == now)
    }

    @Test("With remoteURL set, local CLIs are never used, even when the other Mac is unreachable")
    func ignoresLocalCLIs() async throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("headroom-home-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let bin = home.appendingPathComponent(".local/bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: home.appendingPathComponent(".claude"), withIntermediateDirectories: true)
        for name in ["claude", "codex", "agy"] {
            let path = bin.appendingPathComponent(name).path
            try "#!/bin/sh\ntouch \"\(home.path)/ran\"\n".write(toFile: path, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        }
        let env = NativeQuotaEnvironment(homeURL: home, statusCacheDir: home.appendingPathComponent("status"))
        try env.saveConfig(HeadroomConfig(remoteURL: "https://127.0.0.1:1"))
        #expect(env.loadConfig().remoteURL == "https://127.0.0.1:1")

        #expect(await env.collect(forceLive: true).isEmpty)
        #expect(await env.collectResetCredits().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: home.appendingPathComponent("ran").path))
    }
}
