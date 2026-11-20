import Foundation
import AppKit

// MARK: - Where novels live: ~/Documents/Lorewright/<Novel>/lorewright.json (+ "Story Bible.md")

struct NovelRef: Identifiable, Hashable {
    var id: URL { folder }
    var folder: URL
    var title: String
    var idea: String
    var modified: Date
    var progress: Double
    var stage: Stage
    var legacy: Bool
}

@MainActor
final class Library: ObservableObject {
    @Published var novels: [NovelRef] = []
    @Published var open: Planner?

    static let root: URL = {
        if let h = ProcessInfo.processInfo.environment["LOREWRIGHT_HOME"], !h.isEmpty { return URL(fileURLWithPath: h) }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/Lorewright")
    }()

    static let fileName = "lorewright.json"

    init() { reload() }

    func reload() {
        let fm = FileManager.default
        try? fm.createDirectory(at: Self.root, withIntermediateDirectories: true)
        var out: [NovelRef] = []
        for d in (try? fm.contentsOfDirectory(at: Self.root, includingPropertiesForKeys: nil)) ?? [] {
            if let p = Self.load(d) {
                let prog = Self.progress(p)
                out.append(NovelRef(folder: d, title: p.displayTitle, idea: p.idea, modified: p.modified, progress: prog, stage: p.stage, legacy: false))
            } else if fm.fileExists(atPath: d.appendingPathComponent("project.json").path) {
                out.append(NovelRef(folder: d, title: d.lastPathComponent, idea: "Made with an older Lorewright: opens as a new chat with everything it already had.", modified: (try? d.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast, progress: 0, stage: .planning, legacy: true))
            }
        }
        novels = out.sorted { $0.modified > $1.modified }
    }

    static func progress(_ p: Project) -> Double {
        var sum = 0.0
        for ph in Workflow.phases { sum += p.phaseStatus[ph.id] == "done" ? 1.0 : p.bible.progress(ph.id) * 0.9 }
        return sum / Double(Workflow.phases.count)
    }

    static func load(_ folder: URL) -> Project? {
        guard let d = try? Data(contentsOf: folder.appendingPathComponent(fileName)) else { return nil }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(Project.self, from: d)
    }

    static func save(_ p: Project, to folder: URL) {
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]; enc.dateEncodingStrategy = .iso8601
        guard let d = try? enc.encode(p) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? d.write(to: folder.appendingPathComponent(fileName), options: .atomic)
        try? Export.markdown(p).write(to: folder.appendingPathComponent("Story Bible.md"), atomically: true, encoding: .utf8)
    }

    func create() {
        var name = "New Novel", n = 2
        while FileManager.default.fileExists(atPath: Self.root.appendingPathComponent(name).path) { name = "New Novel \(n)"; n += 1 }
        let folder = Self.root.appendingPathComponent(name)
        let p = Project()
        Self.save(p, to: folder)
        openNovel(folder)
    }

    func openNovel(_ folder: URL) {
        open?.close()
        guard let p = Self.load(folder) ?? Self.importLegacy(folder) else { return }
        open = Planner(project: p, folder: folder)
        open?.begin()
    }

    func closeNovel() {
        open?.close()
        open = nil
        reload()
    }

    func trash(_ ref: NovelRef) {
        if open?.folder == ref.folder { closeNovel() }
        try? FileManager.default.trashItem(at: ref.folder, resultingItemURL: nil)
        reload()
    }

    /// Converts a novel made with Lorewright 0.x (fields per step) into the new bible. The old file stays as it was.
    static func importLegacy(_ folder: URL) -> Project? {
        guard let d = try? Data(contentsOf: folder.appendingPathComponent("project.json")),
              let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return nil }
        var p = Project()
        p.title = (o["title"] as? String) ?? ""
        p.idea = (o["spark"] as? String) ?? ""
        let map: [String: String] = ["concept": "genre", "cosmology": "world", "history": "world", "magic": "magic", "power": "magic", "system": "magic",
                                     "politics": "society", "society": "society", "culture": "society", "economy": "society", "factions": "factions",
                                     "characters": "characters", "cast": "characters", "plot": "plot", "arcs": "plot", "style": "style", "serial": "serial"]
        let premiseKeys: Set<String> = ["logline", "premise", "usp", "thematic_question", "themes", "hook"]
        for (step, list) in (o["entries"] as? [String: Any]) ?? [:] {
            guard let entries = list as? [[String: Any]] else { continue }
            let sec = map[step] ?? map.first { step.contains($0.key) }?.value ?? "world"
            for e in entries {
                let values = (e["values"] as? [String: String] ?? [:]).filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                if Workflow.section(sec)?.isList == true {
                    let name = (e["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "Unnamed"
                    for (k, v) in values { p.bible.set("\(sec)/\(name).\(k)", v) }
                    if values.isEmpty { p.bible.set("\(sec)/\(name)", "") }
                } else {
                    for (k, v) in values {
                        let target = sec == "genre" && premiseKeys.contains(k) ? "premise" : sec
                        let rename = ["premise": "premise.paragraph", "thematic_question": "premise.question", "themes": "premise.theme",
                                      "content_limits": "genre.limits", "pov_tense": "style.pov", "mice": "plot.series"]
                        p.bible.set(rename[k] ?? "\(target).\(k)", v)
                    }
                }
            }
        }
        if p.bible.isEmpty && p.idea.isEmpty { return p }
        p.messages = [ChatMessage(role: .note, text: "Brought over from the older Lorewright: your idea and everything you had filled in. Claude picks up from there.")]
        save(p, to: folder)
        return p
    }
}

extension NSWorkspace {
    func reveal(_ url: URL) { activateFileViewerSelecting([url]) }
}
