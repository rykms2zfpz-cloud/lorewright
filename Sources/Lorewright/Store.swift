import Foundation
import SwiftUI

struct Entry: Codable, Identifiable, Hashable {
    var id = UUID()
    var name = ""
    var values: [String: String] = [:]
}

struct TextStats: Codable, Hashable {
    var words = 0, sentences = 0
    var avgSentence = 0.0, sdSentence = 0.0, shortShare = 0.0, longShare = 0.0
    var avgParagraph = 0.0, dialogueShare = 0.0
    var adverbsPer1k = 0.0, dashPer1k = 0.0, semicolonPer1k = 0.0, exclaimPer1k = 0.0, questionPer1k = 0.0, firstPersonPer1k = 0.0
}

struct SampleInfo: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var source: String
    var stats: TextStats
    var excerpts: [String]
}

struct Issue: Identifiable, Codable, Hashable {
    var id = UUID()
    var level: Int            // 0 info, 1 warning, 2 error
    var place: String
    var text: String
    var stepID: String? = nil
    var fromClaude = false
}

struct Project: Codable {
    var title: String
    var created = Date()
    var entries: [String: [Entry]] = [:]
    var samples: [SampleInfo] = []
    var claudeReview: [Issue] = []
    var sealed = false

    init(title: String) { self.title = title }

    /// Missing keys fall back to defaults, so projects saved by older or newer versions always open.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Untitled Novel"
        created = try c.decodeIfPresent(Date.self, forKey: .created) ?? Date()
        entries = try c.decodeIfPresent([String: [Entry]].self, forKey: .entries) ?? [:]
        samples = try c.decodeIfPresent([SampleInfo].self, forKey: .samples) ?? []
        claudeReview = try c.decodeIfPresent([Issue].self, forKey: .claudeReview) ?? []
        sealed = try c.decodeIfPresent(Bool.self, forKey: .sealed) ?? false
    }
}

struct FieldRef: Hashable {
    var step: String
    var entry: UUID
    var key: String
}

struct Suggestion: Identifiable {
    let id = UUID()
    var title: String
    var text: String
    var why: String
    var opinion: String? = nil
    var tells = 0
}

struct ProposalItem: Identifiable {
    let id = UUID()
    var ref: FieldRef
    var label: String
    var old: String
    var new: String
    var include = true
}

struct MuseMessage: Identifiable { let id = UUID(); var mine: Bool; var text: String }

/// Claude's four ideas for one field plus Siri's pitch. Cached per field so going back costs nothing.
struct IdeaSet {
    var items: [Suggestion] = []
    var busy = false
    var error: String?
    var steer = ""
    var siri: String?
    var siriPick: Int?
    var siriBusy = false
}

/// A heads-up on an answer that strays from how the genre and the research usually do it, or clashes with canon.
struct AnswerNote: Equatable {
    var level: Int          // 1 unusual (fine if intended), 2 clashes with canon or breaks a craft rule
    var text: String
    var usual = ""          // how it's normally done
    var offline = false     // found by Lorewright's own checks, not Claude
}

/// The entry's name is asked like any other field in the guided flow.
let nameKey = "_name"

@MainActor
final class ProjectStore: ObservableObject {
    // Persistence
    static let home: URL = {
        if let h = ProcessInfo.processInfo.environment["LOREWRIGHT_HOME"], !h.isEmpty { return URL(fileURLWithPath: h) }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/Lorewright")
    }()
    @Published var project: Project? { didSet { scheduleSave() } }
    @Published var projectDir: URL?
    @Published var projectList: [URL] = []

    // Navigation / UI
    @Published var selectedStep = "concept"
    @Published var selectedEntry: [String: UUID] = [:]
    @Published var toast: String?
    @Published var showMuse = UserDefaults.standard.object(forKey: "showMuse") as? Bool ?? true { didSet { UserDefaults.standard.set(showMuse, forKey: "showMuse") } }
    @Published var showSettings = false

    // Brainstorm popups
    @Published var activeRef: FieldRef?     // which popover is open
    @Published var ideasRef: FieldRef?      // which field the popover suggestions belong to
    @Published var ideaSets: [FieldRef: IdeaSet] = [:]
    @Published var answerNotes: [FieldRef: AnswerNote] = [:]
    @Published var checkingRefs: Set<FieldRef> = []
    @Published var recentNoteRef: FieldRef?
    @Published var guideKey: [String: String] = [:]   // step id -> field key the guide is on
    @Published var guideDone: [String: Bool] = [:]    // step id -> guide shows the "step finished" card
    @Published var holes: [FieldRef: String] = [:]
    @Published var holesBusy = false
    @Published var proposals: [ProposalItem] = []
    @Published var proposalTitle = ""
    @Published var busyLabel: String?
    @Published var museMessages: [MuseMessage] = []
    @Published var museBusy = false
    @Published var offlineIssues: [Issue] = []
    @Published var exported: [URL] = []
    @Published var voiceText = ""
    @Published var voiceStats: TextStats?

    private var saveTask: Task<Void, Never>?

    init() { refreshList() }

    // MARK: projects
    func refreshList() {
        let fm = FileManager.default
        try? fm.createDirectory(at: Self.home, withIntermediateDirectories: true)
        let dirs = (try? fm.contentsOfDirectory(at: Self.home, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        projectList = dirs.filter { fm.fileExists(atPath: $0.appendingPathComponent("project.json").path) }
            .sorted { (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast >
                      (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
    }

    func create(title: String) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = clean.isEmpty ? "Untitled Novel" : clean
        var dir = Self.home.appendingPathComponent(name.replacingOccurrences(of: "/", with: "-"))
        var n = 2
        while FileManager.default.fileExists(atPath: dir.path) { dir = Self.home.appendingPathComponent("\(name) \(n)"); n += 1 }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        projectDir = dir
        project = Project(title: name)
        selectedStep = Schema.steps.first?.id ?? "concept"
        flushSave()
        refreshList()
    }

    func open(_ dir: URL) {
        guard let d = try? Data(contentsOf: dir.appendingPathComponent("project.json")),
              let p = try? JSONDecoder.iso.decode(Project.self, from: d) else { toast = "Couldn't read that project."; return }
        projectDir = dir
        project = p
        selectedStep = Schema.steps.first?.id ?? "concept"
        holes = [:]; ideaSets = [:]; answerNotes = [:]; guideKey = [:]; guideDone = [:]; offlineIssues = []; museMessages = []
    }

    func close() { flushSave(); project = nil; projectDir = nil; refreshList() }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 700_000_000)
            if !Task.isCancelled { self?.flushSave() }
        }
    }

    func flushSave() {
        guard let p = project, let dir = projectDir else { return }
        let enc = JSONEncoder.iso
        if let d = try? enc.encode(p) { try? d.write(to: dir.appendingPathComponent("project.json"), options: .atomic) }
    }

    // MARK: entries and values
    func entries(_ step: String) -> [Entry] {
        let e = project?.entries[step] ?? []
        return e
    }

    func ensureEntry(_ step: StepDef) {
        guard project != nil else { return }
        if (project?.entries[step.id] ?? []).isEmpty, !step.fields.isEmpty {
            project?.entries[step.id] = [Entry(name: step.repeating ? "" : step.title)]
        }
        if step.repeating, selectedEntry[step.id] == nil || !(entries(step.id).contains { $0.id == selectedEntry[step.id] }) {
            selectedEntry[step.id] = entries(step.id).first?.id
        }
    }

    func currentEntry(_ step: StepDef) -> Entry? {
        let list = entries(step.id)
        return list.first { $0.id == selectedEntry[step.id] } ?? list.first
    }

    func addEntry(_ step: StepDef) {
        let e = Entry()
        project?.entries[step.id, default: []].append(e)
        selectedEntry[step.id] = e.id
    }

    func deleteEntry(_ step: StepDef, _ id: UUID) {
        project?.entries[step.id]?.removeAll { $0.id == id }
        selectedEntry[step.id] = entries(step.id).first?.id
    }

    var suggestions: [Suggestion] { ideasRef.flatMap { ideaSets[$0]?.items } ?? [] }
    var ideasBusy: Bool { ideasRef.flatMap { ideaSets[$0]?.busy } ?? false }
    var ideasError: String? { ideasRef.flatMap { ideaSets[$0]?.error } }

    func value(_ r: FieldRef) -> String {
        guard let e = project?.entries[r.step]?.first(where: { $0.id == r.entry }) else { return "" }
        return r.key == nameKey ? e.name : e.values[r.key] ?? ""
    }

    func setValue(_ r: FieldRef, _ v: String) {
        guard let i = project?.entries[r.step]?.firstIndex(where: { $0.id == r.entry }) else { return }
        if r.key == nameKey { project?.entries[r.step]?[i].name = v.trimmingCharacters(in: .whitespacesAndNewlines); return }
        project?.entries[r.step]?[i].values[r.key] = v
        if holes[r] != nil, wordCount(v) > 6 { holes[r] = nil }
        if answerNotes[r] != nil { answerNotes[r] = nil }
    }

    func binding(_ r: FieldRef) -> Binding<String> {
        Binding(get: { self.value(r) }, set: { self.setValue(r, $0) })
    }

    func setName(_ step: String, _ id: UUID, _ v: String) {
        guard let i = project?.entries[step]?.firstIndex(where: { $0.id == id }) else { return }
        project?.entries[step]?[i].name = v
    }

    func nameBinding(_ step: String, _ id: UUID) -> Binding<String> {
        Binding(get: { self.entries(step).first { $0.id == id }?.name ?? "" }, set: { self.setName(step, id, $0) })
    }

    // MARK: progress
    func isFilled(_ f: FieldDef, _ text: String) -> Bool {
        let w = wordCount(text)
        return f.long ? w >= 6 : w >= 1
    }

    /// 0...1 over required fields of all entries (a repeating step also needs its minimum entry count).
    func progress(_ step: StepDef) -> Double {
        if step.fields.isEmpty { return 0 }
        let req = step.fields.filter(\.required)
        let list = entries(step.id)
        if !step.repeating {
            guard let e = list.first, !req.isEmpty else { return 0 }
            return Double(req.filter { isFilled($0, e.values[$0.key] ?? "") }.count) / Double(req.count)
        }
        let target = max(step.minEntries, 1)
        let slots = max(list.count, target)
        var got = 0.0
        for i in 0..<slots {
            guard i < list.count else { continue }
            let e = list[i]
            let ok = req.filter { isFilled($0, e.values[$0.key] ?? "") }.count + (e.name.isEmpty ? 0 : 1)
            got += Double(ok) / Double(req.count + 1)
        }
        if step.minEntries == 0 && list.isEmpty { return 0 }
        return min(1, got / Double(slots))
    }

    func isComplete(_ step: StepDef) -> Bool {
        if !step.special.isEmpty && step.fields.isEmpty { return false }
        if step.minEntries == 0 && step.repeating && entries(step.id).isEmpty { return false }
        return progress(step) >= 0.999
    }

    var contentSteps: [StepDef] { Schema.steps.filter { !$0.fields.isEmpty } }
    var overallProgress: Double {
        let s = contentSteps.filter { !($0.minEntries == 0 && $0.repeating) }
        return s.isEmpty ? 0 : s.map { progress($0) }.reduce(0, +) / Double(s.count)
    }
    var nextStep: StepDef? {
        Schema.steps.first { !$0.fields.isEmpty && !isComplete($0) && !($0.minEntries == 0 && $0.repeating) }
    }

    func say(_ s: String) {
        toast = s
        Task { try? await Task.sleep(nanoseconds: 4_000_000_000); if toast == s { toast = nil } }
    }
}

func wordCount(_ s: String) -> Int { s.split { $0.isWhitespace || $0.isNewline }.count }

extension JSONEncoder { static var iso: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]; return e } }
extension JSONDecoder { static var iso: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d } }
