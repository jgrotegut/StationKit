import Foundation

/// The three Research Station apps. `id` is what each writes as `app:` in
/// a findings file.
public enum SuiteApp: String, CaseIterable, Sendable {
    case heuristicEval = "heuristic-eval"
    case usabilityLab = "usability-lab"
    case findingsHub = "findings-hub"

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .heuristicEval: return "Heuristic Eval"
        case .usabilityLab: return "Usability Lab"
        case .findingsHub: return "Findings Hub"
        }
    }

    /// What the app calls its main item (decided Dec 2026; the last two
    /// still to confirm when those apps are built).
    public var itemName: (singular: String, plural: String) {
        switch self {
        case .heuristicEval: return ("Evaluation", "Evaluations")
        case .usabilityLab: return ("Usability Test", "Usability Tests")
        case .findingsHub: return ("Findings Board", "Findings Boards")
        }
    }

    /// The `method:` value in its findings files.
    public var method: String {
        switch self {
        case .heuristicEval: return "heuristic-evaluation"
        case .usabilityLab: return "usability-test"
        case .findingsHub: return "synthesis"
        }
    }

    /// The icon's overlap colour (light, dark), as hex: the "soft pop" set
    /// from Dec 2026. Findings Hub uses it to mark which app a finding came from.
    public var brandHex: (light: String, dark: String) {
        switch self {
        case .heuristicEval: return ("F08484", "F69898")
        case .usabilityLab: return ("EEC654", "F6D87F")
        case .findingsHub: return ("AB96EC", "C1B1F5")
        }
    }

    public static let tagline = "Simple tools for UX research"
}

/// The `method:` values a findings file can carry: the three apps' methods,
/// plus kinds of research brought in from other tools (Findings Hub's
/// spreadsheet import). Files brought in from other tools use `app: import`.
public enum SuiteMethod: String, CaseIterable, Sendable {
    case heuristicEvaluation = "heuristic-evaluation"
    case usabilityTest = "usability-test"
    case synthesis
    case survey
    case analytics
    case abTest = "ab-test"
    case interviews
    case support
    case other

    /// The `app:` value for findings brought in from another tool (e.g. a
    /// spreadsheet), not written by a Research Station app.
    public static let importedApp = "import"

    public var name: String {
        switch self {
        case .heuristicEvaluation: return "Heuristic evaluation"
        case .usabilityTest: return "Usability test"
        case .synthesis: return "Synthesis"
        case .survey: return "Survey"
        case .analytics: return "Analytics"
        case .abTest: return "A/B test"
        case .interviews: return "Interviews"
        case .support: return "Support tickets"
        case .other: return "Other research"
        }
    }

    /// Methods a person picks when importing from another tool.
    public static let imported: [SuiteMethod] = [.survey, .analytics, .abTest, .interviews, .support, .other]
}

/// Nielsen severity 0–4 (higher is worse), the suite's common scale.
public enum SuiteSeverity {
    public static let labels = ["Not a problem", "Cosmetic", "Minor", "Major", "Catastrophe"]

    public static func label(_ value: Int) -> String {
        labels[min(max(value, 0), 4)]
    }

    /// Pastel fills (light, dark); text on them is always `ink`.
    public static let fillHex: [(light: String, dark: String)] = [
        ("B0EBC7", "C4F2D4"), ("86C5E6", "A8D8F0"), ("EFD27E", "F5E1A4"), ("F2B183", "F7C59F"), ("EE9595", "F4A6A6")
    ]
    /// Edges that reach 3:1 on white (light mode); dark mode uses the fill.
    public static let edgeHex = ["29A359", "349ED5", "B58D17", "E87421", "E34F4F"]
    public static let ink = "1C1C1E"
}
