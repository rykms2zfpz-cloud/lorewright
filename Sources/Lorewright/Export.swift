import Foundation

// MARK: - Offline checks (instant, no Claude): the gaps the workflow requires and the names/words the reference bans

enum OfflineCheck {
    static func run(_ p: Project) -> [Finding] {
        let b = p.bible
        var out: [Finding] = []
        func add(_ sev: Int, _ area: String, _ path: String, _ title: String, _ problem: String, _ fix: String) {
            out.append(Finding(id: "", severity: sev, area: area, path: path, title: title, problem: problem, fix: fix))
        }
        // Required fields from the workflow.
        for sec in Workflow.sections {
            let phase = Workflow.phase(sec.phase)?.title ?? sec.phase
            let req = sec.fields.filter(\.required)
            if sec.isList {
                let es = b.lists[sec.id] ?? []
                if es.count < sec.minEntries {
                    add(1, phase, sec.id, "Only \(es.count) \(sec.noun!)\(es.count == 1 ? "" : "s")", "The workflow needs at least \(sec.minEntries) \(sec.noun!)s in \(sec.title).", "Add the missing \(sec.noun!)s.")
                }
                for e in es {
                    let miss = req.filter { (e.fields[$0.key] ?? "").isEmpty }.map(\.label)
                    if !miss.isEmpty { add(0, phase, "\(sec.id)/\(e.name)", "\(e.name): \(miss.joined(separator: ", ")) missing", "\(e.name) has no \(miss.joined(separator: ", ").lowercased()) yet.", "Fill them in.") }
                }
            } else {
                for f in req where b.value("\(sec.id).\(f.key)").isEmpty {
                    add(1, phase, "\(sec.id).\(f.key)", "Missing: \(f.label)", "\(sec.title) has no \(f.label.lowercased()) (\(f.hint)).", "Decide it.")
                }
            }
        }
        // The workflow's validation rules that can be tested by text.
        let roles = (b.lists["characters"] ?? []).map { ($0.fields["role"] ?? "").lowercased() }
        if !(b.lists["characters"] ?? []).isEmpty, !roles.contains(where: { $0.contains("antag") || $0.contains("villain") || $0.contains("gegen") || $0.contains("schurk") }) {
            add(0, "Cast", "characters", "No antagonist in the cast", "None of the characters is marked as antagonist.", "Mark or add the antagonist.")
        }
        let tbd = b.allText().filter { $0.text.localizedCaseInsensitiveContains("(TBD)") }
        if !tbd.isEmpty {
            add(0, "Coherence", "", "\(tbd.count) open TBD\(tbd.count == 1 ? "" : "s")", "Still open: " + tbd.prefix(6).map { label($0.path) }.joined(separator: ", ") + ".", "Decide them or confirm they can stay open.")
        }
        // AI-default names and words (Writer's Reference §9).
        var badNames: [String] = []
        for (path, text) in b.allText() {
            for n in Knowledge.bannedNames where text.range(of: "\\b\(n)\\b", options: [.regularExpression, .caseInsensitive]) != nil {
                badNames.append("\(n) (\(label(path)))")
            }
        }
        if !badNames.isEmpty {
            add(1, "Coherence", "", "AI-default names", "These names are on the reference's banned list because readers spot them as AI defaults: \(Array(Set(badNames)).sorted().prefix(6).joined(separator: ", ")).", "Rename them using the culture's naming rules.")
        }
        var words: [String] = []
        for (path, text) in b.allText() {
            for w in Knowledge.bannedWords where text.range(of: "\\b\(w)", options: [.regularExpression, .caseInsensitive]) != nil { words.append("“\(w)” in \(label(path))") }
        }
        if !words.isEmpty { add(0, "Coherence", "", "AI-sounding words", "Found " + words.prefix(5).joined(separator: ", ") + ".", "Reword in plain, concrete language.") }
        return out
    }

    static func label(_ path: String) -> String {
        switch Bible.parse(path) {
        case .page(let s, let k)?: return Workflow.label(s, k)
        case .entity(_, let n, let k?)?: return "\(n) › \(Workflow.label("characters", k))"
        case .entity(_, let n, nil)?: return n
        default: return path
        }
    }
}

// MARK: - Export: the bible as one Markdown file, written after every turn

enum Export {
    static func markdown(_ p: Project, forCheck: Bool = false) -> String {
        let b = p.bible
        var s = "# \(p.displayTitle)\n\n"
        if !p.idea.isEmpty { s += "> The author's starting idea: \(p.idea)\n\n" }
        for phase in Workflow.phases {
            var part = ""
            for sec in Workflow.sections(in: phase.id) {
                if sec.isList {
                    let es = b.lists[sec.id] ?? []
                    if es.isEmpty { continue }
                    part += "### \(sec.title)\n\n"
                    for e in es {
                        part += "#### \(e.name)\n\n"
                        for (k, v) in ordered(e.fields, sec) { part += "- **\(Workflow.label(sec.id, k))**\(forCheck ? " [\(sec.id)/\(e.name).\(k)]" : ""): \(v)\n" }
                        part += "\n"
                    }
                } else {
                    let f = b.pages[sec.id] ?? [:]
                    if f.isEmpty { continue }
                    if Workflow.sections(in: phase.id).count > 1 && sec.title != phase.title { part += "### \(sec.title)\n\n" }
                    for (k, v) in ordered(f, sec) {
                        let block = v.contains("\n") || v.count > 160
                        if block && !part.hasSuffix("\n\n") && !part.isEmpty { part += "\n" }
                        part += block
                            ? "**\(Workflow.label(sec.id, k))**\(forCheck ? " [\(sec.id).\(k)]" : "")\n\n\(v)\n\n"
                            : "- **\(Workflow.label(sec.id, k))**\(forCheck ? " [\(sec.id).\(k)]" : ""): \(v)\n"
                    }
                    part += "\n"
                }
            }
            if !part.isEmpty { s += "## \(phase.title)\n\n" + part }
        }
        if forCheck { return s }
        let open = p.openFindings
        if !open.isEmpty {
            s += "## Open points from the final check\n\n" + open.map { "- **\($0.title)** (\($0.severityName)): \($0.problem) *Fix:* \($0.fix)" }.joined(separator: "\n") + "\n\n"
        }
        let sheet = Knowledge.ref("## 9. ANTI-AI", "## 10.")
        if !sheet.isEmpty { s += "## Drafting appendix: anti-AI style sheet\n\n" + sheet.replacingOccurrences(of: "## 9. ", with: "") + "\n" }
        return s
    }

    static func ordered(_ f: [String: String], _ sec: SectionDef) -> [(String, String)] {
        let known = sec.fields.map(\.key)
        let a = known.compactMap { k in f[k].map { (k, $0) } }
        let b = f.filter { !known.contains($0.key) }.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
        return (a + b).filter { !$0.1.isEmpty }
    }
}
