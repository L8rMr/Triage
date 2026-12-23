import XCTest
import UserNotifications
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

    func testTheComputersSound() { XCTAssertEqual(SoundCheck.run(), []) }

    func testAlertsYouPick() {
        let r: ReportR? = decode(["headline": "Watching 1 thing", "tone": "ok", "live": 5.0, "sections": [["title": "Tell me when", "note": "", "rows": [
            ["id": "cpu", "title": "The processor is busy", "sub": "12% right now", "value": "", "tone": "plain", "on": true, "flip": "on:cpu:0",
             "picks": [["label": "Over", "value": "90%", "options": [["id": "limit:cpu:90", "label": "90%"]]]] as [[String: Any]]]] as [[String: Any]]] as [String: Any]]] as [String: Any])
        XCTAssertEqual(r?.sections.first?.rows.first?.on, true)
        XCTAssertEqual(r?.sections.first?.rows.first?.picks?.first?.options.first?.id, "limit:cpu:90")
        XCTAssertEqual(AlertPage.of("watch-cpu-1f"), .apps)
        XCTAssertEqual(AlertPage.of("watch-disk-1f"), .space)
        XCTAssertEqual(AlertPage.of("watch-net-1f"), .alerts)
        XCTAssertNil(AlertPage.of("alert-1"))
        XCTAssertNil(AlertPage.of("ask-p-1"))
    }

    // MARK: Answering an AI agent

    func testOnlyAShortRequestCanBeApprovedFromTheNotification() {
        XCTAssertEqual(AskRule.category("ask-p-1"), "TRIAGE_ASK_P")
        XCTAssertEqual(AskRule.category("ask-l-1"), "TRIAGE_ASK_L")
        XCTAssertEqual(AskRule.category("ask-c-1"), "TRIAGE_ASK_L")
        XCTAssertEqual(AskRule.category("ask-zzz"), "TRIAGE_ASK_L")          // anything new or odd has to be opened
        XCTAssertNil(AskRule.category("alert-1"))
        XCTAssertEqual(AskRule.payload(AskRule.approve, id: "ask-p-1", text: nil)?["answer"] as? String, "allow")
        for id in ["ask-l-1", "ask-c-1", "ask-r-1", "alert-1"] { XCTAssertNil(AskRule.payload(AskRule.approve, id: id, text: nil), id) }
        XCTAssertNil(AskRule.payload(UNNotificationDefaultActionIdentifier, id: "ask-p-1", text: nil))      // tapping it isn't approving it
        XCTAssertNil(AskRule.payload(UNNotificationDismissActionIdentifier, id: "ask-p-1", text: nil))
        XCTAssertNil(AskRule.payload(AskRule.reply, id: "ask-r-1", text: "  "))
        XCTAssertEqual(AskRule.payload(AskRule.reply, id: "ask-r-1", text: " run the tests ")?["message"] as? String, "run the tests")
    }

    func testApprovingNeedsThePhoneUnlocked() {
        let c = AskRule.categories
        for a in c.flatMap(\.actions) where a.identifier == AskRule.approve || a.identifier == AskRule.reply { XCTAssertTrue(a.options.contains(.authenticationRequired)) }
        XCTAssertEqual(c.first { $0.identifier == "TRIAGE_ASK_L" }?.actions.map(\.identifier), [AskRule.open])
    }

    func testAQuestionsAnswers() {
        let one = PhoneAsk.Choice(question: "Color?", many: false, options: ["Red", "Blue"]), two = PhoneAsk.Choice(question: "Sizes?", many: true, options: ["S", "M", "L"])
        XCTAssertEqual(AskSheet.answers([one, two], picked: ["Color?": ["Blue"], "Sizes?": ["L", "S"]], other: ["Sizes?": "XL"]), ["Color?": "Blue", "Sizes?": "S, L, XL"])
        XCTAssertEqual(AskSheet.answers([one, two], picked: ["Color?": ["Blue"]], other: [:]), ["Color?": "Blue"])      // unanswered stays out, so Send stays off
    }

    func testAnAskFromTheComputerDecodes() {
        let a: [PhoneAsk]? = decode([["id": "ask-p-1", "from": "Codex", "kind": "permission", "title": "Codex wants to run", "text": "npm test", "folder": "shop", "cut": false, "short": true, "blocks": true, "choices": []] as [String: Any]])
        XCTAssertEqual(a?.first?.text, "npm test")
    }
}
