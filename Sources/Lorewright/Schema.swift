import Foundation

/// Reads bundled knowledge files (schema, craft digest, AI-tell sheet).
enum Knowledge {
    static func read(_ name: String) -> String {
        var urls: [URL] = []
        if let r = Bundle.main.resourceURL { urls.append(r.appendingPathComponent("Knowledge/\(name)")) }
        // `swift run` fallback: Resources next to Sources.
        urls.append(URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Resources/Knowledge/\(name)"))
        for u in urls { if let s = try? String(contentsOf: u, encoding: .utf8) { return s } }
        return ""
    }

    /// The text of a markdown section starting at a heading that begins with `prefix`, up to the next heading of the same level.
    static func section(_ file: String, prefix: String) -> String {
        let lines = read(file).components(separatedBy: "\n")
        guard let start = lines.firstIndex(where: { $0.hasPrefix(prefix) }) else { return "" }
        let level = prefix.prefix(while: { $0 == "#" }).count
        var out: [String] = []
        for l in lines[(start + 1)...] {
            if l.hasPrefix("#"), l.prefix(while: { $0 == "#" }).count <= level { break }
            out.append(l)
        }
        return out.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct FieldDef: Hashable, Identifiable {
    var id: String { key }
    let key, label, hint: String
    let long, required: Bool
}

struct StepDef: Identifiable, Hashable {
    let id, title, icon, intro, special, phase: String
    let noun: String?
    let minEntries: Int
    var fields: [FieldDef] = []
    var repeating: Bool { noun != nil }
}

enum Schema {
    static let steps: [StepDef] = parse(Knowledge.read("schema.txt"))
    static var phases: [(name: String, steps: [StepDef])] {
        var out: [(String, [StepDef])] = []
        for s in steps {
            if let i = out.firstIndex(where: { $0.0 == s.phase }) { out[i].1.append(s) } else { out.append((s.phase, [s])) }
        }
        return out
    }
    static func step(_ id: String) -> StepDef? { steps.first { $0.id == id } }

    static func parse(_ text: String) -> [StepDef] {
        var steps: [StepDef] = []
        var phase = ""
        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("@phase ") { phase = String(line.dropFirst(7)); continue }
            if line.hasPrefix("@step ") {
                let p = line.dropFirst(6).split(separator: "|", maxSplits: 6, omittingEmptySubsequences: false).map(String.init)
                guard p.count == 7 else { continue }
                steps.append(StepDef(id: p[0], title: p[1], icon: p[2], intro: p[6], special: p[5] == "-" ? "" : p[5], phase: phase,
                                     noun: p[3] == "-" ? nil : p[3], minEntries: Int(p[4]) ?? 0))
                continue
            }
            let p = line.split(separator: "|", maxSplits: 3, omittingEmptySubsequences: false).map(String.init)
            guard p.count == 4, !steps.isEmpty else { continue }
            steps[steps.count - 1].fields.append(FieldDef(key: p[0], label: p[1], hint: p[3], long: p[2].hasPrefix("l"), required: p[2].hasSuffix("!")))
        }
        return steps
    }
}

// MARK: - Research per step (from the bundled Fantasy Writer's Reference)

extension Knowledge {
    /// Which sections of `reference.md` each step is built on. Checklists come first so they survive the length cap.
    static let researchMap: [String: [String]] = [
        "concept": ["### 5.1", "### 5.2", "### 5.8", "## 7."],
        "style": ["### 5.7", "### 5.4", "### 8.4"],
        "cosmology": ["### ✅ Worldbuilding", "### 4.1", "### 4.2"],
        "magic": ["### ✅ Magic", "### 2.1", "### 2.4", "### 2.3", "### 2.2"],
        "progression": ["### 2.5", "## 6.", "### 5.10"],
        "society": ["### 2.3", "### ✅ Worldbuilding", "### 3.2"],
        "cultures": ["### ✅ Worldbuilding", "### 3.5", "### 10.8"],
        "religion": ["### 3.4", "### ✅ Political", "### ✅ Worldbuilding"],
        "places": ["### 4.1", "### ✅ Worldbuilding", "### 4.2"],
        "factions": ["### ✅ Political", "### 3.2", "### 3.5", "### 3.1"],
        "politics": ["### ✅ Political", "### 3.3", "### 3.4", "## 6."],
        "bestiary": ["### 2.4", "### 2.2", "### ✅ Worldbuilding"],
        "protagonist": ["### 5.3", "### 5.4", "### 2.5"],
        "antagonists": ["### 5.3", "### 3.5", "### 3.1"],
        "cast": ["### 5.3", "### 10.8"],
        "relationships": ["### 5.3", "### 3.3"],
        "conflict": ["### 5.1", "## 6.", "### 5.2"],
        "arcs": ["### 5.10", "### 5.6", "### 5.1"],
        "breakers": ["### 5.6", "### 5.9", "### 2.4"],
        "secrets": ["### 5.9", "### 3.3"],
        "setups": ["### 5.1", "### 5.9"],
        "chapters": ["### 5.5", "### 5.6", "### 5.7", "### 10.7"],
        "events": ["### ✅ Worldbuilding", "### 4.2"],
        "title": ["### 10.8", "## 7."],
    ]

    private static var researchCache: [String: String] = [:]

    /// The research a step's brainstorming must follow, without citation markers, capped to keep calls lean.
    static func research(for step: String, cap: Int = 4200) -> String {
        if let c = researchCache["\(step)#\(cap)"] { return c }
        var out = ""
        for prefix in researchMap[step] ?? [] {
            let body = section("reference.md", prefix: prefix)
                .replacingOccurrences(of: #"\\?\[\d+\\?\](\\?\[\d+\\?\])*"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            guard !body.isEmpty else { continue }
            let title = read("reference.md").components(separatedBy: "\n").first { $0.hasPrefix(prefix) } ?? prefix
            let chunk = "\(title.trimmingCharacters(in: CharacterSet(charactersIn: "# ")))\n\(body)\n\n"
            if out.count + chunk.count > cap { out += String(chunk.prefix(max(0, cap - out.count))) + "…\n"; break }
            out += chunk
        }
        researchCache["\(step)#\(cap)"] = out
        return out
    }

    /// Stock names the research says AI fiction overuses (from the compact anti-AI block).
    static let aiDefaultNames: [String] = {
        var out: [String] = []
        for line in read("ai-tells.md").components(separatedBy: "\n") where line.hasPrefix("- Names:") {
            var list = line.dropFirst(8).trimmingCharacters(in: .whitespaces)
            if list.hasPrefix("never ") { list = String(list.dropFirst(6)) }
            if let dot = list.range(of: ". ") { list = String(list[..<dot.lowerBound]) }
            for n in list.components(separatedBy: CharacterSet(charactersIn: ",/")) {
                let t = n.trimmingCharacters(in: .whitespaces)
                if t.count >= 3, !t.contains("\""), !t.contains("-style"), !out.contains(t) { out.append(t) }
            }
        }
        return out
    }()

    /// The first overused AI name inside `text` (whole words; multi-word names as a phrase).
    static func aiDefaultName(in text: String) -> String? {
        let low = text.lowercased()
        let words = Set(low.split { !$0.isLetter }.map(String.init))
        return aiDefaultNames.first { n in n.contains(" ") ? low.contains(n.lowercased()) : words.contains(n.lowercased()) }
    }
}
