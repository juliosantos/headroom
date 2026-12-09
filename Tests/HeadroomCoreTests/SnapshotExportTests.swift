import Foundation
import Testing
@testable import HeadroomCore

@Suite("Snapshot export")
struct SnapshotExportTests {
    private func snapshot() -> HeadroomSnapshot {
        let now: TimeInterval = 1_000_000
        let claude = SeatReading(
            id: "claude", vendor: .claude, name: "claude", subtitle: "Personal",
            windows: [
                QuotaWindow(used: 18, lengthHours: 5, resetsAt: now + 3_600),
                QuotaWindow(used: 7, lengthHours: 168, resetsAt: now + 86_400),
            ],
            command: "claude"
        )
        let idle = SeatReading(
            id: "agy-claude", vendor: .antigravity, name: "agy-claude", subtitle: "Claude + GPT",
            windows: [
                QuotaWindow(used: 0, lengthHours: 5, resetsAt: nil),
                QuotaWindow(used: 0, lengthHours: 168, resetsAt: nil),
            ],
            command: "agy"
        )
        return HeadroomScorer.score(readings: [claude, idle], config: .default, now: now)
    }

    @Test("Encodes windows, reset times and scores")
    func encodesSeats() throws {
        let data = try SnapshotExporter.encode(snapshot(), config: .default)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["version"] as? Int == 1)
        #expect(json["dailyPacePct"] as? Double == 14)
        let seats = try #require(json["seats"] as? [[String: Any]])
        let claude = try #require(seats.first { $0["id"] as? String == "claude" })
        #expect(claude["vendor"] as? String == "claude")
        #expect(claude["state"] as? String == "available")
        #expect(claude["isBest"] as? Bool == true)
        let session = try #require(claude["session"] as? [String: Any])
        #expect(session["used"] as? Double == 18)
        #expect(session["resetsAt"] as? Double == 1_003_600)
        #expect(session["active"] as? Bool == true)
        let weekly = try #require(claude["weekly"] as? [String: Any])
        #expect(weekly["lengthHours"] as? Double == 168)

        let idle = try #require(seats.first { $0["id"] as? String == "agy-claude" })
        let idleSession = try #require(idle["session"] as? [String: Any])
        #expect(idleSession["active"] as? Bool == false)
        #expect(idleSession["resetsAt"] == nil)
    }

    @Test("Writes usage.json into the export directory, replacing earlier exports")
    func writesFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("headroom-export-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        SnapshotExporter.write(snapshot(), config: .default, toDirectory: dir.path)
        SnapshotExporter.write(snapshot(), config: .default, toDirectory: dir.path)
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(files == ["usage.json"])
    }

    @Test("Config round-trips exportDirectory")
    func configExportDirectory() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("headroom-config-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("config.json")
        try HeadroomConfig(exportDirectory: "~/Sites/headroom").save(to: url)
        #expect(HeadroomConfig.load(from: url).exportDirectory == "~/Sites/headroom")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("{\"dailyPacePct\": 10}".utf8).write(to: url)
        #expect(HeadroomConfig.load(from: url).exportDirectory == nil)
    }
}
