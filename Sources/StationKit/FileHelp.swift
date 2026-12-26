import Foundation

/// What to say when a file or pasted answer can't be read: what's wrong, how
/// to fix it by hand, and a request that has an AI app fix it. Shown by
/// StationUI's `FileHelpSheet`.
public struct FileHelp: Identifiable, Hashable, Sendable {
    public var id: String { fileName + problem }
    public var fileName: String
    /// What's wrong, in one sentence: "It has no findings we can recognize."
    public var problem: String
    /// The fix by hand, in one or two sentences.
    public var manualFix: String
    /// A few lines that would work, shown under the fix.
    public var example: String?
    /// What to paste into an AI app. Nil when AI can't help, such as a
    /// damaged app file or one made by a newer version.
    public var aiRequest: String?

    public init(fileName: String, problem: String, manualFix: String, example: String? = nil, aiRequest: String? = nil) {
        self.fileName = fileName; self.problem = problem; self.manualFix = manualFix
        self.example = example; self.aiRequest = aiRequest
    }

    /// The request, for a chat that wrote the file or one that didn't. It has
    /// neither the file's name nor its text, so nothing personal is copied.
    /// - Parameters:
    ///   - app: "Findings Hub"
    ///   - content: what the file holds, in plural: "findings"
    ///   - format: the exact lines the app reads
    public static func request(app: String, problem: String, content: String, format: String) -> String {
        """
        \(app) couldn't read the file with my \(content). \(problem)

        Write the file again so \(app) can read it. If you didn't write it, or can't see it here, ask me to attach it first.

        Keep every one of the \(content) and its wording. Don't add, merge or rate anything yourself: leave out whatever the file doesn't say.

        Use exactly this format, as a plain text file ending in .md. If you can't make files, answer with one code block:

        \(format)
        """
    }
}
