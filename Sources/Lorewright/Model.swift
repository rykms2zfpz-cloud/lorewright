import Foundation

// MARK: - The workflow (from "Fantasy Webnovel Story-Bible Workflow", phases P0–P8; P9 is the ledger that starts at chapter 1)

struct FieldDef: Hashable { let key: String; let label: String; let hint: String; var required = false }

struct SectionDef: Identifiable {
    let id: String
    let title: String
    let phase: String
    let noun: String?          // nil = one page of fields; otherwise a list of named entries (characters, factions)
    let fields: [FieldDef]
    var minEntries = 0
    var isList: Bool { noun != nil }
}

struct PhaseDef: Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
    let goal: String
}

enum Workflow {
    static let phases: [PhaseDef] = [
        PhaseDef(id: "P0", title: "Genre & promise", symbol: "sparkles", goal: "Lock the reader promise: genre, the core payout, the ending contract, Mendlesohn mode, convention set, length, comps, content limits. This decides which genre modules apply."),
        PhaseDef(id: "P1", title: "Premise", symbol: "lightbulb", goal: "Logline, the 5-sentence paragraph (setup, three disasters, ending), hook, the MC's edge and its built-in limit, the central question, the theme."),
        PhaseDef(id: "P2", title: "Power system", symbol: "bolt", goal: "Source, rules, costs, limits, flaws, access, tiers, world ceiling and the MC's endpoint, counters, what it does to society, what readers learn when. Plus the fields of active genre modules."),
        PhaseDef(id: "P3", title: "World", symbol: "globe.europe.africa", goal: "Only the layers the story touches: cosmology, geography, climate, resources, eras and cataclysms, calendar, peoples, travel times, where power concentrates."),
        PhaseDef(id: "P4", title: "Societies", symbol: "building.columns", goal: "Government and legitimacy, economy and currency, law, military, religion vs magic, daily life, naming rules. Factions: goal, leverage, fear, public vs secret agenda, relations."),
        PhaseDef(id: "P5", title: "Cast", symbol: "person.2", goal: "Characters: motivation, goal, conflict, epiphany, lie/wound, Sanderson scales, power start→end, voice. A rival who mirrors the MC, an antagonist with a plan of their own, who knows which secret when."),
        PhaseDef(id: "P6", title: "Arc skeleton", symbol: "point.topleft.down.to.point.bottomright.curvepath", goal: "Umbrella plot and MICE thread, volumes and arcs (promise, progress, payoff), power curve by chapter, reveal schedule, the promise ledger with plants, the ending."),
        PhaseDef(id: "P7", title: "Style guide", symbol: "textformat", goal: "POV and tense, chapter length, prose register, exposition style for the mode, system-box format if any, dialogue, terms and honorifics, the author's banned words."),
        PhaseDef(id: "P8", title: "Serial plan", symbol: "calendar", goal: "Release cadence, backlog before launch, launch burst, chapter-end rotation, author-note and retcon policy. Then, last of all, the title."),
    ]

    static let sections: [SectionDef] = [
        SectionDef(id: "genre", title: "Genre contract", phase: "P0", noun: nil, fields: [
            FieldDef(key: "genre", label: "Genre", hint: "primary genre plus 1–2 secondary", required: true),
            FieldDef(key: "payout", label: "Core reader payout", hint: "the emotion readers come for: power-up, romance, dread, mystery, catharsis…", required: true),
            FieldDef(key: "ending", label: "Ending contract", hint: "HEA/HFN, bittersweet, open or tragic, and what it means for this story", required: true),
            FieldDef(key: "mode", label: "Fantasy mode", hint: "portal-quest, immersive, intrusion or liminal (Mendlesohn), and what that means for exposition", required: true),
            FieldDef(key: "convention", label: "Convention set", hint: "Western, Chinese webnovel, Korean, or a mix"),
            FieldDef(key: "platform", label: "Platform", hint: "Royal Road, Webnovel, Kindle Unlimited, Wattpad, Kakao, Qidian…"),
            FieldDef(key: "length", label: "Length & shape", hint: "target chapters and words; endless serial or planned finite", required: true),
            FieldDef(key: "comps", label: "Comps", hint: "three comparable books and what this one does differently"),
            FieldDef(key: "limits", label: "Content limits", hint: "hard no-gos and content warnings"),
            FieldDef(key: "promises", label: "Reader promises", hint: "tone, plot and character promises chapter one makes"),
            FieldDef(key: "modules", label: "Genre modules", hint: "which modules apply: tier ladder, system UI, crossover, jianghu, romance arc, masquerade, cost ledger, dread, episodic, macro history, pantheon, shuangwen, KR modern"),
        ]),
        SectionDef(id: "premise", title: "Premise", phase: "P1", noun: nil, fields: [
            FieldDef(key: "logline", label: "Logline", hint: "who wants what, what stops them, what's at stake, under 25 words", required: true),
            FieldDef(key: "paragraph", label: "Five-sentence story", hint: "setup, disaster 1, disaster 2, disaster 3, ending", required: true),
            FieldDef(key: "hook", label: "Hook", hint: "why a reader clicks chapter 2"),
            FieldDef(key: "edge", label: "MC's edge", hint: "the unfair edge / golden finger and its built-in limit", required: true),
            FieldDef(key: "question", label: "Central question", hint: "the series-level question that stays open longest", required: true),
            FieldDef(key: "theme", label: "Theme", hint: "what the ending proves", required: true),
        ]),
        SectionDef(id: "magic", title: "Power system", phase: "P2", noun: nil, fields: [
            FieldDef(key: "hardness", label: "Hard or soft", hint: "and whether magic resolves climaxes (then hard)", required: true),
            FieldDef(key: "source", label: "Source", hint: "where power comes from; can it run out", required: true),
            FieldDef(key: "rules", label: "Rules", hint: "what it does, in sentences a reader could repeat", required: true),
            FieldDef(key: "costs", label: "Costs", hint: "what each use takes; how costs scale with power", required: true),
            FieldDef(key: "limits", label: "Limits", hint: "what it can never do (at least three)", required: true),
            FieldDef(key: "flaws", label: "Weaknesses & counters", hint: "what blocks or counters it; exploitable flaws"),
            FieldDef(key: "access", label: "Access", hint: "who has it, how they get it, who is excluded"),
            FieldDef(key: "tiers", label: "Tier ladder", hint: "tiers, the gap between them, time per tier, breakthrough cost and risk"),
            FieldDef(key: "ceiling", label: "World ceiling", hint: "the strongest thing in the world", required: true),
            FieldDef(key: "endpoint", label: "MC's endpoint", hint: "where the MC ends up (regional power vs god)", required: true),
            FieldDef(key: "progression", label: "Other growth routes", hint: "non-combat progression, insight vs resources"),
            FieldDef(key: "society", label: "Effect on society", hint: "what it does to economy, war, law, religion, medicine, class"),
            FieldDef(key: "history", label: "History", hint: "when it was discovered, the wars or reforms it caused"),
            FieldDef(key: "reveal", label: "Reveal plan", hint: "what readers learn when"),
        ]),
        SectionDef(id: "world", title: "World", phase: "P3", noun: nil, fields: [
            FieldDef(key: "cosmology", label: "Cosmology", hint: "Earth-like, alternate or other; gods, planes, afterlife"),
            FieldDef(key: "geography", label: "Geography & footprint", hint: "the ground the story covers; key places", required: true),
            FieldDef(key: "climate", label: "Climate & resources", hint: "climate, crops, scarce resources and the conflicts they cause"),
            FieldDef(key: "history", label: "History & eras", hint: "at least three layers of past that shape the present; cataclysms", required: true),
            FieldDef(key: "calendar", label: "Calendar & time", hint: "how time is counted"),
            FieldDef(key: "peoples", label: "Peoples & species", hint: "who lives here"),
            FieldDef(key: "travel", label: "Travel & news", hint: "travel and communication times; how news spreads"),
            FieldDef(key: "power_map", label: "Where power gathers", hint: "where magic / qi concentrates geographically"),
            FieldDef(key: "beneath", label: "Under the iceberg", hint: "what lies beneath that shapes the visible conflict"),
        ]),
        SectionDef(id: "society", title: "Societies", phase: "P4", noun: nil, fields: [
            FieldDef(key: "government", label: "Government & legitimacy", hint: "why people obey, who holds force and pays it, succession and its next crisis", required: true),
            FieldDef(key: "economy", label: "Economy & currency", hint: "revenue sources, currency incl. magical currency, what's scarce", required: true),
            FieldDef(key: "law", label: "Law & crime", hint: "how crimes (incl. magical ones) are proven and punished"),
            FieldDef(key: "military", label: "Military", hint: "armies, orders, mage corps; how power changes war"),
            FieldDef(key: "religion", label: "Religion", hint: "doctrine, clergy, heresies; religion vs magic"),
            FieldDef(key: "cultures", label: "Cultures", hint: "cultures with internal disagreement by class, region, faith"),
            FieldDef(key: "daily_life", label: "Daily life", hint: "greetings, food, death rites, luxuries"),
            FieldDef(key: "naming", label: "Naming rules", hint: "3–5 sound rules per culture; patronymics, bynames", required: true),
        ]),
        SectionDef(id: "factions", title: "Factions", phase: "P4", noun: "faction", fields: [
            FieldDef(key: "goal", label: "Goal", hint: "what they want", required: true),
            FieldDef(key: "leverage", label: "Leverage", hint: "resources, assets, what they can do"),
            FieldDef(key: "fear", label: "Fear", hint: "what they fear losing"),
            FieldDef(key: "public", label: "Public face", hint: "the agenda they show"),
            FieldDef(key: "secret", label: "Secret agenda", hint: "what they hide"),
            FieldDef(key: "relations", label: "Relations", hint: "allies, enemies, debts"),
        ], minEntries: 2),
        SectionDef(id: "characters", title: "Characters", phase: "P5", noun: "character", fields: [
            FieldDef(key: "role", label: "Role", hint: "MC, rival, antagonist, mentor, love interest…", required: true),
            FieldDef(key: "motivation", label: "Motivation", hint: "the abstract drive", required: true),
            FieldDef(key: "goal", label: "Goal", hint: "the concrete want", required: true),
            FieldDef(key: "conflict", label: "Conflict", hint: "what stands in the way", required: true),
            FieldDef(key: "lie", label: "Lie & wound", hint: "the false belief and where it came from"),
            FieldDef(key: "epiphany", label: "Epiphany", hint: "what they learn or refuse to"),
            FieldDef(key: "scales", label: "Scales", hint: "proactivity, likability, competence 0–10, start → end"),
            FieldDef(key: "power", label: "Power", hint: "tier start → end; abilities with cost and limit"),
            FieldDef(key: "voice", label: "Voice", hint: "how they talk; what they never say"),
            FieldDef(key: "look", label: "Look", hint: "a few concrete details"),
            FieldDef(key: "secrets", label: "Secrets & knowledge", hint: "what they know or hide, and when they learn it"),
        ], minEntries: 3),
        SectionDef(id: "cast", title: "Cast web", phase: "P5", noun: nil, fields: [
            FieldDef(key: "relationships", label: "Relationships", hint: "who is tied to whom, how, since when"),
            FieldDef(key: "antagonist_plan", label: "Antagonist's plan", hint: "what the antagonist does even if the MC never existed", required: true),
            FieldDef(key: "rival", label: "The mirror", hint: "the rival who mirrors the MC and how"),
            FieldDef(key: "knowledge", label: "Knowledge matrix", hint: "secret → who knows it, from which chapter"),
        ]),
        SectionDef(id: "plot", title: "Arc skeleton", phase: "P6", noun: nil, fields: [
            FieldDef(key: "series", label: "Umbrella plot", hint: "the big-P plot and its MICE thread (milieu, idea, character, event)", required: true),
            FieldDef(key: "volumes", label: "Volumes", hint: "each volume: theme, climax, length"),
            FieldDef(key: "arcs", label: "Arcs", hint: "each arc: promise, progress markers, payoff, mini-climax", required: true),
            FieldDef(key: "power_curve", label: "Power curve", hint: "tier vs chapter; no flat stretches; breakthroughs paired with character beats"),
            FieldDef(key: "reveals", label: "Reveal schedule", hint: "which mystery is revealed where"),
            FieldDef(key: "promises", label: "Promise ledger", hint: "each promise: planted in (≥2 plants), progress, payoff", required: true),
            FieldDef(key: "ending", label: "Ending", hint: "how the umbrella plot and the innermost arc resolve", required: true),
        ]),
        SectionDef(id: "style", title: "Style guide", phase: "P7", noun: nil, fields: [
            FieldDef(key: "pov", label: "POV & tense", hint: "whose eyes, which tense", required: true),
            FieldDef(key: "chapter_length", label: "Chapter length", hint: "word range per chapter", required: true),
            FieldDef(key: "register", label: "Prose register", hint: "the voice: plain, lyrical, wry…, and what it never does"),
            FieldDef(key: "exposition", label: "Exposition", hint: "how lore reaches the reader in this mode"),
            FieldDef(key: "system_box", label: "System boxes", hint: "format and frequency cap (LitRPG only)"),
            FieldDef(key: "dialogue", label: "Dialogue", hint: "how speakers differ"),
            FieldDef(key: "terms", label: "Terms & honorifics", hint: "glossary rules, honorifics, translationese"),
            FieldDef(key: "bans", label: "Banned words", hint: "the author's own list on top of the anti-AI sheet"),
        ]),
        SectionDef(id: "serial", title: "Serial plan", phase: "P8", noun: nil, fields: [
            FieldDef(key: "cadence", label: "Release cadence", hint: "chapters per week, sustainable at writing pace − 1", required: true),
            FieldDef(key: "backlog", label: "Backlog", hint: "chapters written before launch", required: true),
            FieldDef(key: "launch", label: "Launch", hint: "launch burst size; Patreon lead"),
            FieldDef(key: "chapter_ends", label: "Chapter endings", hint: "rotation of cliffhanger, question, reveal, emotional button"),
            FieldDef(key: "policies", label: "Notes & retcons", hint: "author-note policy, retcon policy, hiatus policy"),
            FieldDef(key: "title", label: "Title", hint: "decided last", required: true),
        ]),
    ]

    static func phase(_ id: String) -> PhaseDef? { phases.first { $0.id == id } }
    static func section(_ id: String) -> SectionDef? { sections.first { $0.id == id } }
    static func sections(in phase: String) -> [SectionDef] { sections.filter { $0.phase == phase } }

    static func label(_ section: String, _ key: String) -> String {
        if let f = Self.section(section)?.fields.first(where: { $0.key == key }) { return f.label }
        let s = key.replacingOccurrences(of: "_", with: " ")
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    /// The field list as Claude sees it in the system prompt.
    static var promptListing: String {
        phases.map { p in
            var s = "\(p.id) \(p.title.uppercased()): \(p.goal)\n"
            for sec in sections(in: p.id) {
                s += sec.isList
                    ? "  section \"\(sec.id)\" = list of \(sec.noun!)s (path \(sec.id)/<Name>.<field>), each with:\n"
                    : "  section \"\(sec.id)\" (path \(sec.id).<field>):\n"
                for f in sec.fields { s += "    \(f.key)\(f.required ? "*" : ""): \(f.hint)\n" }
            }
            return s
        }.joined(separator: "\n")
    }
}

// MARK: - The bible

struct Entity: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var fields: [String: String] = [:]
}

struct Bible: Codable, Equatable {
    var pages: [String: [String: String]] = [:]
    var lists: [String: [Entity]] = [:]

    enum Target: Equatable { case page(String, String), entity(String, String, String?) }

    static func parse(_ path: String) -> Target? {
        let p = path.trimmingCharacters(in: .whitespaces)
        if let slash = p.firstIndex(of: "/") {
            let sec = String(p[..<slash]).lowercased()
            let rest = String(p[p.index(after: slash)...])
            if let dot = rest.lastIndex(of: "."), let def = Workflow.section(sec) {
                let field = String(rest[rest.index(after: dot)...])
                // A dot inside a name (“St. Ama”) is only a field separator when what follows looks like a key.
                if def.fields.contains(where: { $0.key == field }) || field.range(of: #"^[a-z_]+$"#, options: .regularExpression) != nil {
                    return .entity(sec, String(rest[..<dot]).trimmingCharacters(in: .whitespaces), field)
                }
            }
            return .entity(sec, rest.trimmingCharacters(in: .whitespaces), nil)
        }
        guard let dot = p.firstIndex(of: ".") else { return nil }
        return .page(String(p[..<dot]).lowercased(), String(p[p.index(after: dot)...]))
    }

    func entityIndex(_ sec: String, _ name: String) -> Int? {
        lists[sec]?.firstIndex { $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    }

    func value(_ path: String) -> String {
        switch Self.parse(path) {
        case .page(let s, let k)?: return pages[s]?[k] ?? ""
        case .entity(let s, let n, let k?)?: return entityIndex(s, n).flatMap { lists[s]?[$0].fields[k] } ?? ""
        default: return ""
        }
    }

    /// Returns a readable label of what changed, or nil when nothing did.
    @discardableResult
    mutating func set(_ path: String, _ value: String) -> String? {
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        switch Self.parse(path) {
        case .page(let s, let k)?:
            guard Workflow.section(s) != nil, !k.isEmpty else { return nil }
            if pages[s]?[k] == v { return nil }
            if v.isEmpty { pages[s]?[k] = nil } else { pages[s, default: [:]][k] = v }
            return Workflow.label(s, k)
        case .entity(let s, let n, let k)?:
            guard Workflow.section(s)?.isList == true, !n.isEmpty else { return nil }
            let i: Int
            if let found = entityIndex(s, n) { i = found } else { lists[s, default: []].append(Entity(name: n)); i = lists[s]!.count - 1 }
            guard let k else { return n }
            if lists[s]![i].fields[k] == v { return nil }
            lists[s]![i].fields[k] = v.isEmpty ? nil : v
            return "\(n): \(Workflow.label(s, k))"
        case nil: return nil
        }
    }

    mutating func remove(_ path: String) -> String? {
        guard case .entity(let s, let n, nil)? = Self.parse(path), let i = entityIndex(s, n) else { return nil }
        lists[s]?.remove(at: i)
        return "removed \(n)"
    }

    mutating func rename(_ path: String, to new: String) -> String? {
        guard case .entity(let s, let n, _)? = Self.parse(path), let i = entityIndex(s, n), !new.isEmpty else { return nil }
        lists[s]![i].name = new
        return "\(n) → \(new)"
    }

    var isEmpty: Bool { pages.values.allSatisfy { $0.isEmpty } && lists.values.allSatisfy { $0.isEmpty } }

    /// Share of required fields that are filled, 0…1, for one phase.
    func progress(_ phase: String) -> Double {
        var need = 0, have = 0
        for sec in Workflow.sections(in: phase) {
            let req = sec.fields.filter(\.required)
            if sec.isList {
                let es = lists[sec.id] ?? []
                need += max(sec.minEntries, 1) * req.count
                for e in es.prefix(max(sec.minEntries, 1)) { have += req.filter { !(e.fields[$0.key] ?? "").isEmpty }.count }
            } else {
                need += req.count
                have += req.filter { !(pages[sec.id]?[$0.key] ?? "").isEmpty }.count
            }
        }
        return need == 0 ? 1 : Double(have) / Double(need)
    }

    func allText() -> [(path: String, text: String)] {
        var out: [(String, String)] = []
        for (s, f) in pages { for (k, v) in f { out.append(("\(s).\(k)", v)) } }
        for (s, es) in lists { for e in es { out.append(("\(s)/\(e.name)", e.name)); for (k, v) in e.fields { out.append(("\(s)/\(e.name).\(k)", v)) } } }
        return out
    }
}

// MARK: - The conversation

struct AskOption: Codable, Hashable { var label: String; var description: String = ""; var recommended: Bool? = nil }

struct Ask: Codable, Hashable {
    var header: String = ""
    var question: String
    var multi: Bool? = false
    var options: [AskOption] = []
}

struct ChatMessage: Codable, Identifiable, Hashable {
    enum Role: String, Codable { case author, claude, note }
    var id = UUID()
    var role: Role
    var text: String
    var changes: [String] = []
    var ask: Ask? = nil
    var answered = false
    var date = Date()
}

struct Finding: Codable, Identifiable, Hashable {
    enum Status: String, Codable { case open, fixed, skipped }
    var id: String
    var severity: Int            // 2 blocker, 1 major, 0 minor
    var area: String
    var path: String = ""
    var title: String
    var problem: String
    var fix: String
    var status: Status = .open
    var severityName: String { ["minor", "major", "blocker"][max(0, min(2, severity))] }
}

enum Stage: String, Codable { case planning, checking, finetune, done }

struct Project: Codable {
    var version = 2
    var title = ""
    var idea = ""
    var created = Date()
    var modified = Date()
    var messages: [ChatMessage] = []
    var bible = Bible()
    var phaseStatus: [String: String] = [:]     // "active" | "done"
    var sessionID: String? = nil
    var stage: Stage = .planning
    var findings: [Finding] = []
    var checkSummary: String? = nil
    var pendingEdits: [String] = []

    var displayTitle: String {
        let t = bible.value("serial.title")
        if !t.isEmpty { return t.components(separatedBy: CharacterSet(charactersIn: "\n(")).first!.trimmingCharacters(in: .whitespaces) }
        return title.isEmpty ? "Untitled novel" : title
    }
    var currentPhase: String? { Workflow.phases.first { phaseStatus[$0.id] != "done" }?.id }
    var openFindings: [Finding] { findings.filter { $0.status == .open } }
}
