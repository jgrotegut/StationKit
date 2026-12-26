import Foundation
#if canImport(NaturalLanguage)
import NaturalLanguage
#endif

/// Finds likely personal details in written text and replaces them, for what
/// goes to AI (SUITE.md rule 5, "Personal details"). All on the device.
///
/// It can miss things, so say "possible personal details" and never promise
/// that a text is anonymous. Names need Apple's NaturalLanguage; elsewhere
/// only the names passed as `labels`, emails and phone numbers are found.
///
///     let labels = PersonalDetails.labels(for: evaluators.map(\.name))
///     var found = PersonalDetails.find(in: passages, labels: labels)
///     found[0].isReplaced = false            // the person kept it, in Review
///     let clean = PersonalDetails.replace(found, in: note.text)
public enum PersonalDetails {
    /// The UserDefaults key of the "Remove Personal Details" switch.
    public static let settingKey = "removePersonalDetails"

    /// Whether the switch is on. On until someone turns it off.
    public static func isOn(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: settingKey) as? Bool ?? true
    }

    public enum Kind: String, Hashable, Sendable, CaseIterable {
        case name, email, phone

        /// What stands in for it: "[name]".
        public var placeholder: String { "[\(rawValue)]" }
        public var title: String {
            switch self {
            case .name: return "Name"
            case .email: return "Email"
            case .phone: return "Phone number"
            }
        }
    }

    /// A piece of written text and where it is, such as "Note · P2 · Step 4".
    public struct Passage: Hashable, Sendable {
        public var place: String
        public var text: String
        public init(place: String, text: String) { self.place = place; self.text = text }
    }

    /// One detail, listed once however often it's written, so a name is
    /// either replaced everywhere or kept everywhere.
    public struct Detail: Identifiable, Hashable, Sendable {
        public var kind: Kind
        public var text: String
        public var replacement: String
        /// The first place it's written, with a few words on each side.
        public var place: String
        public var before: String
        public var after: String
        /// How many times it's written.
        public var count: Int
        public var isReplaced: Bool

        public var id: String { text }

        public init(kind: Kind, text: String, replacement: String? = nil, place: String = "",
                    before: String = "", after: String = "", count: Int = 1, isReplaced: Bool = true) {
            self.kind = kind; self.text = text; self.replacement = replacement ?? kind.placeholder
            self.place = place; self.before = before; self.after = after
            self.count = count; self.isReplaced = isReplaced
        }
    }

    // MARK: Teammates

    /// "Evaluator 1", "Evaluator 2"… for each name, in order.
    public static func labels(for names: [String], noun: String = "Evaluator") -> [String: String] {
        var out: [String: String] = [:]
        for (i, name) in names.enumerated() {
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty, out[name] == nil { out[name] = "\(noun) \(i + 1)" }
        }
        return out
    }

    // MARK: The name model

    /// Whether names can be found in this text's language. The name model is
    /// Apple's own download: a new device or simulator may not have it
    /// yet. When false, say that names weren't checked.
    public static func canFindNames(in passages: [Passage]) -> Bool {
        #if canImport(NaturalLanguage)
        let text = passages.map(\.text).joined(separator: "\n")
        guard text.contains(where: \.isLetter) else { return true }
        // The language is a guess on a few words, so English counts too.
        let language = NLLanguageRecognizer.dominantLanguage(for: text) ?? .english
        return hasNameModel(language) || (text.count < 60 && hasNameModel(.english))
        #else
        return false
        #endif
    }

    /// Asks the system to fetch the name model if it isn't here. Call at
    /// launch when the switch is on; it does nothing when it's installed.
    /// Only the model comes down: no text leaves the device.
    public static func prepare() {
        #if canImport(NaturalLanguage)
        let code = Locale.current.language.languageCode?.identifier ?? "en"
        for language in Set([NLLanguage(rawValue: code), .english]) where !hasNameModel(language) {
            NLTagger.requestAssets(for: language, tagScheme: .nameType) { _, _ in }
        }
        #endif
    }

    #if canImport(NaturalLanguage)
    private static func hasNameModel(_ language: NLLanguage) -> Bool {
        NLTagger.availableTagSchemes(for: .word, language: language).contains(.nameType)
    }
    #endif

    // MARK: Finding

    /// Every likely detail, in the order it's first written. `labels` are
    /// known names (teammates) and what to call them; written in a note, in
    /// full or by first name, they become the same label.
    public static func find(in passages: [Passage], labels: [String: String] = [:]) -> [Detail] {
        let known = knownNames(labels)
        var kinds: [String: Kind] = [:]
        for p in passages {
            for email in matches(emailPattern, in: p.text) { kinds[email] = .email }
            for phone in matches(phonePattern, in: p.text) where kinds[phone] == nil { kinds[phone] = .phone }
            for name in personalNames(in: p.text) where kinds[name] == nil { kinds[name] = .name }
        }
        for name in known.keys where kinds[name] == nil { kinds[name] = .name }

        var details: [String: Detail] = [:]
        var order: [String] = []
        for p in passages {
            for range in ranges(of: Array(kinds.keys), in: p.text) {
                let text = String(p.text[range])
                if details[text] != nil { details[text]?.count += 1; continue }
                order.append(text)
                details[text] = Detail(kind: kinds[text] ?? .name, text: text, replacement: known[text],
                                       place: p.place,
                                       before: context(String(p.text[..<range.lowerBound]), before: true),
                                       after: context(String(p.text[range.upperBound...]), before: false))
            }
        }
        return order.compactMap { details[$0] }
    }

    // MARK: Replacing

    /// The text with every detail still marked `isReplaced` swapped out.
    public static func replace(_ details: [Detail], in text: String) -> String {
        guard !text.isEmpty, !details.isEmpty else { return text }
        let byText = Dictionary(details.map { ($0.text, $0) }, uniquingKeysWith: { a, _ in a })
        var out = "", from = text.startIndex
        // Kept details are matched too, so replacing "Ann" leaves a kept "Ann Lee" whole.
        for range in ranges(of: details.map(\.text), in: text) {
            guard let d = byText[String(text[range])], d.isReplaced else { continue }
            out += text[from..<range.lowerBound] + d.replacement
            from = range.upperBound
        }
        return out + text[from...]
    }

    /// "3 possible personal details"
    public static func summary(_ details: [Detail]) -> String {
        details.count == 1 ? "1 possible personal detail" : "\(details.count) possible personal details"
    }

    /// "2 will be replaced", for the line under the summary.
    public static func replacedSummary(_ details: [Detail]) -> String {
        let n = details.filter(\.isReplaced).count
        if n == 0 { return "None will be replaced" }
        return n == details.count ? (n == 1 ? "It will be replaced" : "All will be replaced") : "\(n) will be replaced"
    }

    // MARK: Patterns

    static let emailPattern = #"[\p{L}\p{N}._%+'-]+@[\p{L}\p{N}-]+(?:\.[\p{L}\p{N}-]+)*\.\p{L}{2,}"#

    /// Written as people write phone numbers: with a country code, in groups
    /// (with or without an area code), or ten digits run together. Prices,
    /// dates, times and counts with commas don't match.
    static let phonePattern = #"(?<![\p{L}\p{N}.,$€£#+/:-])(?:\+\d(?:[ .()-]{0,2}\d){7,14}|\(\d{3}\) ?\d{3}[ .-]?\d{4}|(?:1[ .-])?\d{3}[ .-]\d{3}[ .-]\d{4}|0\d{2,4} \d{3,4} ?\d{3,4}|\d{3}-\d{4}|[2-9]\d{9})(?![\p{L}\p{N}/:-]|[.,]\d)"#

    private static func matches(_ pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range, in: text).map { String(text[$0]) }
        }
    }

    /// People's names, by the on-device language model.
    private static func personalNames(in text: String) -> [String] {
        #if canImport(NaturalLanguage)
        guard !text.isEmpty else { return [] }
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        var names: [String] = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
                             options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, range in
            if tag == .personalName {
                if let name = nameWithoutStudyWords(String(text[range])), !isCode(name) { names.append(name) }
            }
            return true
        }
        return names
        #else
        return []
        #endif
    }

    /// The model reads short titles such as "Checkout redesign" as a first and
    /// last name. Nil when every word is a study word; a lowercase study word
    /// after a real name is dropped ("Dave redesign" is "Dave").
    static func nameWithoutStudyWords(_ match: String) -> String? {
        var words = match.split(whereSeparator: \.isWhitespace).map(String.init)
        if words.allSatisfy({ studyWords.contains($0.lowercased()) }) { return nil }
        while let last = words.last, studyWords.contains(last) { words.removeLast() }
        let name = words.joined(separator: " ")
        return name.count > 1 ? name : nil
    }

    /// Product and research words that open or close a title. Leave out any
    /// that are also people's names (Page, Price, Case, Bell, Mark, Grace):
    /// replacing one word too many is better than sending a name.
    private static let studyWords: Set<String> = [
        // Parts of a product
        "account", "app", "banking", "basket", "booking", "calendar", "cart", "catalog", "checkout", "dashboard",
        "delivery", "desktop", "download", "email", "filter", "filters", "form", "forms", "homepage", "inbox",
        "login", "menu", "messaging", "mobile", "navigation", "notification", "notifications", "onboarding",
        "payment", "payments", "pricing", "product", "profile", "registration", "reports", "returns", "search",
        "settings", "shipping", "shopping", "signup", "subscription", "support", "tablet", "website", "wishlist",
        "budget", "chat", "fitness", "insurance", "kiosk", "library", "loyalty", "news", "ticket", "tickets", "travel",
        // Kinds of study and version
        "analysis", "audit", "benchmark", "comparison", "concept", "design", "discovery", "evaluation", "example",
        "experience", "feedback", "findings", "flow", "flows", "heuristic", "insights", "interview", "interviews",
        "journey", "pilot", "project", "prototype", "redesign", "research", "results", "review", "session",
        "sessions", "study", "survey", "test", "testing", "tests", "update", "usability", "version", "walkthrough"
    ]

    /// A participant code (P1, P12) or one of our own labels, never a name.
    private static func isCode(_ text: String) -> Bool {
        text.range(of: #"^(?:P\d+|(?:Evaluator|Participant)(?: \d+)?)$"#, options: .regularExpression) != nil
    }

    /// Full names, plus first names no two teammates share.
    private static func knownNames(_ labels: [String: String]) -> [String: String] {
        var out = labels
        let firsts = Dictionary(grouping: labels.keys, by: { String($0.split(separator: " ").first ?? "") })
        for (first, full) in firsts where first.count > 2 && full.count == 1 && out[first] == nil {
            out[first] = labels[full[0]]
        }
        return out
    }

    /// Whole-word matches, the longest first where two overlap ("Ann Lee", not "Ann").
    private static func ranges(of words: [String], in text: String) -> [Range<String.Index>] {
        let words = Set(words).filter { !$0.isEmpty }.sorted { ($0.count, $0) > ($1.count, $1) }
        guard !words.isEmpty, !text.isEmpty else { return [] }
        let any = words.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        guard let regex = try? NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:"# + any + #")(?![\p{L}\p{N}])"#) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text) }
    }

    /// Up to about 30 characters of the same line, cut at a word.
    private static func context(_ text: String, before: Bool) -> String {
        let limit = 30
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        let line = String((before ? lines.last : lines.first) ?? "")
        guard line.count > limit else { return line }
        if before {
            let cut = line.suffix(limit)
            return "…" + (cut.firstIndex(of: " ").map { cut[cut.index(after: $0)...] } ?? cut)
        }
        let cut = line.prefix(limit)
        return (cut.lastIndex(of: " ").map { cut[..<$0] } ?? cut) + "…"
    }
}
