import Foundation
import SwiftUI

// MARK: - One open novel: the chat with Claude, the bible it fills, and the final check

@MainActor
final class Planner: ObservableObject {
    @Published var project: Project
    @Published var live = ""                 // Claude's reply as it streams in
    @Published var earlyAsk: Ask?            // the card, as soon as it is complete, while the bible ops still stream
    private var queued: (picked: [Int], text: String)?   // an answer given to the early card before the turn finished
    @Published var busy = false
    @Published var error: String?
    @Published var checking: [String: String] = [:]   // area title → "running" | "done" | "failed"
    let folder: URL

    private var proc: ChatProcess?
    private var lastPayload: String?
    private var retried = false

    init(project: Project, folder: URL) { self.project = project; self.folder = folder }

    // MARK: Lifecycle

    func begin() {
        if project.messages.isEmpty {
            project.messages.append(ChatMessage(role: .claude, text: "Hi! Let's plan your novel together. I'll ask one thing at a time, offer a few ideas each step, and write everything into the story bible as we go. When we're through, I check the whole bible against the Writer's Reference and we fine-tune what's missing.",
                                                ask: Ask(header: "Your idea", question: "What story do you have in mind? A sentence or a whole page, rough is fine.", options: [
                                                    AskOption(label: "No idea yet: pitch me some", description: "I'll offer four very different premises to start from."),
                                                ])))
            save()
        } else if project.sessionID == nil, !project.messages.contains(where: { $0.ask != nil && !$0.answered }) {
            // Brought over from an older version: Claude picks up the plan by itself.
            turn("Pick up this plan: say in one or two sentences where it stands and what's strongest so far, then continue with the first unfinished phase.")
            return
        } else if project.stage == .checking {
            project.stage = .planning     // a check interrupted by quitting: run it again
            runCheck()
        }
        warmUp()
        autopilot()
    }

    func close() { save(); proc?.stop(); proc = nil }

    /// Starts Claude in the background as soon as a novel opens, so the first answer doesn't wait for the start-up.
    private func warmUp() {
        guard proc == nil, project.sessionID != nil || !project.messages.isEmpty else { return }
        try? startProcess()
    }

    private func startProcess(forceFresh: Bool = false) throws {
        proc?.stop()
        let resume = project.sessionID != nil && !forceFresh
        let id = resume ? project.sessionID! : UUID().uuidString.lowercased()
        let p = ChatProcess(sessionID: id, resume: resume, system: Prompts.system(bans: project.bible.value("style.bans"))) { [weak self] ev in
            Task { @MainActor in self?.handle(ev) }
        }
        try p.start()
        proc = p
        if !resume { pendingFresh = true }
    }
    private var pendingFresh = false

    // MARK: What the author does

    /// The author picked options on a card and/or wrote something.
    func answer(_ msgID: UUID, picked: [Int], text: String) {
        guard let i = project.messages.firstIndex(where: { $0.id == msgID }), let ask = project.messages[i].ask else { return send(text) }
        let chosen = picked.sorted().compactMap { ask.options.indices.contains($0) ? ask.options[$0] : nil }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !chosen.isEmpty || !t.isEmpty else { return }
        project.messages[i].answered = true

        // The very first card: the author's idea, or a request for pitches.
        if project.idea.isEmpty && project.sessionID == nil && project.bible.isEmpty {
            if chosen.isEmpty || !t.isEmpty { project.idea = t }
            let show = chosen.isEmpty ? t : chosen.map(\.label).joined(separator: ", ") + (t.isEmpty ? "" : "\n\(t)")
            project.messages.append(ChatMessage(role: .author, text: show))
            let start = project.idea.isEmpty
                ? "[START] The author has no idea yet. Start P0 by pitching four very different, concrete premises for a fantasy web novel (each a distinct genre and reader payout), recommended first."
                : "[START] THE AUTHOR'S IDEA (the starting point; keep everything they said and build on it): \(project.idea)\nBegin with P0."
            return turn(start)
        }

        var shown = chosen.map(\.label).joined(separator: " + ")
        if !t.isEmpty { shown += shown.isEmpty ? t : "\n\(t)" }
        project.messages.append(ChatMessage(role: .author, text: shown))
        var m = "[ANSWER] to “\(ask.question)”:"
        if !chosen.isEmpty { m += " picked " + chosen.map { "“\($0.label)” (\($0.description))" }.joined(separator: " + ") + "." }
        if !t.isEmpty { m += chosen.isEmpty ? " In their own words: \(t)" : " Their note: \(t)" }
        turn(m)
    }

    /// Plain chat message from the composer.
    func send(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        if let last = project.messages.lastIndex(where: { $0.ask != nil && !$0.answered }) {
            return answer(project.messages[last].id, picked: [], text: t)
        }
        project.messages.append(ChatMessage(role: .author, text: t))
        turn(t)
    }

    /// The author answered the card while Claude was still writing the bible: sent as soon as the turn is done.
    func queueAnswer(picked: [Int], text: String) { queued = (picked, text) }
    var hasQueued: Bool { queued != nil }

    /// Claude's last reply came without a card: nudge it on.
    var needsNudge: Bool {
        guard !busy, project.stage == .planning || project.stage == .finetune, let m = project.messages.last else { return false }
        return m.role == .claude && m.ask == nil
    }
    func goOn() {
        project.messages.append(ChatMessage(role: .author, text: "Go on"))
        turn("Go on with the plan: ask the next question as a card.")
    }

    func more(_ msgID: UUID, steer: String = "") {
        guard let i = project.messages.firstIndex(where: { $0.id == msgID }), let ask = project.messages[i].ask else { return }
        project.messages[i].answered = true
        project.messages.append(ChatMessage(role: .note, text: "Asked for other ideas" + (steer.isEmpty ? "" : ": \(steer)")))
        turn("[MORE] for “\(ask.question)”. Last options were: \(ask.options.map(\.label).joined(separator: "; "))." + (steer.isEmpty ? "" : " Steer: \(steer)"))
    }

    func decide(_ msgID: UUID) {
        guard let i = project.messages.firstIndex(where: { $0.id == msgID }), let ask = project.messages[i].ask else { return }
        project.messages[i].answered = true
        project.messages.append(ChatMessage(role: .note, text: "Let Claude decide"))
        turn("[YOU DECIDE] for “\(ask.question)”.")
    }

    func goto(_ phase: PhaseDef) {
        guard !busy, project.stage == .planning || project.stage == .done else { return }
        closeOpenAsks()
        project.messages.append(ChatMessage(role: .note, text: "Switched to \(phase.title)"))
        turn("[GOTO \(phase.id)] The author wants to work on \(phase.title) now.")
    }

    /// A hand edit in the bible panel. Claude hears about it with the next message.
    func edit(_ path: String, _ value: String) {
        guard project.bible.set(path, value) != nil else { return }
        if !project.pendingEdits.contains(path) { project.pendingEdits.append(path) }
        if path == "serial.title" { project.title = project.displayTitle }
        save()
    }

    func retry() {
        guard let p = lastPayload, !busy else { return }
        error = nil
        turn(p, isRetry: true)
    }

    private func closeOpenAsks() {
        for i in project.messages.indices where project.messages[i].ask != nil && !project.messages[i].answered { project.messages[i].answered = true }
    }

    // MARK: One turn

    private func turn(_ payload: String, isRetry: Bool = false) {
        guard !busy else { return }
        closeOpenAsks()
        error = nil; live = ""; busy = true; earlyAsk = nil; queued = nil
        if !isRetry { retried = false }
        lastPayload = payload
        do {
            if proc == nil || proc?.running == false { try startProcess() }
        } catch {
            busy = false; self.error = error.localizedDescription; return
        }
        var m = ""
        if pendingFresh {
            if project.sessionID == nil {
                project.sessionID = proc?.sessionID
                if !payload.hasPrefix("[START]") { m += seed() }
            } else {
                project.sessionID = proc?.sessionID
                m += seed()
            }
            pendingFresh = false
        }
        if !project.pendingEdits.isEmpty {
            m += "[EDITED] The author changed by hand (canon now):\n" + project.pendingEdits.map { "- \($0): \(project.bible.value($0).isEmpty ? "(cleared)" : String(project.bible.value($0).prefix(600)))" }.joined(separator: "\n") + "\n\n"
            project.pendingEdits = []
        }
        m += payload
        m += "\n[STATUS] " + statusLine()
        save()
        turnStart = Date(); firstToken = nil
        proc?.send(m)
    }
    private var turnStart = Date()
    private var firstToken: Double?

    /// Everything a fresh session needs to pick up where the plan stands (new session, or a lost one).
    private func seed() -> String {
        var s = "[START] Continuing an existing plan (the earlier chat isn't available to you).\n"
        if !project.idea.isEmpty { s += "THE AUTHOR'S IDEA: \(project.idea)\n" }
        s += project.bible.isEmpty ? "The bible is empty.\n" : "THE BIBLE SO FAR (with paths):\n\(Export.markdown(project, forCheck: true))\n"
        let recent = project.messages.suffix(8).filter { $0.role != .note }.map { "\($0.role == .author ? "Author" : "You"): \($0.text.prefix(500))" + ($0.ask.map { " [asked: \($0.question)]" } ?? "") }
        if !recent.isEmpty { s += "LAST MESSAGES:\n" + recent.joined(separator: "\n") + "\n" }
        if project.stage == .finetune { s += findingsBlock() }
        return s + "\n"
    }

    private func statusLine() -> String {
        let ph = Workflow.phases.map { "\($0.id) \(project.phaseStatus[$0.id] ?? "open")" }.joined(separator: ", ")
        var s = "Phases: \(ph). Stage: \(project.stage.rawValue)."
        if project.stage == .finetune { s += " Open findings: " + (project.openFindings.map(\.id).joined(separator: ", ").nilIfEmpty ?? "none") + "." }
        return s
    }

    private func handle(_ ev: ChatProcess.Event) {
        switch ev {
        case .text(let t):
            guard busy else { return }
            if firstToken == nil { firstToken = Date().timeIntervalSince(turnStart) }
            live += t
            if earlyAsk == nil, live.contains("</ask>") { earlyAsk = Reply.parse(live).ask }
        case .done(let full):
            guard busy else { return }
            finish(full.isEmpty ? live : full)
        case .failed(let msg):
            guard busy else { return }
            busy = false; live = ""; earlyAsk = nil; queued = nil
            error = msg
        case .exited(let msg):
            proc = nil
            guard busy else { return }
            busy = false; live = ""
            // A session that can't be resumed (cleared, other Mac): start a new one with the whole plan, once.
            if !retried, let p = lastPayload {
                retried = true
                do { try startProcess(forceFresh: true); turn(p, isRetry: true) } catch { self.error = error.localizedDescription }
            } else {
                error = msg
            }
        }
    }

    private func finish(_ raw: String) {
        let r = Reply.parse(raw)
        print(String(format: "[turn] first %.1fs total %.1fs ops %d ask %@ phases %@", firstToken ?? -1, Date().timeIntervalSince(turnStart), r.ops.count, r.ask == nil ? "no" : "yes", project.phaseStatus.description)); fflush(stdout)
        var changes: [String] = []
        var stageDone = false
        for op in r.ops {
            switch op.op {
            case "set":
                if let c = project.bible.set(op.path, op.value) { changes.append(c) }
                if op.path == "serial.title" { project.title = project.displayTitle }
            case "remove": if let c = project.bible.remove(op.path) { changes.append(c) }
            case "rename": if let c = project.bible.rename(op.path, to: op.value) { changes.append(c) }
            case "phase":
                let id = op.path.uppercased()
                if Workflow.phase(id) != nil {
                    if op.value == "done" || project.phaseStatus[id] != "done" { project.phaseStatus[id] = op.value == "done" ? "done" : "active" }
                }
            case "resolve":
                if let i = project.findings.firstIndex(where: { $0.id.caseInsensitiveCompare(op.path) == .orderedSame }) {
                    project.findings[i].status = op.value == "skipped" ? .skipped : .fixed
                }
            case "stage": if op.path == "done" || op.value == "done" { stageDone = true }
            default: break
            }
        }
        var seen = Set<String>()
        changes = changes.filter { seen.insert($0).inserted }
        project.messages.append(ChatMessage(role: .claude, text: r.text, changes: changes, ask: r.ask))
        if r.ask == nil && r.text.isEmpty && !raw.isEmpty {
            project.messages[project.messages.count - 1].text = raw   // couldn't be read: show it as it came
        }
        live = ""; busy = false; earlyAsk = nil
        project.modified = Date()
        save()
        if let q = queued, let m = project.messages.last, m.ask != nil {
            queued = nil
            answer(m.id, picked: q.picked, text: q.text)
            return
        }

        // The plan is complete: run the final check by itself.
        if project.stage == .planning, project.phaseStatus["P8"] == "done", r.ask == nil { runCheck() }
        if project.stage == .finetune && (stageDone || (project.openFindings.isEmpty && r.ask == nil)) { finishFineTune() }
        autopilot()
    }

    /// Test only (LOREWRIGHT_AUTOPILOT=1): answers every card with the recommended option, so a whole plan runs unattended.
    private var autoTurns = 0
    private func autopilot() {
        guard ProcessInfo.processInfo.environment["LOREWRIGHT_AUTOPILOT"] != nil, autoTurns < 150, !busy, let m = project.messages.last else { return }
        if m.role == .claude, m.ask == nil, project.stage == .planning || project.stage == .finetune {
            autoTurns += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in self.goOn() }
            return
        }
        guard let a = m.ask, !m.answered else { return }
        autoTurns += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
            if a.options.isEmpty { answer(m.id, picked: [], text: "You decide.") }
            else { answer(m.id, picked: [a.options.firstIndex { $0.recommended == true } ?? 0], text: "") }
        }
    }

    // MARK: The final check (Writer's Reference) → fine-tuning

    func runCheck() {
        guard !busy, project.stage != .checking else { return }
        closeOpenAsks()
        project.stage = .checking
        project.messages.append(ChatMessage(role: .note, text: "Final check: testing the whole bible against the Writer's Reference (magic, world & politics, story & cast, coherence & names)."))
        save()
        let bible = Export.markdown(project, forCheck: true)
        let areas = Prompts.areas
        checking = Dictionary(uniqueKeysWithValues: areas.map { ($0.title, "running") })
        busy = true
        Task {
            var found: [Finding] = OfflineCheck.run(project)
            var works: [String] = []
            await withTaskGroup(of: (Prompts.Area, String?).self) { g in
                for a in areas {
                    g.addTask { (a, try? await Claude.once(system: Prompts.checkSystem, prompt: Prompts.checkPrompt(a, bible: bible), schema: Prompts.checkSchema)) }
                }
                for await (a, raw) in g {
                    guard let raw, let o = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any] else { checking[a.title] = "failed"; continue }
                    checking[a.title] = "done"
                    if let w = o["works"] as? String, !w.isEmpty { works.append("**\(a.title):** \(w)") }
                    for f in (o["findings"] as? [[String: Any]]) ?? [] {
                        let sev = ["blocker": 2, "major": 1][f["severity"] as? String ?? ""] ?? 0
                        found.append(Finding(id: "", severity: sev, area: a.title, path: f["path"] as? String ?? "", title: f["title"] as? String ?? "", problem: f["problem"] as? String ?? "", fix: f["fix"] as? String ?? ""))
                    }
                }
            }
            busy = false
            let failed = checking.filter { $0.value == "failed" }.map(\.key)
            found.sort { $0.severity > $1.severity }
            for i in found.indices { found[i].id = "I\(i + 1)" }
            project.findings = found
            project.checkSummary = works.joined(separator: "\n")
            var text = found.isEmpty ? "The check found nothing that needs fixing." :
                "The check found \(found.count) point\(found.count == 1 ? "" : "s"): \(found.filter { $0.severity == 2 }.count) blocker, \(found.filter { $0.severity == 1 }.count) major, \(found.filter { $0.severity == 0 }.count) minor. Claude fixes the small ones itself and asks you only about the ones that change the story."
            if !failed.isEmpty { text += "\n(\(failed.joined(separator: ", ")) couldn't be checked this time. You can run the check again later.)" }
            if !works.isEmpty { text += "\n\nWhat already works:\n" + works.joined(separator: "\n") }
            project.messages.append(ChatMessage(role: .note, text: text))
            if found.isEmpty { project.stage = .done; save(); return }
            project.stage = .finetune
            save()
            let minor = found.filter { $0.severity == 0 }.map(\.id)
            var ft = "[FINE-TUNE] The final check against the Writer's Reference is back.\n" + findingsBlock()
            ft += minor.isEmpty ? "" : "Step 1, in this reply: fix \(minor.joined(separator: ", ")) yourself (plus any other finding with an obvious answer or that duplicates another), write the fixes and resolve them. "
            ft += "Then ask about the most important remaining finding."
            turn(ft)
        }
    }

    private func findingsBlock() -> String {
        "FINDINGS (id, severity, area, path: problem → suggested fix):\n" + project.openFindings.map { "- \($0.id) [\($0.severityName)] \($0.area), \($0.path.isEmpty ? "general" : $0.path): \($0.title). \($0.problem) → \($0.fix)" }.joined(separator: "\n") + "\n"
    }

    func skipFinding(_ f: Finding) {
        guard let i = project.findings.firstIndex(of: f) else { return }
        project.findings[i].status = .skipped
        save()
    }

    private func finishFineTune() {
        for i in project.findings.indices where project.findings[i].status == .open { project.findings[i].status = .skipped }
        project.stage = .done
        let rest = OfflineCheck.run(project).filter { $0.severity > 0 }
        project.messages.append(ChatMessage(role: .note, text: rest.isEmpty
            ? "The story bible is complete. It's saved as “Story Bible.md” in the novel's folder."
            : "Fine-tuning is done. Still open: " + rest.prefix(5).map(\.title).joined(separator: "; ") + ". The bible is saved as “Story Bible.md”."))
        save()
    }

    // MARK: Saving

    func save() {
        project.modified = Date()
        Library.save(project, to: folder)
    }
}

// MARK: - Reading Claude's reply: message text, <bible> ops and an <ask> card

struct Reply {
    struct Op { var op: String; var path: String; var value: String }
    var text: String
    var ops: [Op]
    var ask: Ask?

    static func block(_ raw: String, _ tag: String) -> (body: String, range: Range<String.Index>)? {
        guard let a = raw.range(of: "<\(tag)>") else { return nil }
        if let b = raw.range(of: "</\(tag)>", range: a.upperBound..<raw.endIndex) { return (String(raw[a.upperBound..<b.lowerBound]), a.lowerBound..<b.upperBound) }
        return (String(raw[a.upperBound...]), a.lowerBound..<raw.endIndex)
    }

    static func jsonObject(_ s: String) -> Any? {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("```") { t = t.components(separatedBy: "\n").dropFirst().joined(separator: "\n"); if t.hasSuffix("```") { t = String(t.dropLast(3)) } }
        var tries = [t]
        // Stray text around the JSON (a closing tag, a word): keep only the outermost [...] or {...}.
        for (open, close) in [("[", "]"), ("{", "}")] {
            if let a = t.firstIndex(of: Character(open)), let b = t.lastIndex(of: Character(close)), a < b { tries.append(String(t[a...b])) }
        }
        for c in tries {
            if let o = try? JSONSerialization.jsonObject(with: Data(c.utf8)) { return o }
            // Raw line breaks inside strings are the most common slip.
            if let o = try? JSONSerialization.jsonObject(with: Data(c.replacingOccurrences(of: "\n", with: "\\n").utf8)) { return o }
        }
        return nil
    }

    static func parse(_ raw: String) -> Reply {
        var ops: [Op] = []
        var ask: Ask?
        if let b = block(raw, "bible"), let arr = jsonObject(b.body) as? [[String: Any]] {
            ops = arr.compactMap { o in
                guard let op = o["op"] as? String else { return nil }
                return Op(op: op, path: (o["path"] as? String) ?? "", value: o["value"].map { "\($0)" } ?? "")
            }
        }
        if let b = block(raw, "ask"), let obj = jsonObject(b.body), let d = try? JSONSerialization.data(withJSONObject: obj),
           var a = try? JSONDecoder().decode(Ask.self, from: d), !a.question.isEmpty {
            a.options = Array(a.options.prefix(4))
            ask = a
        }
        // The message is what comes before the blocks; anything after them is dropped (the format allows nothing there).
        var text = raw
        for tag in ["<ask>", "<bible>"] { if let r = text.range(of: tag) { text = String(text[..<r.lowerBound]) } }
        return Reply(text: text.trimmingCharacters(in: .whitespacesAndNewlines), ops: ops, ask: ask)
    }

    /// What can be shown while the reply streams: the message text, without the blocks and without a half-written tag.
    static func visible(_ live: String) -> String {
        var t = live
        for tag in ["<bible", "<ask"] { if let r = t.range(of: tag) { t = String(t[..<r.lowerBound]) } }
        if let lt = t.lastIndex(of: "<") {
            let tail = String(t[lt...])
            if "<bible>".hasPrefix(tail) || "<ask>".hasPrefix(tail) { t = String(t[..<lt]) }
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }
