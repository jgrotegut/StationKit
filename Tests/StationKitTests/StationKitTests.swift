import XCTest
@testable import StationKit

final class FindingsDocumentTests: XCTestCase {
    private func sample() -> FindingsDocument {
        FindingsDocument(
            app: SuiteApp.usabilityLab.id, study: "Checkout \"v2\" test", studyID: "ABC-1",
            method: SuiteApp.usabilityLab.method,
            extras: [("participants", .int(5)), ("guide", .string("Guest checkout"))],
            date: Date(timeIntervalSince1970: 0),
            findings: [
                .init(id: "ul-1", title: "Can't find promo field", severity: 3, tags: ["checkout", "promo"],
                      affected: 4, of: 5, decision: "fix-now",
                      evidence: [.init(kind: "task", text: "Task 2: Partial\nlooked for 40 s", participant: "P3"),
                                 .init(kind: "quote", text: "Where do I put the code?", participant: "P1")]),
                .init(id: "ul-2", title: "Address form is fine", severity: 0)
            ],
            body: "# Checkout: findings\n\nReadable part.\n")
    }

    func testRoundTrip() throws {
        let doc = sample()
        let read = try FindingsDocument(markdown: doc.markdown())
        XCTAssertEqual(read, doc)
        XCTAssertEqual(read.extra("participants"), .int(5))
        XCTAssertEqual(read.date, "1970-01-01")
    }

    func testWritesTheAgreedShape() {
        let md = sample().markdown()
        XCTAssertTrue(md.hasPrefix("---\nrs: 1\napp: usability-lab\nstudy: \"Checkout \\\"v2\\\" test\"\n"))
        XCTAssertTrue(md.contains("    decision: fix-now\n"))
        XCTAssertTrue(md.contains("    evidence: []\n"))
        XCTAssertTrue(md.contains("        text: \"Task 2: Partial\\nlooked for 40 s\"\n"))
    }

    func testReadsCommentsUnknownKeysAndRejectsNewerVersions() throws {
        let text = """
        ---
        rs: 1
        app: some-future-app  # comment
        study: "S"
        study_id: "1"
        method: diary-study
        mood: sunny
        findings:
          - id: "x"
            title: "T"
            severity: 9
            confidence: high
            tags: []
            evidence: []
        ---
        Body
        """
        let doc = try FindingsDocument(markdown: text)
        XCTAssertEqual(doc.app, "some-future-app")
        XCTAssertEqual(doc.extra("mood"), .word("sunny"))
        XCTAssertEqual(doc.findings.first?.severity, 4, "clamped to 0–4")
        XCTAssertEqual(doc.body, "Body")
        XCTAssertThrowsError(try FindingsDocument(markdown: text.replacingOccurrences(of: "rs: 1", with: "rs: 2"))) {
            XCTAssertEqual($0 as? FindingsDocument.ReadError, .newerVersion(2))
        }
        XCTAssertThrowsError(try FindingsDocument(markdown: "# just markdown"))
    }

    func testSlugAndSuite() {
        XCTAssertEqual(FindingsDocument.slug("Nielsen's 10 – Café"), "nielsens-10-cafe")
        XCTAssertEqual(SuiteSeverity.label(3), "Major")
        XCTAssertEqual(SuiteApp.allCases.map(\.id), ["heuristic-eval", "usability-lab", "findings-hub"])
    }
}

final class ZipTests: XCTestCase {
    func testCRC32() {
        XCTAssertEqual(CRC32.checksum(Data("123456789".utf8)), 0xCBF43926)
    }
}
