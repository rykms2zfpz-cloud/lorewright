import Foundation

func ints(_ s: String) -> [Int] {
    guard let re = try? NSRegularExpression(pattern: "\\d+") else { return [] }
    let ns = s as NSString
    return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).compactMap { Int(ns.substring(with: $0.range)) }
}

extension ProjectStore {
    func runChecks() { offlineIssues = computeChecks() }

    var errorCount: Int { offlineIssues.filter { $0.level == 2 }.count + (project?.claudeReview.filter { $0.level == 2 }.count ?? 0) }

    func computeChecks() -> [Issue] {
        guard let p = project else { return [] }
        var out: [Issue] = []
        func add(_ lvl: Int, _ place: String, _ text: String, _ step: String? = nil) { out.append(Issue(level: lvl, place: place, text: text, stepID: step)) }

        // 1. Completeness: no holes
        for step in Schema.steps where !step.fields.isEmpty {
            let list = entries(step.id)
            if step.repeating {
                if list.count < step.minEntries { add(2, step.title, "Needs at least \(step.minEntries) \(step.noun ?? "entries") (has \(list.count)).", step.id) }
                if list.isEmpty { continue }
            } else if list.isEmpty { add(2, step.title, "Not started.", step.id); continue }
            for e in list {
                if step.repeating && e.name.trimmingCharacters(in: .whitespaces).isEmpty { add(2, step.title, "An entry has no name.", step.id) }
                let miss = step.fields.filter { $0.required && !isFilled($0, e.values[$0.key] ?? "") }
                if !miss.isEmpty {
                    add(2, step.repeating ? "\(step.title) › \(e.name.isEmpty ? "unnamed" : e.name)" : step.title,
                        "\(miss.count) required field\(miss.count == 1 ? "" : "s") open: " + miss.prefix(6).map(\.label).joined(separator: ", ") + (miss.count > 6 ? "…" : ""), step.id)
                }
            }
        }
        if p.samples.isEmpty { add(1, "Voice & style", "No sample analysed, so the tone isn't anchored to a reference text.", "style") }

        // 2. Cross-references
        let reg = registry()
        let allText = Schema.steps.flatMap { s in entries(s.id).map { e in (s.id, e) } }
        func mentions(_ name: String, excluding: UUID?) -> Bool {
            let n = name.lowercased()
            return allText.contains { (_, e) in e.id != excluding && e.values.values.contains { $0.lowercased().contains(n) } }
        }
        for e in entries("relationships") {
            let b = (e.values["between"] ?? "").lowercased()
            let found = reg.filter { b.contains($0.0.lowercased()) }
            if !b.isEmpty && found.count < 2 { add(1, "Relationships › \(e.name.isEmpty ? b : e.name)", "“Between” should name two known characters or factions from the registry.", "relationships") }
        }
        for (id, kind) in [("cast", "character"), ("factions", "faction"), ("places", "place"), ("antagonists", "antagonist")] {
            for e in entries(id) where !e.name.isEmpty && !mentions(e.name, excluding: e.id) {
                add(0, "\(Schema.step(id)?.title ?? id) › \(e.name)", "This \(kind) is never mentioned anywhere else in the bible. Give it a role in an arc, a relationship or a chapter, or cut it.", id)
            }
        }
        // Arcs
        var lastEnd = 0
        for e in entries("arcs") {
            let n = ints(e.values["span"] ?? "")
            guard let a = n.first else { continue }
            let b = n.count > 1 ? n[1] : a
            if a <= lastEnd && lastEnd > 0 { add(1, "Arcs › \(e.name)", "Chapter span overlaps the previous arc.", "arcs") }
            if b < a { add(1, "Arcs › \(e.name)", "Span runs backwards.", "arcs") }
            lastEnd = max(lastEnd, b)
        }
        // Turning points
        let tps = entries("breakers")
        let kinds = tps.map { ($0.values["kind"] ?? "").lowercased() }.joined(separator: " ")
        for k in ["inciting", "midpoint", "climax"] where !kinds.contains(k) { add(1, "Turning points", "No “\(k)” turning point yet.", "breakers") }
        for e in tps where ints(e.values["chapter"] ?? "").isEmpty { add(2, "Turning points › \(e.name.isEmpty ? "unnamed" : e.name)", "Chapter needs a number so it can be placed on the timeline.", "breakers") }
        for a in entries("arcs") where !a.name.isEmpty {
            let hit = tps.contains { ($0.values["arc"] ?? "").lowercased().contains(a.name.lowercased()) }
            if !hit { add(1, "Arcs › \(a.name)", "No turning point is assigned to this arc.", "breakers") }
        }
        // Setups
        let open = entries("setups").filter { ($0.values["status"] ?? "").lowercased().contains("open") }
        if !open.isEmpty { add(0, "Setups & payoffs", "\(open.count) setup\(open.count == 1 ? " is" : "s are") still open: each is a promise to the reader.", "setups") }
        for e in entries("setups") {
            if let pl = ints(e.values["planted"] ?? "").first, let pay = ints(e.values["payoff"] ?? "").first, pay < pl {
                add(2, "Setups › \(e.name.isEmpty ? "seed" : e.name)", "Payoff (ch. \(pay)) comes before the setup (ch. \(pl)).", "setups")
            }
        }
        // Secrets need two clues
        for e in entries("secrets") {
            let c = e.values["clues"] ?? ""
            if !c.isEmpty && wordCount(c) < 14 { add(1, "Secrets › \(e.name.isEmpty ? "secret" : e.name)", "Fair play needs at least two clues with chapters; this lists too little.", "secrets") }
        }
        // Chapter plan numbering
        let nums = entries("chapters").compactMap { ints($0.values["number"] ?? "").first }.sorted()
        if let f = nums.first, f != 1 { add(1, "Opening chapter plan", "Plan should start at chapter 1.", "chapters") }
        for (a, b) in zip(nums, nums.dropFirst()) where b - a > 1 { add(1, "Opening chapter plan", "Chapters \(a + 1)–\(b - 1) are missing.", "chapters"); break }
        // Protagonist vs power ladder
        if (entries("magic").isEmpty) { add(1, "Magic & power systems", "No power system defined. If the book has none, say so in one entry so the absence is a decision.", "magic") }

        // Research checklists (Fantasy Writer's Reference), offline
        var seen: [String: String] = [:]
        for (name, kind) in reg {
            let low = name.lowercased()
            if let k = seen[low] { add(2, name, "The same name is used for a \(k) and a \(kind). Readers will mix them up.") } else { seen[low] = kind }
            if let hit = Knowledge.aiDefaultName(in: name) {
                add(1, name, "“\(hit)” is on the research's list of names AI fiction overuses. Build names from the culture's sound rules instead.")
            }
            if name.filter({ $0 == "'" || $0 == "’" }).count >= 2 { add(0, name, "Apostrophe soup: several apostrophes in one name.") }
        }
        let initials = Dictionary(grouping: reg.map(\.0).filter { !$0.isEmpty }, by: { $0.prefix(1).lowercased() })
        if let crowd = initials.max(by: { $0.value.count < $1.value.count }), crowd.value.count >= 5, crowd.value.count * 3 > reg.count {
            add(0, "Names", "\(crowd.value.count) names start with “\(crowd.key.uppercased())”. Varied initials make characters easier to tell apart.")
        }
        for e in entries("magic") {
            let nv = (e.values["never"] ?? "").components(separatedBy: CharacterSet(charactersIn: ".;\n")).filter { wordCount($0) >= 2 }
            if !(e.values["never"] ?? "").isEmpty && nv.count < 3 {
                add(1, "Magic › \(e.name.isEmpty ? "system" : e.name)", "The magic checklist asks for at least three things it can never do (has \(nv.count)).", "magic")
            }
        }
        if !entries("factions").isEmpty && entries("factions").count < 4 {
            add(0, "Factions & organisations", "The political checklist suggests at least four factions with conflicting wants and distinct leverage (has \(entries("factions").count)).", "factions")
        }
        if entries("cultures").count == 1 { add(0, "Cultures & peoples", "Only one culture: watch for a “planet of hats”. Give it internal disagreement.", "cultures") }

        // 3. AI-tell lint
        for step in Schema.steps {
            for e in entries(step.id) {
                for f in step.fields where f.long && f.key != "anchor_excerpts" {
                    let v = e.values[f.key] ?? ""
                    guard wordCount(v) >= 15 else { continue }
                    if Tells.score(v) >= 3 {
                        let cats = Tells.summary(v).prefix(3).map { "\($0.0) ×\($0.1)" }.joined(separator: ", ")
                        add(1, "\(step.title) › \(e.name.isEmpty ? f.label : e.name + " › " + f.label)", "Reads like AI text (\(cats)). Humanize it.", step.id)
                    }
                }
            }
        }
        return out.sorted { $0.level > $1.level }
    }
}
