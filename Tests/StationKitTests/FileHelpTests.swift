import XCTest
@testable import StationKit

final class FileHelpTests: XCTestCase {
    func testTheRequestSaysWhatIsWrongAndTheFormatButNotTheFileName() {
        let problem = "It has no findings the app can recognize."
        let format = "## Title\nSeverity: 0 to 4"
        let help = FileHelp(fileName: "Notes from Maria Lopez.md", problem: problem, manualFix: "",
                            aiRequest: FileHelp.request(app: "Findings Hub", problem: problem, content: "findings", format: format))
        XCTAssertTrue(help.aiRequest!.contains(problem))
        XCTAssertTrue(help.aiRequest!.hasSuffix(format))
        XCTAssertFalse(help.aiRequest!.contains("Maria"))
    }
}
