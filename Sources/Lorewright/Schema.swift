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
