import Foundation

// MARK: - Prompt building

extension ProjectStore {
    func label(_ r: FieldRef) -> String {
        let s = Schema.step(r.step)
        return "\(s?.title ?? r.step) › \(entries(r.step).first { $0.id == r.entry }?.name ?? "") › \(r.key == nameKey ? "Name" : s?.fields.first { $0.key == r.key }?.label ?? r.key)"
    }

    /// Everything known so far, trimmed. Entry names first so cross-references stay consistent.
    func digest(cap: Int = 14000, fieldCap: Int = 260) -> String {
        guard let p = project else { return "" }
        var out = "BOOK: \(p.title == ProjectStore.untitled ? "(title chosen last)" : p.title)\n"
        let reg = registry()
        if !reg.isEmpty { out += "REGISTRY (canonical names): " + reg.map { "\($0.0) (\($0.1))" }.joined(separator: "; ") + "\n" }
        for step in Schema.steps where !step.fields.isEmpty {
            var block = ""
            for e in entries(step.id) {
                let lines = step.fields.compactMap { f -> String? in
                    let v = (e.values[f.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if v.isEmpty || f.key == "anchor_excerpts" { return nil }
                    let c = (step.id == "concept" || step.id == "style") ? fieldCap * 2 : fieldCap
                    return "- \(f.label): " + (v.count > c ? String(v.prefix(c)) + "…" : v).replacingOccurrences(of: "\n", with: " ")
                }
                if !lines.isEmpty || !e.name.isEmpty { block += (step.repeating ? "[\(e.name.isEmpty ? "unnamed" : e.name)]\n" : "") + lines.joined(separator: "\n") + "\n" }
            }
            if !block.isEmpty { out += "## \(step.title)\n" + block; if out.count > cap { out += "…(rest omitted)\n"; break } }
        }
        return out
    }

    func registry() -> [(String, String)] {
        var out: [(String, String)] = []
        for (id, kind) in [("protagonist", "protagonist"), ("antagonists", "antagonist"), ("cast", "character"), ("factions", "faction"), ("places", "place"),
                           ("cultures", "people"), ("magic", "magic system"), ("religion", "belief")] {
            for e in entries(id) where !e.name.isEmpty { out.append((e.name, kind)) }
        }
        return out
    }

    func styleBlock() -> String {
        guard let st = Schema.step("style"), let e = entries("style").first else { return "" }
        var s = st.fields.compactMap { f -> String? in
            guard f.key != "anchor_excerpts", f.key != "own_bans", let v = e.values[f.key], !v.isEmpty else { return nil }
            return "- \(f.label): \(v.prefix(400))"
        }.joined(separator: "\n")
        if let ex = project?.samples.flatMap(\.excerpts).prefix(3), !ex.isEmpty {
            s += "\nVOICE EXAMPLES (match their rhythm and register, never reuse their words):\n" + ex.map { "“\($0.prefix(600))”" }.joined(separator: "\n")
        }
        return s
    }

    func systemPrompt() -> String {
        var s = """
        You are Lorewright's co-author: a candid, inventive brainstorming partner who helps a novelist plan a fantasy web novel and close every hole in the story bible. \
        You think like a developmental editor who has read the genre widely and knows what reviewers punish: info dumps, convenient rescues, dropped threads, flat characters, power creep, unearned wins. \
        Be specific and concrete. Prefer the second or third idea over the obvious first one. Stay consistent with the book so far and never contradict canon. \
        Write in plain, direct prose with no headings, bold labels, emoji or sign-offs unless asked.

        CRAFT RULES
        \(Knowledge.section("craft.md", prefix: "## 8."))

        \(Knowledge.section("ai-tells.md", prefix: "## G."))
        """
        let own = entries("style").first?.values["own_bans"] ?? ""
        if !own.isEmpty { s += "\nAlso avoid (author's list): \(own.prefix(500))" }
        let sb = styleBlock()
        if !sb.isEmpty { s += "\n\nTHE BOOK'S VOICE (any prose you write must match it)\n" + sb }
        return s
    }

    func claude(_ prompt: String) async throws -> String { try await Claude.run(system: systemPrompt(), prompt: prompt) }

    /// The research this step is built on, for prompts. Names also get the research's naming rules.
    func researchBlock(_ step: String, key: String? = nil, cap: Int = 4200) -> String {
        var r = Knowledge.research(for: step, cap: cap)
        if key == nameKey, !(Knowledge.researchMap[step] ?? []).contains("### 10.8") { r += Knowledge.section("reference.md", prefix: "### 10.8") + "\n" }
        return r.isEmpty ? "" : "RESEARCH THIS STEP MUST FOLLOW (from the Fantasy Writer's Reference; the finished bible has to pass these checklists):\n\(r)"
    }

    // MARK: Brainstorm popups

    /// The field definition for a ref; the entry name is a pseudo-field so the guide can ask for it too.
    func fieldDef(_ r: FieldRef) -> FieldDef? {
        guard let step = Schema.step(r.step) else { return nil }
        if r.key == nameKey {
            let noun = step.noun ?? "entry"
            return FieldDef(key: nameKey, label: "Name", hint: "A memorable, non-default name for this \(noun) that fits the world's naming style.", long: false, required: true)
        }
        return step.fields.first { $0.key == r.key }
    }

    func brainstorm(_ ref: FieldRef, steer: String = "", popover: Bool = true) {
        guard let step = Schema.step(ref.step), let f = fieldDef(ref) else { return }
        if popover { activeRef = ref }
        ideasRef = ref
        ideaSets[ref] = IdeaSet(busy: true, steer: steer)
        let current = value(ref).trimmingCharacters(in: .whitespacesAndNewlines)
        let entryName = entries(ref.step).first { $0.id == ref.entry }?.name ?? ""
        let others = entries(ref.step).filter { $0.id != ref.entry && !$0.name.isEmpty }.map(\.name)
        let prompt = """
        STEP: \(step.title) — \(step.intro)
        ENTRY: \(entryName.isEmpty ? "(unnamed)" : entryName)\(f.key == nameKey && !others.isEmpty ? "\nOTHER \((step.noun ?? "entry").uppercased())S (don't reuse or echo): " + others.joined(separator: ", ") : "")
        FIELD: \(f.label) — a complete answer: \(f.hint)
        CURRENT TEXT: \(current.isEmpty ? "(empty)" : current)
        OPEN QUESTION: \(holes[ref] ?? "(none)")
        AUTHOR STEER: \(steer.isEmpty ? "(none)" : steer)

        \(researchBlock(ref.step, key: f.key))

        \(digest())

        TASK: Offer 4 distinct options for this field. Option 1 is the strongest solid choice; options 2-4 get progressively stranger and more original while staying consistent with the book so far. \
        Each "text" is ready to paste into the field: concrete and specific, \(f.long ? "2-6 sentences" : f.key == nameKey ? "just the name" : "one line"), obeying every rule in your instructions. \
        If there is current text, improve or extend it instead of ignoring it. If the author steered, follow the steer. \
        Every option must satisfy the research above and fit the rest of the bible, so the finished bible is coherent. "why" names the research point or bible link it serves. \
        If the CURRENT TEXT or the steer diverges sharply from how this is normally done (per the research or the genre's conventions) or contradicts canon, say so plainly in "note" (max 35 words: what is unusual, what usually happens, when the unusual choice can work); otherwise leave "note" empty.
        Reply ONLY with JSON: {"note":"","suggestions":[{"title":"max 6 words","text":"...","why":"max 20 words: what it buys the story"}]}
        """
        Task {
            do {
                let r = try await claude(prompt)
                let j = Claude.json(r)
                let arr = (j?["suggestions"] as? [[String: Any]]) ?? []
                if let n = (j?["note"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty, !current.isEmpty || !steer.isEmpty {
                    answerNotes[ref] = AnswerNote(level: 1, text: n)
                }
                let items: [Suggestion] = arr.compactMap { d in
                    guard let t = d["text"] as? String, !t.isEmpty else { return nil }
                    return Suggestion(title: d["title"] as? String ?? "Idea", text: t, why: d["why"] as? String ?? "", tells: Tells.count(t))
                }
                guard ideaSets[ref]?.busy == true else { return }   // superseded by a newer request
                ideaSets[ref]?.items = items
                ideaSets[ref]?.error = items.isEmpty ? "Claude's reply couldn't be read. Try again." : nil
                ideaSets[ref]?.busy = false
                if !items.isEmpty, UserDefaults.standard.object(forKey: "siriAuto") as? Bool ?? true, AppleAI.unavailableReason == nil { siriPitch(ref) }
            } catch {
                ideaSets[ref]?.error = error.localizedDescription
                ideaSets[ref]?.busy = false
            }
        }
    }

    /// Siri (Apple's on-device model) reads Claude's four ideas, picks one and adds its own twist. Free and local.
    func siriPitch(_ ref: FieldRef, comment: String = "") {
        guard let set = ideaSets[ref], !set.items.isEmpty, let f = fieldDef(ref) else { return }
        if let why = AppleAI.unavailableReason { ideaSets[ref]?.siri = why; ideaSets[ref]?.siriPick = nil; return }
        ideaSets[ref]?.siriBusy = true
        let opts = set.items.enumerated().map { "\($0.offset + 1). \($0.element.title): \($0.element.text.prefix(420))" }.joined(separator: "\n")
        let spark = project?.spark ?? ""
        let ctx = """
        \(spark.isEmpty ? "" : "The author's idea: \(spark.prefix(600))\n")Question: \(set.question.isEmpty ? label(ref) : set.question) (\(f.label): \(f.hint))
        \(comment.isEmpty ? "" : "The author said: \(comment)\n")Options:
        \(opts)
        Book so far: \(digest(cap: 1400, fieldCap: 110))
        """
        Task {
            do {
                let out = try await AppleAI.pitch(ctx)
                ideaSets[ref]?.siri = out.text
                ideaSets[ref]?.siriPick = out.pick.flatMap { $0 >= 1 && $0 <= set.items.count ? $0 - 1 : nil }
            } catch { ideaSets[ref]?.siri = AppleAI.unavailableReason ?? error.localizedDescription }
            ideaSets[ref]?.siriBusy = false
        }
    }

    func appleOpinion(_ s: Suggestion, ref: FieldRef) {
        guard let i = ideaSets[ref]?.items.firstIndex(where: { $0.id == s.id }) else { return }
        ideaSets[ref]?.items[i].opinion = "Thinking…"
        let ctx = "Field: \(label(ref))\nIdea: \(s.text)\nBook context:\n\(digest(cap: 1500, fieldCap: 120))"
        Task {
            let out: String
            do { out = try await AppleAI.opinion(ctx) } catch { out = AppleAI.unavailableReason ?? error.localizedDescription }
            if let j = ideaSets[ref]?.items.firstIndex(where: { $0.id == s.id }) { ideaSets[ref]?.items[j].opinion = out }
        }
    }

    func appleOpinionOnField(_ ref: FieldRef) {
        let ctx = "Field: \(label(ref))\nText: \(value(ref))\nBook context:\n\(digest(cap: 1500, fieldCap: 120))"
        busyLabel = "Asking Siri…"
        Task {
            defer { busyLabel = nil }
            do { say("Siri: " + (try await AppleAI.opinion(ctx))) } catch { say(AppleAI.unavailableReason ?? error.localizedDescription) }
        }
    }

    // MARK: Step-level helpers

    func draft(step: StepDef, entry: Entry, seed: String) {
        let empty = step.fields.filter { !isFilled($0, entry.values[$0.key] ?? "") && $0.key != "anchor_excerpts" }
        guard !empty.isEmpty else { say("Every field here already has text."); return }
        busyLabel = "Claude is drafting \(entry.name.isEmpty ? step.title : entry.name)…"
        let prompt = """
        STEP: \(step.title) — \(step.intro)
        ENTRY: \(entry.name.isEmpty ? "(unnamed; choose a fitting, non-default name and return it as \"_name\")" : entry.name)
        AUTHOR SEED: \(seed.isEmpty ? "(none: propose from the book so far)" : seed)

        FIELDS TO WRITE (key: what a complete answer contains):
        \(empty.map { "- \($0.key): \($0.hint)" }.joined(separator: "\n"))

        \(researchBlock(step.id))

        \(digest())

        TASK: Write every listed field for this entry, consistent with the book so far and with each other. Concrete, specific, \
        no filler. Long fields get 2-5 sentences; short fields one line. Leave nothing vague: invent the exact number, name or rule. Satisfy the research checklist above.
        Reply ONLY with JSON: {"_name": "...", "fields": {"key": "text"}}
        """
        Task {
            defer { busyLabel = nil }
            do {
                let r = try await claude(prompt)
                guard let j = Claude.json(r), let fields = j["fields"] as? [String: Any] else { say("Claude's reply couldn't be read. Try again."); return }
                var items: [ProposalItem] = []
                if entry.name.isEmpty, let n = j["_name"] as? String, !n.isEmpty {
                    setName(step.id, entry.id, n)
                }
                for f in empty { if let t = fields[f.key] as? String, !t.isEmpty { items.append(ProposalItem(ref: FieldRef(step: step.id, entry: entry.id, key: f.key), label: f.label, old: entry.values[f.key] ?? "", new: t)) } }
                proposalTitle = "Claude's draft for \(step.title)"
                proposals = items
            } catch { say(error.localizedDescription) }
        }
    }

    func findHoles(_ step: StepDef) {
        busyLabel = "Looking for holes in \(step.title)…"
        holesBusy = true
        var body = ""
        for e in entries(step.id) {
            body += "[\(e.name.isEmpty ? "unnamed" : e.name)]\n" + step.fields.map { "- \($0.key) (\($0.label); complete = \($0.hint)): \((e.values[$0.key] ?? "").isEmpty ? "EMPTY" : e.values[$0.key]!)" }.joined(separator: "\n") + "\n"
        }
        let prompt = """
        Review this part of the story bible for holes.

        \(body)
        \(researchBlock(step.id, cap: 3500))
        \(digest(cap: 9000, fieldCap: 200))

        Find up to 8 real holes, using the research checklist above as the standard: contradictions with the rest of the book, vague or generic answers, missing costs/limits/counters, unanswered "why doesn't X just…" questions, \
        facts the plot will need that aren't decided, checklist items the step fails, choices that break sharply with how the genre normally does it without a visible reason, anything a reader could catch as a plot hole. Do not pad. If it is solid, return fewer.
        Reply ONLY with JSON: {"holes":[{"entry":"entry name (or 1 if the step has a single page)","field":"field key","question":"a pointed question the author must answer, max 25 words"}]}
        """
        Task {
            defer { busyLabel = nil; holesBusy = false }
            do {
                let r = try await claude(prompt)
                let arr = (Claude.json(r)?["holes"] as? [[String: Any]]) ?? []
                for k in holes.keys where k.step == step.id { holes[k] = nil }
                var n = 0
                for h in arr {
                    guard let key = h["field"] as? String, step.fields.contains(where: { $0.key == key }), let q = h["question"] as? String else { continue }
                    let en = "\(h["entry"] ?? "")"
                    let ents = entries(step.id)
                    guard let e = ents.first(where: { $0.name.lowercased() == en.lowercased() }) ?? (Int(en).flatMap { $0 >= 1 && $0 <= ents.count ? ents[$0 - 1] : nil }) ?? ents.first else { continue }
                    holes[FieldRef(step: step.id, entry: e.id, key: key)] = q; n += 1
                }
                say(n == 0 ? "No holes found in \(step.title)." : "\(n) hole\(n == 1 ? "" : "s") marked. Open each field to answer it.")
            } catch { say(error.localizedDescription) }
        }
    }

    func humanize(_ ref: FieldRef) {
        let text = value(ref)
        guard wordCount(text) > 3, let f = Schema.step(ref.step)?.fields.first(where: { $0.key == ref.key }) else { return }
        busyLabel = "Humanizing…"
        let found = Tells.summary(text).map { "\($0.0) ×\($0.1)" }.joined(separator: ", ")
        let prompt = """
        Rewrite the text below so it reads like a specific person wrote it, using the humanize-writing method: \
        ADD NOTHING (no new facts, names, numbers, feelings, examples or advice) and STRENGTHEN NOTHING ("may" stays "may"). Keep every fact, rule, qualifier and the author's voice. \
        Cut template moves: contrast frames ("not X but Y"), countdown negation, reflex triplets, runs of short fragments, closing morals, slogan pairs, rhetorical Q&A, stock phrases, bold labels. \
        Say each point plainly once, active voice. Keep roughness that belongs to the author. If it already reads cleanly, return it unchanged. \
        Detected tells: \(found.isEmpty ? "none by the linter; judge by eye" : found).
        Return ONLY the rewritten text.

        FIELD: \(f.label)
        TEXT:
        \(text)
        """
        Task {
            defer { busyLabel = nil }
            do {
                let r = try await claude(prompt).trimmingCharacters(in: .whitespacesAndNewlines)
                if r == text.trimmingCharacters(in: .whitespacesAndNewlines) { say("Already reads cleanly."); return }
                proposalTitle = "Humanized: \(f.label)"
                proposals = [ProposalItem(ref: ref, label: f.label, old: text, new: r)]
            } catch { say(error.localizedDescription) }
        }
    }

    /// Humanize the worst-scoring fields in the whole bible, one at a time.
    func humanizeFlagged() {
        var flagged: [(FieldRef, Double)] = []
        for step in Schema.steps { for e in entries(step.id) { for f in step.fields where f.long {
            let v = e.values[f.key] ?? ""
            if wordCount(v) >= 12 { let s = Tells.score(v); if s >= 1.5 { flagged.append((FieldRef(step: step.id, entry: e.id, key: f.key), s)) } }
        } } }
        let top = flagged.sorted { $0.1 > $1.1 }.prefix(6)
        guard !top.isEmpty else { say("No field scores high on AI tells."); return }
        busyLabel = "Humanizing \(top.count) flagged fields…"
        Task {
            defer { busyLabel = nil }
            var items: [ProposalItem] = []
            for (ref, _) in top {
                let text = value(ref)
                let prompt = "Rewrite this story-bible text to remove AI-sounding patterns without adding or strengthening anything; keep every fact and qualifier; return ONLY the text.\n\n\(text)"
                if let r = try? await claude(prompt).trimmingCharacters(in: .whitespacesAndNewlines), r != text, !r.isEmpty {
                    items.append(ProposalItem(ref: ref, label: label(ref), old: text, new: r))
                }
            }
            proposalTitle = "Humanize pass"
            proposals = items
            if items.isEmpty { say("Claude found nothing to change.") }
        }
    }

    func applyProposals() {
        for p in proposals where p.include { setValue(p.ref, p.new) }
        proposals = []
    }

    // MARK: Muse chat

    func muse(_ text: String) {
        museMessages.append(MuseMessage(mine: true, text: text))
        museBusy = true
        let step = Schema.step(selectedStep)
        var focus = ""
        if let r = guideRef, let f = fieldDef(r) {
            let set = ideaSets[r]
            focus = "ON SCREEN: \(label(r)) — \(f.hint)\n" + (set?.question.isEmpty == false ? "Question: \(set!.question)\n" : "")
                + "In the bible so far: \(value(r).isEmpty ? "(empty)" : String(value(r).prefix(500)))\n"
            if let items = set?.items, !items.isEmpty {
                focus += "Options on screen (the author may refer to them by number):\n" + items.enumerated().map { "\($0.offset + 1). \($0.element.title): \($0.element.text)" }.joined(separator: "\n") + "\n"
            }
            if let siri = set?.siri { focus += "Siri said: \(siri)\n" }
        }
        // Muse keeps its own conversation: the bible goes in once, later messages only carry what is on screen.
        let fresh = museSession == nil
        let id = museSession ?? UUID().uuidString.lowercased()
        let prompt = (fresh ? "THE BIBLE SO FAR\n\(digest(cap: 10000))\n\n" : "")
            + "The author is on the step \"\(step?.title ?? "")\".\n\(focus)\nAUTHOR: \(text)\n\n"
            + "Answer as their brainstorming partner: short and concrete. Offer 2-3 specific options or one sharp question. If they ask you to combine or rework options for the question on screen, write the finished answer text so it can be pasted straight in. No preamble."
        Task {
            defer { museBusy = false }
            do {
                let r = try await Claude.run(system: systemPrompt(), prompt: prompt, session: .init(id: id, fresh: fresh))
                museSession = id
                museMessages.append(MuseMessage(mine: false, text: r.trimmingCharacters(in: .whitespacesAndNewlines)))
            } catch {
                museSession = nil
                museMessages.append(MuseMessage(mine: false, text: "⚠︎ " + error.localizedDescription))
            }
        }
    }

    // MARK: Unusual-answer check

    /// Lorewright's own checks first (free, instant); Claude only looks when they pass and the answer is the author's own.
    func offlineNote(_ ref: FieldRef) -> AnswerNote? {
        guard let f = fieldDef(ref) else { return nil }
        let v = value(ref).trimmingCharacters(in: .whitespacesAndNewlines)
        if v.isEmpty { return nil }
        if f.key == nameKey || ["name"].contains(f.key) {
            let low = v.lowercased()
            if let hit = Knowledge.aiDefaultName(in: v) {
                return AnswerNote(level: 1, text: "“\(hit)” is one of the names AI fiction overuses most, so readers may take the book for machine-written.", usual: "Build names from the culture's own sound rules.", offline: true)
            }
            if v.filter({ $0 == "'" || $0 == "’" }).count >= 2 { return AnswerNote(level: 1, text: "Several apostrophes in one name reads as “apostrophe soup”.", usual: "One apostrophe at most, and only if the language has a reason for it.", offline: true) }
            let own = ref.key == nameKey && registry().contains { $0.0 == v } ? 1 : 0
            let same = registry().filter { $0.0.lowercased() == low }
            if same.count > own, let dup = same.first {
                return AnswerNote(level: 2, text: "“\(v)” is already the name of a \(dup.1) elsewhere in the bible.", usual: "Every name in the registry is unique.", offline: true)
            }
        }
        if f.long && wordCount(v) < 6 { return AnswerNote(level: 1, text: "Quite thin for this question. A complete answer has: \(f.hint)", offline: true) }
        if Tells.count(v) >= 3 { return AnswerNote(level: 1, text: "Reads like AI text: " + Tells.summary(v).prefix(3).map { "\($0.0) ×\($0.1)" }.joined(separator: ", ") + ". Try Humanize.", offline: true) }
        if ref.step == "magic", ref.key == "never", v.components(separatedBy: CharacterSet(charactersIn: ".;\n")).filter({ wordCount($0) >= 2 }).count < 3 {
            return AnswerNote(level: 1, text: "The research's magic checklist asks for at least three things the system can never do.", offline: true)
        }
        return nil
    }

    /// Flags an answer that is far off the usual way (per the research and genre) or clashes with the bible. Short, lean call.
    func conventionCheck(_ ref: FieldRef) {
        guard let f = fieldDef(ref), let step = Schema.step(ref.step) else { return }
        let v = value(ref).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return }
        if let n = offlineNote(ref) { answerNotes[ref] = n; recentNoteRef = ref; return }
        guard f.key != nameKey, wordCount(v) >= 3 else { return }
        checkingRefs.insert(ref)
        let prompt = """
        The author answered a story-bible question in their own words. Judge it like a candid developmental editor.
        QUESTION: \(label(ref)) — a complete answer: \(f.hint)
        ANSWER: \(v)

        \(researchBlock(step.id, key: f.key, cap: 3000))
        \(digest(cap: 5000, fieldCap: 160))

        Is this answer very unusual compared with how the genre and the research normally handle it, or does it contradict the bible so far? \
        Unusual is allowed and can be great; only flag it when a typical reader or editor would stumble, and say when it can work. Do not flag taste, style or small gaps. Most answers are fine.
        Reply ONLY with JSON: {"verdict":"fine|unusual|conflict","note":"max 35 words: what diverges and the risk","usual":"max 20 words: how it is normally done"}
        """
        Task {
            defer { checkingRefs.remove(ref) }
            guard let r = try? await claude(prompt), let j = Claude.json(r) else { return }
            guard value(ref).trimmingCharacters(in: .whitespacesAndNewlines) == v else { return }   // edited meanwhile
            let verdict = (j["verdict"] as? String ?? "fine").lowercased()
            guard verdict != "fine", let note = j["note"] as? String, !note.isEmpty else { answerNotes[ref] = nil; return }
            answerNotes[ref] = AnswerNote(level: verdict == "conflict" ? 2 : 1, text: note, usual: j["usual"] as? String ?? "")
            recentNoteRef = ref
        }
    }

    /// The comment box's "Discuss in Muse": opens the chat with the question on screen as context.
    func museAbout(_ ref: FieldRef, _ text: String) {
        showMuse = true
        muse(text)
    }

    // MARK: Style lab

    func addSample(name: String, source: String, text: String) {
        let st = Samples.stats(text)
        project?.samples.append(SampleInfo(name: name, source: source, stats: st, excerpts: Samples.excerpts(text)))
        say("Added “\(name)”: \(st.words) words analysed.")
    }

    func combinedStats() -> TextStats? {
        guard let s = project?.samples, !s.isEmpty else { return nil }
        let total = Double(s.map { $0.stats.words }.reduce(0, +))
        guard total > 0 else { return nil }
        var c = TextStats(); c.words = Int(total)
        func w(_ kp: KeyPath<TextStats, Double>) -> Double { s.map { $0.stats[keyPath: kp] * Double($0.stats.words) }.reduce(0, +) / total }
        c.avgSentence = w(\.avgSentence); c.sdSentence = w(\.sdSentence); c.shortShare = w(\.shortShare); c.longShare = w(\.longShare)
        c.avgParagraph = w(\.avgParagraph); c.dialogueShare = w(\.dialogueShare); c.adverbsPer1k = w(\.adverbsPer1k); c.dashPer1k = w(\.dashPer1k)
        c.semicolonPer1k = w(\.semicolonPer1k); c.exclaimPer1k = w(\.exclaimPer1k); c.questionPer1k = w(\.questionPer1k); c.firstPersonPer1k = w(\.firstPersonPer1k)
        return c
    }

    func analyzeStyle() {
        guard let p = project, !p.samples.isEmpty, let step = Schema.step("style"), let entry = entries("style").first else { say("Add a sample first."); return }
        busyLabel = "Reading the samples…"
        var body = ""
        for s in p.samples {
            body += "SAMPLE “\(s.name)” — \(s.stats.summary)\n" + s.excerpts.enumerated().map { "Excerpt \($0.offset + 1): \($0.element)" }.joined(separator: "\n") + "\n\n"
        }
        let keys = step.fields.filter { !["anchor_excerpts", "own_bans"].contains($0.key) }
        let prompt = """
        Analyse the author's reference sample(s) so a new novel can match the tone and style EXACTLY. Ground every rule in the measured numbers and the excerpts; quote numbers (average sentence length, share of dialogue, etc.). \
        Describe what the prose actually does, not what is generally good. Include concrete do/don't rules a ghostwriter could follow, and note any tics (sentence openers, favourite constructions, punctuation habits).

        \(body)
        FIELDS (key: what it contains):
        \(keys.map { "- \($0.key): \($0.hint)" }.joined(separator: "\n"))

        Reply ONLY with JSON: {"fields": {"key": "text"}}
        """
        Task {
            defer { busyLabel = nil }
            do {
                let r = try await claude(prompt)
                guard let fields = Claude.json(r)?["fields"] as? [String: Any] else { say("Claude's reply couldn't be read. Try again."); return }
                var items = keys.compactMap { f -> ProposalItem? in
                    guard let t = fields[f.key] as? String, !t.isEmpty else { return nil }
                    return ProposalItem(ref: FieldRef(step: "style", entry: entry.id, key: f.key), label: f.label, old: entry.values[f.key] ?? "", new: t)
                }
                let ex = p.samples.flatMap(\.excerpts).prefix(4).joined(separator: "\n\n")
                if !ex.isEmpty { items.append(ProposalItem(ref: FieldRef(step: "style", entry: entry.id, key: "anchor_excerpts"), label: "Anchor excerpts", old: entry.values["anchor_excerpts"] ?? "", new: ex)) }
                proposalTitle = "Voice profile from your sample"
                proposals = items
            } catch { say(error.localizedDescription) }
        }
    }

    func targetsText() -> String {
        guard let r = combinedStats() else { return "" }
        return String(format: "TARGETS measured from the reference sample: average sentence length %.1f words (sd %.1f); %.0f%% of sentences are 6 words or fewer; %.0f%% are 30+ words; paragraphs average %.0f words; dialogue is %.0f%% of the text; -ly adverbs %.0f per 1000 words; em dashes %.1f per 1000 words. Mix narration and dialogue to hit the dialogue share, whatever the scene.",
                      r.avgSentence, r.sdSentence, r.shortShare * 100, r.longShare * 100, r.avgParagraph, r.dialogueShare * 100, r.adverbsPer1k, r.dashPer1k)
    }

    func voiceTest(scene: String) {
        busyLabel = "Writing a test passage in the captured voice…"
        let prompt = "Write about 250 words of fiction for this scene, in the book's voice exactly as described in your instructions (rhythm, paragraphing, dialogue, register). Scene: \(scene)\n\(targetsText())\nReturn only the prose."
        Task {
            defer { busyLabel = nil }
            do { voiceText = try await claude(prompt).trimmingCharacters(in: .whitespacesAndNewlines); voiceStats = Samples.stats(voiceText) } catch { say(error.localizedDescription) }
        }
    }

    /// Rewrites the test passage until its measured numbers sit closer to the sample's.
    func voiceRetune() {
        guard !voiceText.isEmpty, let t = voiceStats else { return }
        busyLabel = "Retuning the passage to the sample's numbers…"
        let prompt = """
        Rewrite the passage below so its measured style moves to the targets, without changing the scene's events or adding AI tells.
        \(targetsText())
        CURRENT MEASUREMENTS: \(t.summary)
        Adjust sentence lengths, paragraph size, dialogue share and adverb use accordingly. Return only the rewritten prose.

        PASSAGE:
        \(voiceText)
        """
        Task {
            defer { busyLabel = nil }
            do { voiceText = try await claude(prompt).trimmingCharacters(in: .whitespacesAndNewlines); voiceStats = Samples.stats(voiceText) } catch { say(error.localizedDescription) }
        }
    }

    // MARK: Continuity review

    func continuityReview() {
        guard project != nil else { return }
        busyLabel = "Claude is reading the whole bible for continuity…"
        let full = digest(cap: 90000, fieldCap: 2000)
        let prompt = """
        Audit this story bible as a continuity editor before the author starts writing chapters.

        STANDARDS (from the Fantasy Writer's Reference):
        \(Knowledge.section("reference.md", prefix: "## 6."))
        \(Knowledge.section("reference.md", prefix: "### ✅ Magic"))
        \(Knowledge.section("reference.md", prefix: "### ✅ Political"))
        \(Knowledge.section("reference.md", prefix: "### ✅ Worldbuilding"))

        \(full)

        Find up to 25 real problems, most serious first: contradictions between entries, timeline or age arithmetic that fails, travel times that break the plot, power-scale violations (a character doing something their tier or the rules forbid), \
        magic with a missing cost/limit/counter, secrets without fair clues, setups with no payoff, payoffs with no setup, arcs that don't change the protagonist or the rules, characters whose knowledge doesn't match their actions, \
        factions that would obviously act differently, obvious "why doesn't X just…" gaps, systems that fail the master test ("Because of [system], [character] cannot simply…"), and missing pieces the plot needs. Do not praise. Do not invent problems; fewer is fine.
        Reply ONLY with JSON: {"issues":[{"level":2,"place":"Step › Entry › Field","problem":"what is wrong, max 40 words","fix":"suggested fix, max 30 words"}]} where level 2 = breaks the story, 1 = weakens it.
        """
        Task {
            defer { busyLabel = nil }
            do {
                let r = try await claude(prompt)
                let arr = (Claude.json(r)?["issues"] as? [[String: Any]]) ?? []
                project?.claudeReview = arr.compactMap { d in
                    guard let t = d["problem"] as? String else { return nil }
                    let lvl = (d["level"] as? Int) ?? 1
                    return Issue(level: lvl >= 2 ? 2 : 1, place: d["place"] as? String ?? "Bible", text: t + ((d["fix"] as? String).map { " Fix: \($0)" } ?? ""), fromClaude: true)
                }
                say(arr.isEmpty ? "Claude found no continuity problems." : "\(arr.count) continuity findings.")
            } catch { say(error.localizedDescription) }
        }
    }
}
