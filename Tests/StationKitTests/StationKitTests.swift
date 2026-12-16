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

    func testMetricRoundTripAndSummary() throws {
        let metric = FindingsDocument.Metric(value: 42, unit: "%", label: "drop-off at payment", n: 12400,
                                             nLabel: "sessions", period: "2026-11-01/2026-11-30", source: "Google Analytics")
        let doc = FindingsDocument(app: SuiteMethod.importedApp, study: "Checkout analytics", studyID: "a1", method: SuiteMethod.analytics.rawValue,
                                   findings: [.init(id: "an-1", title: "Drop-off at payment", severity: 3, metric: metric,
                                                    evidence: [.init(kind: "note", text: "Up from 31%.")])],
                                   body: "")
        let text = doc.markdown()
        XCTAssertTrue(text.contains("    metric_value: 42\n    metric_unit: \"%\""))
        let read = try FindingsDocument(markdown: text)
        XCTAssertEqual(read.findings, doc.findings)
        XCTAssertEqual(read.findings[0].metric?.summary, "42% drop-off at payment · 12,400 sessions")
        XCTAssertEqual(read.findings[0].affected, 0, "a metric-only finding has no count")
    }

    func testMetricFormatting() {
        XCTAssertEqual(FindingsDocument.Metric(value: 12.5, unit: "s", label: "time on task").summary, "12.5 s time on task")
        XCTAssertEqual(FindingsDocument.Metric(value: 0.25).valueText, "0.25")
        XCTAssertEqual(FindingsDocument.Metric(value: 3, n: 1234567).summary, "3 · 1,234,567")
    }

    func testFilesWithoutMetricsAndHandWrittenMetricsStillRead() throws {
        let text = """
        ---
        rs: 1
        app: import
        study: "Survey"
        method: survey
        findings:
          - id: "s1"
            title: "Hard to find pricing"
            severity: 2
            metric_value: 38.5   # percent of respondents
            metric_unit: "%"
            metric_n: 120
            metric_n_label: "respondents"
          - id: "s2"
            title: "No number here"
            severity: 1
        ---
        """
        let doc = try FindingsDocument(markdown: text)
        XCTAssertEqual(doc.findings[0].metric?.summary, "38.5% · 120 respondents")
        XCTAssertNil(doc.findings[1].metric)
        XCTAssertEqual(SuiteMethod(rawValue: doc.method)?.name, "Survey")
    }
}
