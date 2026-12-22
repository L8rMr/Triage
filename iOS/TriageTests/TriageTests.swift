import XCTest
import UIKit
@testable import Triage

/// Run inside the real app in the simulator (CI: "iPhone app compiles"), so the app opening at all is part of the test.
final class TriageTests: XCTestCase {
    @MainActor func testAppOpensAndStaysOpen() async throws {
        try await Task.sleep(for: .seconds(3))
        XCTAssertFalse(UIApplication.shared.connectedScenes.isEmpty)
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        XCTAssertNotNil(windows.first?.rootViewController)
    }

    // MARK: Pairing, against the vectors the Mac, the PC, and Android use

    func testPairingMath() { XCTAssertEqual(Cpace.selfCheck(), 0) }

    // MARK: Wording

    func testConnectionStepsArePlain() {
        for s in ["Trying a fast internet link (QUIC) to 1.2.3.4", "Asking Triage's introducer to knock on the computer's door",
                  "Asking the computer through iCloud to open a door", "Something new"] {
            for bad in ["QUIC", "door", "knock", "introducer", "iCloud", "1.2.3.4"] {
                XCTAssertFalse(ConnWords.step(s, "Lich").contains(bad), "\(s) says \(bad)")
            }
        }
        XCTAssertEqual(ConnWords.step("Looking on this Wi-Fi", "Lich"), "Looking for Lich on this Wi-Fi")
    }

    func testConnectionLogIsPlain() {
        XCTAssertEqual(ConnWords.log("Connected over Internet (QUIC)"), "Connected over the internet")
        XCTAssertEqual(ConnWords.log("Internet (QUIC): No answer from 1.2.3.4"), "No answer over the internet")
        XCTAssertEqual(ConnWords.log("Disconnected"), "Disconnected")
    }

    // MARK: App lock

    func testLockAsksAfterAMinuteAway() {
        XCTAssertFalse(LockRule.ask(on: false, away: nil))
        XCTAssertTrue(LockRule.ask(on: true, away: nil))
        XCTAssertFalse(LockRule.ask(on: true, away: 5))
        XCTAssertTrue(LockRule.ask(on: true, away: 60))
        XCTAssertTrue(LockRule.ask(on: true, away: -1))
    }

    // MARK: Home

    func testAttentionPicksOneThing() {
        XCTAssertNil(Attention.pick(diskUsed: 0.5, memUsed: 0.5, topApp: "Chrome", battery: 80, onPower: false))
        XCTAssertEqual(Attention.pick(diskUsed: 0.95, memUsed: 0.95, topApp: nil, battery: 8, onPower: false), .battery(percent: 8))
        XCTAssertEqual(Attention.pick(diskUsed: 0.95, memUsed: 0.95, topApp: nil, battery: 8, onPower: true), .disk(usedPercent: 95))
        XCTAssertEqual(Attention.pick(diskUsed: 0.5, memUsed: 0.93, topApp: "Chrome", battery: nil, onPower: true), .memory(app: "Chrome"))
    }

    func testMemoryIsCountedInTwentyFours() {
        XCTAssertEqual(Fmt.mem(17_179_869_184), "16 GB")
    }

    // MARK: What the computer sends

    func testReadingFromAnOlderComputerStillDecodes() throws {
        let j = #"{"t":1,"bpm":72,"cpu":12,"memUsed":8589934592,"memTotal":17179869184,"diskFree":1000,"diskTotal":4000}"#
        let v = try JSONDecoder().decode(Vitals.self, from: Data(j.utf8))
        XCTAssertEqual(v.memFraction, 0.5, accuracy: 0.001)
        XCTAssertEqual(v.diskFreeFraction, 0.25, accuracy: 0.001)
        XCTAssertNil(v.battery)
    }
}

extension TriageTests {
    func testAReportFromTheComputerDecodes() {
        let r: ReportR? = decode(["headline": "Running fine", "tone": "ok", "live": 2.0, "sections": [["title": "Fans", "note": "", "rows": [
            ["id": "f", "title": "Fan", "sub": "", "value": "1420 rpm", "tone": "plain", "bar": 0.1],
            ["id": "c", "title": "Cache", "act": ["id": "cache:chrome", "label": "Clear", "ask": "Clear it?", "danger": false]]] as [[String: Any]]] as [String: Any]]] as [String: Any])
        XCTAssertEqual(r?.sections.first?.rows.count, 2)
        XCTAssertEqual(r?.sections.first?.rows.last?.act?.id, "cache:chrome")
    }
}
