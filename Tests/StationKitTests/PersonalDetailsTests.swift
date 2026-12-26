import XCTest
@testable import StationKit

final class PersonalDetailsTests: XCTestCase {
    private func found(_ text: String, labels: [String: String] = [:]) -> [PersonalDetails.Detail] {
        PersonalDetails.find(in: [.init(place: "Note · P2 · Step 4", text: text)], labels: labels)
    }
    private func clean(_ text: String, labels: [String: String] = [:]) -> String {
        PersonalDetails.replace(found(text, labels: labels), in: text)
    }

    func testEmails() {
        XCTAssertEqual(clean("Signed in as maya.o+shop@mail.example.com."), "Signed in as [email].")
        XCTAssertEqual(found("Tapped the @ key twice").count, 0)
    }

    func testPhoneNumbers() {
        for number in ["555-0134", "(415) 555-0134", "415-555-0134", "415.555.0134", "1 415 555 0134",
                       "+1 415 555 0134", "+44 20 7946 0958", "020 7946 0958", "+33 6 12 34 56 78", "4155550134"] {
            XCTAssertEqual(clean("Call \(number) after five."), "Call [phone] after five.", number)
        }
    }

    func testNumbersThatAreNotPhones() {
        for text in ["12,400 sessions dropped off", "Paid $1,299.00 on 2026-12-21 at 10:45", "Fail after 3:34",
                     "Order 100234 took 95 seconds", "Ratings: 3, 4, 2, 0", "1280 x 720 screen", "iOS 18.2.1",
                     "Between 2024-2025 it rose 42%", "12/21/2026", "IP 192.168.100.200"] {
            XCTAssertEqual(found(text).filter { $0.kind == .phone }.map(\.text), [], text)
        }
    }

    func testTeammatesGetTheSameLabelEverywhere() {
        let labels = PersonalDetails.labels(for: ["Priya Shah", " Tom ", ""])
        XCTAssertEqual(labels, ["Priya Shah": "Evaluator 1", "Tom": "Evaluator 2"])
        XCTAssertEqual(clean("Priya Shah and Tom agree; Priya's note says why.", labels: labels),
                       "Evaluator 1 and Evaluator 2 agree; Evaluator 1's note says why.")
        XCTAssertEqual(clean("Tomorrow, check the Tomato page", labels: ["Tom": "Evaluator 2"]), "Tomorrow, check the Tomato page")
    }

    func testSharedFirstNamesAreNotGuessed() {
        let labels = PersonalDetails.labels(for: ["Ann Lee", "Ann Ortiz"])
        XCTAssertFalse(clean("Ann noticed it", labels: labels).contains("Evaluator"))
    }

    func testListsADetailOnceAndKeepsWhatThePersonKeeps() {
        let passages = [PersonalDetails.Passage(place: "Note · P1 · Step 1", text: "Wrote to a@b.com"),
                        .init(place: "Note · P2 · Step 3", text: "a@b.com again, then c@d.org")]
        var details = PersonalDetails.find(in: passages)
        XCTAssertEqual(details.map(\.text), ["a@b.com", "c@d.org"])
        XCTAssertEqual(details[0].count, 2)
        XCTAssertEqual(details[0].place, "Note · P1 · Step 1")
        XCTAssertEqual(details[0].before, "Wrote to ")
        XCTAssertEqual(PersonalDetails.replacedSummary(details), "All will be replaced")
        details[0].isReplaced = false
        XCTAssertEqual(PersonalDetails.replace(details, in: passages[1].text), "a@b.com again, then [email]")
        XCTAssertEqual(PersonalDetails.summary(details), "2 possible personal details")
        XCTAssertEqual(PersonalDetails.replacedSummary(details), "1 will be replaced")
    }

    func testKeepingALongNameLeavesItWhole() {
        let details = [PersonalDetails.Detail(kind: .name, text: "Ann Lee", isReplaced: false),
                       .init(kind: .name, text: "Ann")]
        XCTAssertEqual(PersonalDetails.replace(details, in: "Ann Lee met Ann"), "Ann Lee met [name]")
    }

    func testEmptyText() {
        XCTAssertEqual(found(""), [])
        XCTAssertEqual(PersonalDetails.replace([], in: "Same"), "Same")
    }

    func testTheSwitchIsOnUntilTurnedOff() throws {
        let name = "PersonalDetailsTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.removePersistentDomain(forName: name)
        XCTAssertTrue(PersonalDetails.isOn(defaults))
        defaults.set(false, forKey: PersonalDetails.settingKey)
        XCTAssertFalse(PersonalDetails.isOn(defaults))
    }

    func testNothingWrittenNeedsNoNameCheck() {
        #if canImport(NaturalLanguage)
        XCTAssertTrue(PersonalDetails.canFindNames(in: []))
        XCTAssertTrue(PersonalDetails.canFindNames(in: [.init(place: "", text: "3 2 4")]))
        #else
        XCTAssertFalse(PersonalDetails.canFindNames(in: []))
        #endif
    }

    func testStudyWordsAreNotPartOfAName() {
        for title in ["Checkout redesign", "Search Redesign", "Example", "Menu feedback"] {
            XCTAssertNil(PersonalDetails.nameWithoutStudyWords(title), title)
        }
        for (match, name) in [("Dave redesign", "Dave"), ("Fatima al-Sayed redesign", "Fatima al-Sayed"),
                              ("Grace Page", "Grace Page"), ("Hunter Price", "Hunter Price"),
                              ("Dana Banking", "Dana Banking"), ("maria lopez", "maria lopez")] {
            XCTAssertEqual(PersonalDetails.nameWithoutStudyWords(match), name)
        }
    }

    #if canImport(NaturalLanguage)
    func testNamesInOrdinaryNotes() throws {
        try XCTSkipUnless(PersonalDetails.canFindNames(in: [.init(place: "", text: "She asked her manager to pay")]),
                          "The name model isn't installed here")
        for (text, name) in [("Then Sarah Johnson asked her manager to pay", "Sarah Johnson"),
                             ("He said his wife Maria usually orders for them", "Maria"),
                             ("My name is David Chen and I shop weekly", "David Chen")] {
            XCTAssertTrue(found(text).contains { $0.kind == .name && $0.text == name }, "\(text): \(found(text).map(\.text))")
        }
    }

    func testCodesAndOrdinaryWordsAreNotNames() {
        for text in ["P2 gave up at the promo code", "Evaluator 1 agreed", "The Save button is hidden below the fold",
                     "Example: Checkout redesign", "Checkout redesign", "Cart flow", "Login review",
                     "Couldn't find Apply. Looked for 40 s", "Gave up and paid full price"] {
            XCTAssertEqual(found(text).map(\.text), [], text)
        }
    }
    #endif
}
