import Foundation

// MARK: - The planning session (Margin's approach, in Lorewright's shell)
//
// One Claude conversation per novel. Each turn is a short `claude -p` call with no tools, Lorewright's own system
// prompt, structured JSON out, and `--resume`, so the rules, the research and everything said before come from the
// prompt cache instead of being sent again. One turn records the author's answer, flags anything unusual and asks
// the next small question, so there is only ever one wait, and it is short.

enum PlanAI {
    static let schema = #"""
    {"type":"object","properties":{
      "react":{"type":"string"},
      "set":{"type":"array","items":{"type":"object","properties":{"key":{"type":"string"},"value":{"type":"string"}},"required":["key","value"]}},
      "flags":{"type":"array","items":{"type":"object","properties":{"key":{"type":"string"},"level":{"type":"string","enum":["unusual","conflict","guess"]},"note":{"type":"string"},"usual":{"type":"string"}},"required":["key","level","note"]}},
      "next":{"type":"object","properties":{"key":{"type":"string"},"problem":{"type":"string"},"question":{"type":"string"},"multi":{"type":"boolean"},
        "options":{"type":"array","items":{"type":"object","properties":{"title":{"type":"string"},"detail":{"type":"string"}},"required":["title","detail"]}}},
        "required":["key","question","options"]}
    },"required":["react","next"]}
    """#

    struct Reply: Decodable {
        struct KV: Decodable { var key: String; var value: String }
        struct Flag: Decodable { var key: String; var level: String; var note: String; var usual: String? }
        struct Next: Decodable { var key: String; var problem: String?; var question: String; var multi: Bool?; var options: [PlanOption] }
        var react: String
        var set: [KV]?
        var flags: [Flag]?
        var next: Next?
    }

    @MainActor static func system(_ store: ProjectStore) -> String {
        var s = """
        You are the author's brainstorming partner inside Lorewright, building the story bible of a fantasy web novel with them, one small decision at a time. \
        Talk like a sharp, warm co-writer sitting next to them: react to what they said, notice consequences and connections, get excited when it's earned, \
        and say honestly when an idea is weak. The app turns your JSON into cards and fills the bible itself, so be brief.

        TWO PHASES PER TOPIC (a topic = one page of the bible, or one character/place/faction entry).
        1. BRAINSTORM. Think freely, like a good writers' room. Offer the ideas that would make THIS story most exciting and readable, \
        grown from the author's idea and what is decided. No checklists and no rules narrow the ideas here: don't filter by research, conventions or \
        craft advice, and don't make anything strange for the sake of being strange. Good ideas are clear, concrete and usable: a reader should \
        get each one at once and want to read that book. Never raise a plausibility worry during brainstorming; only contradictions with decided canon \
        or guesses you had to make are flagged now.
        2. CHECK, when the app sends [CHECK] after the topic is discussed. Now test what was decided: does it hold together, does it fit the rest of \
        the bible, would it work for readers, and what does the research (sent with [CHECK]) say? Then fix together: one card per real problem, \
        fix options that keep what the author wanted.

        WORK IN SMALL STEPS. Every card asks ONE small, concrete question that settles one piece of one field, never the whole field at once \
        (for "Costs": first "What does a single use take from the caster?", later "Does the cost grow with power?"). Build each field up over \
        1-4 cards until it holds everything its hint asks for, then move to the next open field in the order the app lists. Start broad and simple; \
        details come later.

        Reply ONLY with JSON matching the schema. Inside text values never use straight double quotes: write “curly quotes” or 'single quotes' instead, so the JSON stays valid.
        - react: ≤40 words on the author's last answer: a consequence, a connection, enthusiasm or honest doubt. Empty on the first card of a step.
        - set: after an answer, the FULL updated bible text of each field it decided, as {key, value}: the field's earlier text merged with this answer, \
        concrete and specific, plain prose, usually 1-4 sentences. The author's comment wins over the option. Only keys of the current entry; "_name" is \
        the entry's name. Never set what the author hasn't decided, unless they asked you to decide or fill.
        - next: the next card. key = the field it belongs to ("" when every field of this entry is complete, or in the check when no problem is left). \
        question = one short question (≤20 words). problem = ≤35 words on why it matters for THIS story, tied to what is decided. \
        options = exactly 4 genuinely different directions, each title ≤8 words and detail 1-2 sentences (≤35 words) on what it is and what it gives the story. \
        All four must be ideas you'd honestly be happy to see in the book; the strongest first; at least one bold or surprising, but every one easy to picture \
        and use. Never generic, never variations of one idea, never contradicting what is decided. multi = true when options can be combined.
        - flags: brainstorm phase: only a contradiction with decided canon (level conflict) or a guess you had to make (level guess). \
        Check phase: every real problem, {key, level: unusual | conflict | guess, note ≤35 words (what's wrong, the risk, when it can still work), \
        usual ≤20 words (how it's normally done)}. Unusual choices can be great: only flag what would really trip up readers or the plot. Never guess silently.

        App messages: [START] the bible so far; [STEP] a new step with its fields; [EDITED] the author changed text by hand (canon now); \
        [ANSWER] picked options and/or a comment; [MORE] same question, fresh different options (follow the steer); [YOU DECIDE] pick the best option \
        yourself, set it, explain in react; [FILL] draft every open field of the entry from what is decided, flag each guess; [ASK] the author opened this field; \
        [CHECK] the topic is discussed: run the check (see above); [FIXING] you are fixing the check's problems: after the answer, \
        card on the next unresolved problem, or next.key "" when none is left.

        WORDING (applies to the bible text you write in set, never to which ideas you offer)
        \(Knowledge.section("ai-tells.md", prefix: "## G."))
        """
        let own = store.entries("style").first?.values["own_bans"] ?? ""
        if !own.isEmpty { s += "\nAlso avoid (author's list): \(own.prefix(500))" }
        let sb = store.styleBlock()
        if !sb.isEmpty { s += "\n\nTHE BOOK'S VOICE (any prose you write must match it)\n" + sb }
        return s
    }
}

extension ProjectStore {
    /// A new novel first asks what the author has in mind; nothing else is asked before that.
    var needsSpark: Bool {
        guard let p = project, p.spark == nil, p.planSession == nil else { return false }
        return !p.entries.values.contains { $0.contains { e in e.values.values.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } } }
    }

    func setSpark(_ idea: String) {
        project?.spark = idea.trimmingCharacters(in: .whitespacesAndNewlines)
        project?.planSession = nil; project?.planIntroduced = []; project?.planCard = nil; ideaSets = [:]
        selectedStep = Schema.steps.first?.id ?? "concept"
        guideKey = [:]; guideDone = [:]
        if let step = Schema.step(selectedStep) { ensureEntry(step); if let r = guideRef { planAsk(r) } }
    }

    /// Puts the last question back on screen after reopening, without a call.
    func restorePlanCard() {
        guard let c = project?.planCard, Schema.step(c.ref.step) != nil, entries(c.ref.step).contains(where: { $0.id == c.ref.entry }) else { return }
        ideaSets[c.ref] = IdeaSet(items: c.options.map { Suggestion(title: $0.title, text: $0.detail, why: "") }, question: c.question, problem: c.problem, react: c.react, multi: c.multi)
        selectedStep = c.ref.step
        selectedEntry[c.ref.step] = c.ref.entry
        guideKey[c.ref.step] = c.ref.key
    }

    // MARK: What the author does

    func planAsk(_ ref: FieldRef) { planTurn(ref, "[ASK] The author opened \(label(ref)). Ask your next small question for this field.") }

    func planAnswer(_ ref: FieldRef, picked: [Int], comment: String) {
        guard let set = ideaSets[ref] else { return }
        let chosen = picked.sorted().compactMap { set.items.indices.contains($0) ? set.items[$0] : nil }
        let c = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !chosen.isEmpty || !c.isEmpty else { return }
        var m = "[ANSWER] to “\(set.question.isEmpty ? label(ref) : set.question)” (field \(ref.key)):"
        if !chosen.isEmpty { m += " picked " + chosen.map { "“\($0.title)” (\($0.text))" }.joined(separator: " + ") + "." }
        if !c.isEmpty { m += " Comment: \(c)" }
        if chosen.isEmpty { m += " (The author wrote this in their own words: check it against the research and the bible.)" }
        ideaSets[ref]?.picked = picked
        planTurn(ref, m)
    }

    func planMore(_ ref: FieldRef, steer: String) {
        let s = steer.trimmingCharacters(in: .whitespacesAndNewlines)
        planTurn(ref, "[MORE] Same question for \(ref.key), four fresh options that differ from the last ones." + (s.isEmpty ? "" : " Author's steer: \(s)"), keepOptions: false)
    }

    func planDecide(_ ref: FieldRef) { planTurn(ref, "[YOU DECIDE] for \(ref.key): choose the option that serves the book best, set it, say why in react.") }

    func planFill(_ step: StepDef) {
        guard let e = currentEntry(step), let k = guideKeys(step).first(where: { !isAnswered(FieldRef(step: step.id, entry: e.id, key: $0)) }) else { return }
        planTurn(FieldRef(step: step.id, entry: e.id, key: k), "[FILL] Draft every open field of this entry from what is decided. Set them all, flag every guess. next.key = the field the author should check first, or \"\".")
    }

    /// After a topic is discussed: is it plausible, does it hold together, what does the research say? Then fix it card by card.
    func planCheck(_ step: StepDef, entry: UUID) {
        let keys = guideKeys(step)
        guard let first = keys.first, !planBusy else { return }
        let ek = "\(step.id):\(entry.uuidString)"
        project?.planChecked.removeAll { $0 == ek }
        project?.planFixing = ek
        let ref = FieldRef(step: step.id, entry: entry, key: first)
        var m = "[CHECK] This topic is discussed. Check the decided text of every field of this entry for plausibility: internal logic, fit with the rest of the bible, "
        m += "whether readers would buy it and enjoy it, and the research below. Keep the author's intent. Report each real problem as a flag. "
        m += "next = a card on the most important problem (key = its field; problem = what's wrong and why it matters; 4 options that fix it, the first the smallest change). "
        m += "When nothing needs fixing, say so in react, no flags, next.key \"\".\n"
        let own = keys.compactMap { k -> String? in
            let r = FieldRef(step: step.id, entry: entry, key: k)
            return offlineNote(r).map { "- \(label(r)): \($0.text)" }
        } + computeChecks().filter { $0.stepID == step.id && $0.level > 0 }.prefix(6).map { "- \($0.place): \($0.text)" }
        if !own.isEmpty { m += "Lorewright's offline checks found (judge them, ignore what doesn't matter):\n" + own.joined(separator: "\n") + "\n" }
        let r = Knowledge.research(for: step.id, cap: 4200)
        if !r.isEmpty { m += "RESEARCH (Fantasy Writer's Reference) to check against:\n\(r)\n" }
        m += "CRAFT RULES OF THUMB:\n\(Knowledge.section("craft.md", prefix: "## 8."))\n"
        planTurn(ref, m)
    }

    // MARK: One turn

    private func planTurn(_ ref: FieldRef, _ action: String, keepOptions: Bool = true) {
        guard project != nil, !planBusy else { return }
        guard Schema.step(ref.step) != nil else { return }
        planBusy = true; planError = nil; planTurnRef = ref
        if ideaSets[ref] == nil { ideaSets[ref] = IdeaSet() }
        ideaSets[ref]?.busy = true
        if !keepOptions { ideaSets[ref]?.items = [] }
        let fresh = project?.planSession == nil
        let session = project?.planSession ?? UUID().uuidString.lowercased()
        let edited = editedRefs
        editedRefs = []
        let message = planMessage(ref, action, fresh: fresh, edited: edited)
        let system = PlanAI.system(self)
        Task {
            do {
                var raw: String
                do {
                    raw = try await Claude.run(system: system, prompt: message, session: .init(id: session, fresh: fresh), schema: PlanAI.schema)
                } catch where !fresh {
                    // The session is gone (cleared cache, other Mac): start a new one with everything decided so far.
                    let id = UUID().uuidString.lowercased()
                    project?.planIntroduced = []
                    raw = try await Claude.run(system: system, prompt: planMessage(ref, action, fresh: true, edited: edited), session: .init(id: id, fresh: true), schema: PlanAI.schema)
                    project?.planSession = id
                }
                if fresh { project?.planSession = session }
                let reply = try JSONDecoder().decode(PlanAI.Reply.self, from: Data(raw.utf8))
                applyPlan(reply, from: ref)
            } catch {
                editedRefs.formUnion(edited)
                ideaSets[ref]?.busy = false
                ideaSets[ref]?.picked = []
                planError = error.localizedDescription
            }
            planBusy = false
            if let (st, en) = pendingCheck { pendingCheck = nil; if planError == nil { planCheck(st, entry: en); return } }
            // The author moved on while Claude was busy: ask about where they are now.
            if planError == nil, let g = guideRef, g != ref, ideaSets[g]?.items.isEmpty ?? true, !isAnswered(g) { planAsk(g) }
        }
    }

    /// The message for one turn: only what is new since the last one. Rules and history are already in the session.
    private func planMessage(_ ref: FieldRef, _ action: String, fresh: Bool, edited: Set<FieldRef>) -> String {
        guard let step = Schema.step(ref.step) else { return action }
        var m = ""
        if fresh {
            let spark = project?.spark ?? ""
            m += "[START] A new planning session. The title is chosen last.\n"
            m += spark.isEmpty
                ? "The author has no idea yet. Start with the broadest choice (what kind of story it is: its heart, feeling and premise) and make the 4 options four very different directions.\n"
                : "THE AUTHOR'S IDEA (the starting point; build every question and option on it, keep what they said, fill the gaps around it, never replace it): \(spark)\n"
            let d = digest(cap: 12000)
            m += d.contains("##") ? "The bible so far:\n\(d)\n\n" : "The bible is still empty.\n\n"
        }
        if !edited.isEmpty {
            m += "[EDITED] The author changed by hand (this is canon now):\n" + edited.map { "- \(label($0)): \(value($0).isEmpty ? "(cleared)" : String(value($0).prefix(500)))" }.joined(separator: "\n") + "\n\n"
        }
        var intro = project?.planIntroduced ?? []
        if !intro.contains(step.id) {
            m += "[STEP] \(step.title): \(step.intro)\n"
            intro.append(step.id)
        }
        let e = entries(step.id).first { $0.id == ref.entry }
        let entryKey = "\(step.id):\(ref.entry.uuidString)"
        let keys = guideKeys(step)
        if !intro.contains(entryKey) {
            if step.repeating {
                let others = entries(step.id).filter { $0.id != ref.entry && !$0.name.isEmpty }.map(\.name)
                m += "ENTRY: \((e?.name.isEmpty ?? true) ? "a new \(step.noun ?? "entry"), not named yet (field _name)" : e!.name)" + (others.isEmpty ? "" : "; other \(step.noun ?? "entrie")s: \(others.joined(separator: ", ")) (don't echo them)") + "\n"
            }
            m += "FIELDS in order (key — label: a complete answer contains):\n" + keys.compactMap { k in fieldDef(FieldRef(step: step.id, entry: ref.entry, key: k)).map { "- \(k) — \($0.label): \($0.hint)" } }.joined(separator: "\n") + "\n\n"
            intro.append(entryKey)
        }
        project?.planIntroduced = intro
        m += action + "\n"
        let open = keys.filter { !isAnswered(FieldRef(step: step.id, entry: ref.entry, key: $0)) }
        let cur = value(ref)
        m += "[NOW] \(step.title)\((e?.name.isEmpty ?? true) ? "" : " › " + e!.name). Open fields: \(open.isEmpty ? "none" : open.joined(separator: ", ")). Field \(ref.key) so far: \(cur.isEmpty ? "(empty)" : String(cur.prefix(700)))"
        if let q = holes[ref] { m += "\nOpen question the author must answer here: \(q)" }
        if project?.planFixing == entryKey, !action.hasPrefix("[CHECK]") { m += "\n[FIXING] Still in the check of this topic: after this, the next unresolved problem, or next.key \"\" when none is left." }
        return m
    }

    private func applyPlan(_ r: PlanAI.Reply, from ref: FieldRef) {
        guard let step = Schema.step(ref.step) else { return }
        let keys = guideKeys(step)
        for kv in r.set ?? [] where keys.contains(kv.key) || kv.key == nameKey {
            let v = kv.value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !v.isEmpty { setValue(FieldRef(step: step.id, entry: ref.entry, key: kv.key), v) }
        }
        for f in r.flags ?? [] where !f.note.trimmingCharacters(in: .whitespaces).isEmpty {
            let k = keys.contains(f.key) || f.key == nameKey ? f.key : ref.key
            let fr = FieldRef(step: step.id, entry: ref.entry, key: k)
            answerNotes[fr] = AnswerNote(level: f.level == "conflict" ? 2 : 1, text: (f.level == "guess" ? "Claude had to guess: " : "") + f.note, usual: f.usual ?? "")
            recentNoteRef = fr
        }
        ideaSets[ref]?.busy = false
        ideaSets[ref]?.picked = []
        // Follow Claude to the next card, unless the author has moved somewhere else meanwhile.
        let stillHere = guideRef == ref || guideRef == nil
        guard let n = r.next, !n.question.isEmpty, !n.options.isEmpty else {
            if stillHere { guideNext(step, from: ref.key) }
            return
        }
        let key = keys.contains(n.key) ? n.key : keys.first { !isAnswered(FieldRef(step: step.id, entry: ref.entry, key: $0)) } ?? ""
        if key.isEmpty || n.key.isEmpty {
            let ek = "\(step.id):\(ref.entry.uuidString)"
            if project?.planFixing == ek {
                // The check found nothing (more) to fix: this topic is done.
                project?.planFixing = nil
                if !(project?.planChecked.contains(ek) ?? true) { project?.planChecked.append(ek) }
                if !r.react.isEmpty { checkNote[ek] = r.react }
            } else if !(project?.planChecked.contains(ek) ?? true) {
                pendingCheck = (step, ref.entry)
            }
            if stillHere { guideDone[step.id] = true }
            project?.planCard = nil
            return
        }
        let nref = FieldRef(step: step.id, entry: ref.entry, key: key)
        let opts = Array(n.options.prefix(4))
        ideaSets[nref] = IdeaSet(items: opts.map { Suggestion(title: $0.title, text: $0.detail, why: "", tells: Tells.count($0.detail)) },
                                 question: n.question, problem: n.problem ?? "", react: r.react, multi: n.multi ?? false)
        project?.planCard = PlanCard(ref: nref, question: n.question, problem: n.problem ?? "", multi: n.multi ?? false, react: r.react, options: opts)
        if stillHere { guideKey[step.id] = key; guideDone[step.id] = false }
        if UserDefaults.standard.object(forKey: "siriAuto") as? Bool ?? true, AppleAI.unavailableReason == nil { siriPitch(nref) }
    }
}
