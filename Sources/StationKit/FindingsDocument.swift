import Foundation

/// The Research Station findings file, `<name>.findings.md`: Markdown with
/// YAML front matter. Every app writes it and Findings Hub reads it, so
/// findings from a heuristic evaluation and a usability test can be
/// combined; any AI model can read it too.
///
/// Format version 1:
/// ```
/// ---
/// rs: 1
/// app: heuristic-eval            # SuiteApp id
/// study: "Checkout review"
/// study_id: "…uuid…"
/// method: heuristic-evaluation
/// model: "Nielsen's 10"          # optional extra fields, app-specific
/// date: 2026-12-15
/// findings:
///   - id: "he-…"
///     title: "03 · User control and freedom"
///     severity: 4                # 0–4, higher is worse
///     tags: ["nielsen", "user-control-and-freedom"]
///     affected: 2                # evaluators or participants affected
///     of: 3                      # out of (0 of 0: no count, e.g. a metric only)
///     metric_value: 42           # optional metric, for numbers from analytics,
///     metric_unit: "%"           #   surveys or A/B tests (all metric_* optional
///     metric_label: "drop-off at payment"  # except metric_value)
///     metric_n: 12400
///     metric_n_label: "sessions"
///     metric_period: "2026-11-01/2026-11-30"
///     metric_source: "Google Analytics"
///     decision: fix-now          # optional: fix-now | later | research | wont-fix
///     evidence:
///       - kind: finding          # finding | note | task | quote …
///         text: "Step 2: Back from payment empties the address form."
///         participant: "Alice Park"
/// ---
/// (a readable report of the same findings)
/// ```
/// The reader accepts what the suite writes (this subset of YAML), plus
/// unknown keys, which it keeps or skips so newer files still open.
public struct FindingsDocument: Hashable, Sendable {
    public static let formatVersion = 1
    public static let fileSuffix = ".findings.md"

    /// A front-matter value: a quoted string, a number or a bare word.
    public enum Value: Hashable, Sendable {
        case string(String)
        case int(Int)
        case word(String)

        public var text: String {
            switch self {
            case .string(let s), .word(let s): return s
            case .int(let n): return String(n)
            }
        }
    }

    public struct Evidence: Hashable, Sendable {
        public var kind: String
        public var text: String
        public var participant: String
        public init(kind: String, text: String, participant: String = "") {
            self.kind = kind; self.text = text; self.participant = participant
        }
    }

    /// One number behind a finding: "42% drop-off at payment · 12,400
    /// sessions". Written as flat `metric_*` fields. Severity stays a
    /// person's call; a number alone doesn't say how bad something is.
    public struct Metric: Hashable, Sendable {
        public var value: Double
        /// "%", "s", "min", "" …
        public var unit: String
        public var label: String
        /// Sample size, e.g. 12400.
        public var n: Int?
        /// What `n` counts, e.g. "sessions", "respondents".
        public var nLabel: String
        /// Free text, e.g. "2026-11-01/2026-11-30" or "November 2026".
        public var period: String
        /// Where it came from, e.g. "Google Analytics".
        public var source: String

        public init(value: Double, unit: String = "", label: String = "", n: Int? = nil, nLabel: String = "",
                    period: String = "", source: String = "") {
            self.value = value; self.unit = unit; self.label = label; self.n = n
            self.nLabel = nLabel; self.period = period; self.source = source
        }

        /// "42%", "12.5 s", "3".
        public var valueText: String {
            let number = FindingsDocument.number(value)
            if unit.isEmpty { return number }
            return unit == "%" ? number + "%" : "\(number) \(unit)"
        }

        /// "42% drop-off at payment · 12,400 sessions", for cards and reports.
        public var summary: String {
            var text = valueText
            if !label.isEmpty { text += " " + label }
            if let n { text += " · " + FindingsDocument.grouped(n) + (nLabel.isEmpty ? "" : " " + nLabel) }
            return text
        }
    }

    public struct Finding: Hashable, Sendable {
        public var id: String
        public var title: String
        /// 0–4, higher is worse.
        public var severity: Int
        public var tags: [String]
        public var affected: Int
        public var of: Int
        public var decision: String?
        public var metric: Metric?
        public var evidence: [Evidence]
        public init(id: String, title: String, severity: Int, tags: [String] = [], affected: Int = 0, of: Int = 0,
                    decision: String? = nil, metric: Metric? = nil, evidence: [Evidence] = []) {
            self.id = id; self.title = title; self.severity = severity; self.tags = tags
            self.affected = affected; self.of = of; self.decision = decision; self.metric = metric; self.evidence = evidence
        }
    }

    public var version: Int
    public var app: String
    public var study: String
    public var studyID: String
    public var method: String
    /// App-specific header fields, written between `method` and `date` in this order.
    public var extras: [(key: String, value: Value)]
    /// yyyy-mm-dd, UTC.
    public var date: String
    public var findings: [Finding]
    /// The readable Markdown after the front matter.
    public var body: String

    public init(app: String, study: String, studyID: String, method: String,
                extras: [(key: String, value: Value)] = [], date: Date = Date(),
                findings: [Finding], body: String) {
        self.version = Self.formatVersion
        self.app = app; self.study = study; self.studyID = studyID; self.method = method
        self.extras = extras; self.date = Self.dayString(date); self.findings = findings; self.body = body
    }

    public func extra(_ key: String) -> Value? { extras.first { $0.key == key }?.value }

    public static func == (a: Self, b: Self) -> Bool {
        a.version == b.version && a.app == b.app && a.study == b.study && a.studyID == b.studyID
            && a.method == b.method && a.date == b.date && a.findings == b.findings && a.body == b.body
            && a.extras.map(\.key) == b.extras.map(\.key) && a.extras.map(\.value) == b.extras.map(\.value)
    }

    public func hash(into h: inout Hasher) { h.combine(studyID); h.combine(findings) }

    // MARK: Writing

    public func markdown() -> String {
        var y = ["---",
                 "rs: \(version)",
                 "app: \(app)",
                 "study: \(Self.quote(study))",
                 "study_id: \(Self.quote(studyID))",
                 "method: \(method)"]
        for (key, value) in extras { y.append("\(key): \(Self.yaml(value))") }
        y.append("date: \(date)")
        if findings.isEmpty {
            y.append("findings: []")
        } else {
            y.append("findings:")
            for f in findings {
                y += ["  - id: \(Self.quote(f.id))",
                      "    title: \(Self.quote(f.title))",
                      "    severity: \(f.severity)",
                      "    tags: [\(f.tags.map(Self.quote).joined(separator: ", "))]",
                      "    affected: \(f.affected)",
                      "    of: \(f.of)"]
                if let m = f.metric {
                    y.append("    metric_value: \(Self.number(m.value))")
                    if !m.unit.isEmpty { y.append("    metric_unit: \(Self.quote(m.unit))") }
                    if !m.label.isEmpty { y.append("    metric_label: \(Self.quote(m.label))") }
                    if let n = m.n { y.append("    metric_n: \(n)") }
                    if !m.nLabel.isEmpty { y.append("    metric_n_label: \(Self.quote(m.nLabel))") }
                    if !m.period.isEmpty { y.append("    metric_period: \(Self.quote(m.period))") }
                    if !m.source.isEmpty { y.append("    metric_source: \(Self.quote(m.source))") }
                }
                if let d = f.decision { y.append("    decision: \(d)") }
                if f.evidence.isEmpty {
                    y.append("    evidence: []")
                } else {
                    y.append("    evidence:")
                    for ev in f.evidence {
                        y += ["      - kind: \(ev.kind)",
                              "        text: \(Self.quote(ev.text))",
                              "        participant: \(Self.quote(ev.participant))"]
                    }
                }
            }
        }
        y += ["---", "", body]
        return y.joined(separator: "\n")
    }

    // MARK: Reading

    public enum ReadError: Error, Equatable {
        case noFrontMatter
        case newerVersion(Int)
        case missing(String)
    }

    public init(markdown text: String) throws {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        guard lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") else { throw ReadError.noFrontMatter }
        var header: [(String, Value)] = []
        var findings: [Finding] = []
        var inFindings = false
        for line in lines[1..<end] where !line.trimmingCharacters(in: .whitespaces).isEmpty
            && !line.trimmingCharacters(in: .whitespaces).hasPrefix("#") {
            let indent = line.prefix { $0 == " " }.count
            var content = String(line.dropFirst(indent))
            let isItem = content.hasPrefix("- ")
            if isItem { content.removeFirst(2) }
            guard let (key, raw) = Self.split(content) else { continue }
            switch (indent, isItem) {
            case (0, _):
                inFindings = key == "findings"
                if !inFindings { header.append((key, Self.value(raw))) }
            case (2, true) where inFindings:
                findings.append(Finding(id: "", title: "", severity: 0))
                Self.set(key, raw, on: &findings[findings.count - 1])
            case (4, false) where inFindings && !findings.isEmpty:
                Self.set(key, raw, on: &findings[findings.count - 1])
            case (6, true) where inFindings && !findings.isEmpty:
                findings[findings.count - 1].evidence.append(Evidence(kind: "", text: ""))
                Self.set(evidence: key, raw, on: &findings[findings.count - 1])
            case (8, false) where inFindings && !findings.isEmpty && !findings[findings.count - 1].evidence.isEmpty:
                Self.set(evidence: key, raw, on: &findings[findings.count - 1])
            default:
                continue
            }
        }
        func field(_ k: String) -> Value? { header.first { $0.0 == k }?.1 }
        guard case .int(let v)? = field("rs") else { throw ReadError.missing("rs") }
        guard v <= Self.formatVersion else { throw ReadError.newerVersion(v) }
        guard let app = field("app")?.text else { throw ReadError.missing("app") }
        let known: Set = ["rs", "app", "study", "study_id", "method", "date"]
        version = v
        self.app = app
        study = field("study")?.text ?? ""
        studyID = field("study_id")?.text ?? ""
        method = field("method")?.text ?? ""
        date = field("date")?.text ?? ""
        extras = header.filter { !known.contains($0.0) }.map { (key: $0.0, value: $0.1) }
        self.findings = findings
        var rest = Array(lines[(end + 1)...])
        if rest.first == "" { rest.removeFirst() }
        body = rest.joined(separator: "\n")
    }

    private static func set(_ key: String, _ raw: String, on f: inout Finding) {
        switch key {
        case "id": f.id = value(raw).text
        case "title": f.title = value(raw).text
        case "severity": f.severity = min(max(Int(raw) ?? 0, 0), 4)
        case "tags": f.tags = list(raw)
        case "affected": f.affected = Int(raw) ?? 0
        case "of": f.of = Int(raw) ?? 0
        case "decision": f.decision = value(raw).text
        case "metric_value": metric(&f) { $0.value = Double(value(raw).text) ?? 0 }
        case "metric_unit": metric(&f) { $0.unit = value(raw).text }
        case "metric_label": metric(&f) { $0.label = value(raw).text }
        case "metric_n": metric(&f) { $0.n = Int(value(raw).text) }
        case "metric_n_label": metric(&f) { $0.nLabel = value(raw).text }
        case "metric_period": metric(&f) { $0.period = value(raw).text }
        case "metric_source": metric(&f) { $0.source = value(raw).text }
        default: break
        }
    }

    private static func metric(_ f: inout Finding, _ change: (inout Metric) -> Void) {
        var m = f.metric ?? Metric(value: 0)
        change(&m)
        f.metric = m
    }

    private static func set(evidence key: String, _ raw: String, on f: inout Finding) {
        let i = f.evidence.count - 1
        switch key {
        case "kind": f.evidence[i].kind = value(raw).text
        case "text": f.evidence[i].text = value(raw).text
        case "participant": f.evidence[i].participant = value(raw).text
        default: break
        }
    }

    // MARK: YAML helpers

    private static func split(_ s: String) -> (String, String)? {
        guard let colon = s.firstIndex(of: ":") else { return nil }
        let key = String(s[..<colon]).trimmingCharacters(in: .whitespaces)
        var raw = String(s[s.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
        if !raw.hasPrefix("\""), let hash = raw.range(of: " #") { raw = String(raw[..<hash.lowerBound]).trimmingCharacters(in: .whitespaces) }
        return (key, raw)
    }

    static func value(_ raw: String) -> Value {
        if raw.hasPrefix("\"") { return .string(unquote(raw)) }
        if let n = Int(raw) { return .int(n) }
        return .word(raw)
    }

    private static func unquote(_ raw: String) -> String {
        (try? JSONDecoder().decode(String.self, from: Data(raw.utf8))) ?? String(raw.dropFirst().dropLast())
    }

    private static func list(_ raw: String) -> [String] {
        let inner = raw.trimmingCharacters(in: CharacterSet(charactersIn: "[] "))
        guard !inner.isEmpty else { return [] }
        if let data = "[\(inner)]".data(using: .utf8), let strings = try? JSONDecoder().decode([String].self, from: data) {
            return strings
        }
        return inner.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func yaml(_ v: Value) -> String {
        switch v {
        case .string(let s): return quote(s)
        case .int(let n): return String(n)
        case .word(let w): return w
        }
    }

    /// A YAML double-quoted string (JSON escaping is valid YAML).
    public static func quote(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 { out += String(format: "\\u%04X", scalar.value) } else { out.unicodeScalars.append(scalar) }
            }
        }
        return out + "\""
    }

    /// Lowercase words joined by dashes, for ids and tags.
    public static func slug(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
        var out = ""
        var dash = false
        for ch in folded where ch != "'" && ch != "\u{2019}" {
            if ch.isLetter || ch.isNumber {
                out.append(ch); dash = false
            } else if !dash && !out.isEmpty {
                out.append("-"); dash = true
            }
        }
        while out.hasSuffix("-") { out.removeLast() }
        return out
    }

    /// "42", "12.5", "0.25": no trailing zeros, "." as the decimal point.
    static func number(_ value: Double) -> String {
        if value.rounded() == value, abs(value) < 1e15 { return String(Int(value)) }
        var text = String(format: "%.2f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    /// "12,400".
    static func grouped(_ n: Int) -> String {
        let digits = String(abs(n))
        var out = ""
        for (i, ch) in digits.enumerated() {
            if i > 0, (digits.count - i) % 3 == 0 { out.append(",") }
            out.append(ch)
        }
        return (n < 0 ? "-" : "") + out
    }

    static func dayString(_ date: Date) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
}
