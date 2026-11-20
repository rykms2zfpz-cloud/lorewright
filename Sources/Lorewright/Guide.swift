import SwiftUI
import AppKit

// MARK: - Guided setup: one question at a time, four ideas, your comment, Siri's pitch

extension ProjectStore {
    var guidedMode: Bool { UserDefaults.standard.object(forKey: "guided") as? Bool ?? true }

    /// The questions the guide asks for one entry, in order. Repeating steps start with the entry's name.
    func guideKeys(_ step: StepDef) -> [String] {
        (step.repeating ? [nameKey] : []) + step.fields.map(\.key).filter { $0 != "anchor_excerpts" }
    }

    func isAnswered(_ r: FieldRef) -> Bool {
        guard let f = fieldDef(r) else { return false }
        return isFilled(f, value(r))
    }

    /// The field the guide is showing right now (nil when the guide is off or on its "finished" card).
    var guideRef: FieldRef? {
        guard guidedMode, let step = Schema.step(selectedStep), !step.fields.isEmpty, guideDone[step.id] != true,
              let e = currentEntry(step) else { return nil }
        let keys = guideKeys(step)
        let key = guideKey[step.id].flatMap { keys.contains($0) ? $0 : nil }
            ?? keys.first { !isAnswered(FieldRef(step: step.id, entry: e.id, key: $0)) } ?? keys.first
        return key.map { FieldRef(step: step.id, entry: e.id, key: $0) }
    }

    /// Moves to the next unanswered question (after the current one first, then from the top); the finished card when none is left.
    func guideNext(_ step: StepDef, from key: String) {
        guard let e = currentEntry(step) else { return }
        let keys = guideKeys(step)
        let i = keys.firstIndex(of: key) ?? -1
        let order = Array(keys[(i + 1)...]) + Array(keys[..<max(i + 1, 0)])
        if let n = order.first(where: { $0 != key && !isAnswered(FieldRef(step: step.id, entry: e.id, key: $0)) }) {
            guideKey[step.id] = n
        } else { guideDone[step.id] = true }
    }

    func guideMove(_ step: StepDef, from key: String, by d: Int) {
        let keys = guideKeys(step)
        guard let i = keys.firstIndex(of: key) else { return }
        let j = i + d
        if j >= keys.count { guideDone[step.id] = true } else if j >= 0 { guideKey[step.id] = keys[j] }
    }

    func guideJump(_ step: StepDef, to key: String) { guideDone[step.id] = false; guideKey[step.id] = key }

    func guideSelectEntry(_ step: StepDef, _ id: UUID) {
        selectedEntry[step.id] = id
        guideKey[step.id] = nil; guideDone[step.id] = false
    }

    func guideAddEntry(_ step: StepDef) {
        addEntry(step)
        guideKey[step.id] = nameKey; guideDone[step.id] = false
    }
}

struct GuideView: View {
    @EnvironmentObject var store: ProjectStore
    let step: StepDef

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if step.repeating { GuideEntryBar(step: step) }
            if let r = store.recentNoteRef, r.step == step.id, r != store.guideRef, let n = store.answerNotes[r] {
                NoteBanner(ref: r, note: n, step: step)
            }
            if store.needsSpark {
                SparkCard()
            } else if store.currentEntry(step) == nil && !step.repeating {
                ProgressView().frame(maxWidth: .infinity, minHeight: 200).onAppear { store.ensureEntry(step) }
            } else if store.currentEntry(step) == nil {
                emptyCard
            } else if let r = store.guideRef, r.step == step.id {
                QuestionCard(step: step, ref: r).id(r)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            } else {
                FinishedCard(step: step)
            }
        }
        .animation(.spring(duration: 0.35), value: store.guideRef)
    }

    var emptyCard: some View {
        VStack(spacing: 14) {
            Image(systemName: step.icon).font(.system(size: 34)).foregroundStyle(Theme.gradient)
            Text("Let's add your first \(step.noun ?? "entry")").font(.system(size: 22, weight: .semibold, design: .serif))
            Button { store.guideAddEntry(step) } label: { Label("Start", systemImage: "plus") }.buttonStyle(.borderedProminent).controlSize(.large)
        }.frame(maxWidth: .infinity).padding(36).popupCard()
    }
}

struct GuideEntryBar: View {
    @EnvironmentObject var store: ProjectStore
    let step: StepDef
    @State private var confirmDelete = false
    var body: some View {
        let noun = step.noun ?? "entry"
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.entries(step.id)) { e in
                        let sel = store.currentEntry(step)?.id == e.id
                        Button { store.guideSelectEntry(step, e.id) } label: {
                            Text(e.name.isEmpty ? "New \(noun)" : e.name).padding(.horizontal, 12).padding(.vertical, 6)
                                .background(Capsule().fill(sel ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.primary.opacity(0.07))))
                                .foregroundStyle(sel ? Color.white : Color.primary)
                        }.buttonStyle(.plain)
                    }
                    Button { store.guideAddEntry(step) } label: { Label("Add \(noun)", systemImage: "plus") }.buttonStyle(.bordered).controlSize(.small)
                }
            }
            if let e = store.currentEntry(step) {
                Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }.buttonStyle(.borderless).help("Delete this \(noun)")
                    .confirmationDialog("Delete \(e.name.isEmpty ? "this \(noun)" : e.name)?", isPresented: $confirmDelete) {
                        Button("Delete", role: .destructive) { store.deleteEntry(step, e.id); store.guideKey[step.id] = nil; store.guideDone[step.id] = false }
                    }
            }
        }
        if step.minEntries > 0 {
            Text("Needs at least \(step.minEntries) · you have \(store.entries(step.id).count)").font(.caption)
                .foregroundStyle(store.entries(step.id).count >= step.minEntries ? Theme.good : Theme.warn)
        }
    }
}

// MARK: The pop-up for one question

struct QuestionCard: View {
    @EnvironmentObject var store: ProjectStore
    let step: StepDef
    let ref: FieldRef
    @State private var comment = ""
    @State private var editing = false
    @State private var editStart = ""
    @State private var selected: Set<Int> = []
    @FocusState private var commentFocused: Bool
    @AppStorage("textScale") private var baseScale = 1.0
    /// Without the Muse column the card has the whole window, so the text grows too.
    private var scale: Double { baseScale * (store.showMuse ? 1 : 1.25) }

    var field: FieldDef? { store.fieldDef(ref) }
    var cardSet: IdeaSet? { store.ideaSets[ref] }
    var busy: Bool { cardSet?.busy == true }

    var body: some View {
        let keys = store.guideKeys(step)
        let idx = keys.firstIndex(of: ref.key) ?? 0
        let answer = store.value(ref)
        VStack(alignment: .leading, spacing: 14) {
            // Where you are
            HStack(spacing: 10) {
                Text(field?.label ?? "").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent).fixedSize()
                QuestionDots(step: step, keys: keys, current: ref.key)
                Spacer()
                Text("\(idx + 1)/\(keys.count)").font(.caption2).foregroundStyle(.tertiary)
            }
            if let r = cardSet?.react, !r.isEmpty, !busy { ReactBubble(text: r, scale: scale) }
            // The question: Claude's small question, or the field itself while it is coming
            VStack(alignment: .leading, spacing: 6) {
                Text(cardSet?.question.isEmpty == false ? cardSet!.question : field?.label ?? "")
                    .font(.system(size: (cardSet?.question.isEmpty == false ? 26 : 28) * scale, weight: .bold, design: .serif)).fixedSize(horizontal: false, vertical: true)
                Text(cardSet?.problem.isEmpty == false ? cardSet!.problem : field?.hint ?? "").font(.system(size: 16 * scale)).foregroundStyle(.primary.opacity(0.72)).fixedSize(horizontal: false, vertical: true)
            }
            if let q = store.holes[ref] {
                Label(q, systemImage: "questionmark.circle.fill").font(.callout).padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.warn.opacity(0.13)))
            }
            answerBox(answer)
            options(answer)
            siriBubble
            commentBox
            footer(idx: idx, answered: store.isAnswered(ref))
        }
        .padding(24).popupCard()
        .onAppear { if store.guideKey[step.id] != ref.key { store.guideKey[step.id] = ref.key } }
        .onChange(of: cardSet?.question ?? "") { selected = [] }
        .task(id: ref) {
            // A planning turn is a few seconds; ask at once for empty fields. Answered ones wait for "Refine".
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled, store.ideaSets[ref]?.items.isEmpty ?? true, !(store.ideaSets[ref]?.busy ?? false),
                  !store.isAnswered(ref), !store.planBusy, !store.needsSpark else { return }
            store.planAsk(ref)
        }
    }

    // What the bible holds for this field so far; it grows with every small answer.
    @ViewBuilder func answerBox(_ answer: String) -> some View {
        if !answer.isEmpty || editing {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("In the bible so far").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    let tells = Tells.count(answer)
                    if tells >= 2 { Label("AI-like ×\(tells)", systemImage: "exclamationmark.triangle.fill").font(.caption2).foregroundStyle(Theme.warn) }
                    Spacer()
                    Button(editing ? "Done" : "Edit") {
                        if editing, store.value(ref) != editStart { store.editedRefs.insert(ref) }
                        editStart = store.value(ref); store.guideKey[step.id] = ref.key; editing.toggle()
                    }.buttonStyle(.link).font(.caption)
                }
                if editing || ref.key == nameKey {
                    if field?.long == true {
                        TextEditor(text: store.binding(ref)).font(.system(size: 14)).scrollContentBackground(.hidden).padding(6).frame(minHeight: 110, maxHeight: 240)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.1)))
                    } else {
                        TextField(field?.label ?? "", text: store.binding(ref)).textFieldStyle(.roundedBorder).font(.system(size: 15))
                    }
                } else {
                    Text(answer).font(.system(size: 15 * scale)).textSelection(.enabled).lineLimit(8).frame(maxWidth: .infinity, alignment: .leading)
                        .onTapGesture(count: 2) { editStart = answer; editing = true }
                }
            }
            .padding(12).background(RoundedRectangle(cornerRadius: 10).fill(Theme.good.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.good.opacity(0.25)))
        }
        if store.checkingRefs.contains(ref) {
            HStack(spacing: 6) { ProgressView().controlSize(.mini); Text("Checking your answer…").font(.caption).foregroundStyle(.secondary) }
        }
        if let n = store.answerNotes[ref] { NoteView(ref: ref, note: n) }
    }

    @ViewBuilder func options(_ answer: String) -> some View {
        let items = cardSet?.items ?? []
        if busy && items.isEmpty {
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Claude is thinking of a question…").font(.system(size: 16 * scale)).foregroundStyle(.secondary) }
                .frame(maxWidth: .infinity, minHeight: 90)
        } else if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12, alignment: .top), GridItem(.flexible(), spacing: 12, alignment: .top)], spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                        IdeaChoice(number: i + 1, item: item, scale: scale, siriPick: cardSet?.siriPick == i,
                                   selected: selected.contains(i) || (busy && cardSet?.picked.contains(i) == true), dimmed: busy && !(cardSet?.picked.contains(i) ?? false),
                                   toggle: { if selected.contains(i) { selected.remove(i) } else { selected.insert(i) } },
                                   use: { send(picked: [i], comment: comment) })
                        .disabled(busy)
                    }
                }
                if busy {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text(cardSet?.picked.isEmpty == false ? "Noting that, next question coming…" : "Working on it…").foregroundStyle(.secondary) }
                } else if !selected.isEmpty {
                    Text(selected.count > 1 ? "Combining \(selected.count) options. Add a comment if you like, then Send." : "Tap more cards to combine them, or press Send.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        } else if let e = store.planError ?? cardSet?.error {
            HStack { Text(e).font(.callout).foregroundStyle(Theme.bad).lineLimit(3); Spacer(); Button("Try again") { store.planAsk(ref) } }
        } else {
            Button { store.planAsk(ref) } label: {
                Label(answer.isEmpty ? "Ask me about this" : "Refine this with Claude", systemImage: "sparkles").frame(maxWidth: .infinity).padding(.vertical, 4)
            }.controlSize(.large).disabled(store.planBusy)
        }
    }

    @ViewBuilder var siriBubble: some View {
        if let s = cardSet, s.siriBusy || s.siri != nil {
            HStack(alignment: .top, spacing: 10) {
                SiriOrb().frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("Siri").font(.caption.weight(.bold))
                        if let p = s.siriPick { Text("picks #\(p + 1)").font(.caption).foregroundStyle(.secondary) }
                    }
                    if s.siriBusy { Text("Thinking it over…").font(.system(size: 15 * scale)).foregroundStyle(.secondary) }
                    else if let t = s.siri { Text(t).font(.system(size: 15 * scale)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer()
                if !s.siriBusy, AppleAI.unavailableReason == nil {
                    Button { store.siriPitch(ref, comment: comment) } label: { Image(systemName: "arrow.clockwise") }.buttonStyle(.borderless).help("Ask Siri again")
                }
            }
            .padding(12).background(RoundedRectangle(cornerRadius: 12).fill(Color.blue.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(LinearGradient(colors: [.blue, .purple, .pink], startPoint: .leading, endPoint: .trailing).opacity(0.35)))
        }
    }

    // Your comment: answer in your own words, steer the options, or talk it through.
    var commentBox: some View {
        let trimmed = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasIdeas = !(cardSet?.items.isEmpty ?? true)
        return VStack(alignment: .leading, spacing: 8) {
            TextField(hasIdeas ? "Your answer or comment: “2 but darker”, “none of these, it's a debt”…" : "Your thoughts or your own answer…", text: $comment, axis: .vertical)
                .textFieldStyle(.plain).font(.system(size: 15 * scale)).lineLimit(1...5).focused($commentFocused)
                .padding(10).background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(commentFocused ? Theme.accent.opacity(0.6) : Color.primary.opacity(0.1)))
                .onSubmit { if !trimmed.isEmpty || !selected.isEmpty { send(picked: Array(selected), comment: trimmed) } }
            ViewThatFits(in: .horizontal) {
                commentButtons(trimmed, hasIdeas: hasIdeas, icons: false)
                commentButtons(trimmed, hasIdeas: hasIdeas, icons: true)
            }.controlSize(.small).disabled(store.planBusy)
        }
    }

    /// Full labels when there is room, icons (with tooltips) when the Muse column makes the card narrow.
    func commentButtons(_ trimmed: String, hasIdeas: Bool, icons: Bool) -> some View {
        HStack(spacing: 8) {
            Button { store.planMore(ref, steer: trimmed); comment = "" } label: { lbl(trimmed.isEmpty ? "Other options" : "Other options like this", "arrow.triangle.2.circlepath", icons) }
                .help("Four fresh options for the same question, following your comment if you wrote one")
            Button { store.planDecide(ref) } label: { lbl("You decide", "dice", icons) }.disabled(!hasIdeas)
                .help("Claude picks what serves the book best and explains why")
            Button { store.siriPitch(ref, comment: trimmed) } label: { lbl("Ask Siri", "apple.logo", icons) }
                .disabled(!hasIdeas || cardSet?.siriBusy == true).help(AppleAI.unavailableReason ?? "Siri reacts to the options and your comment, on this Mac")
            Button { store.museAbout(ref, trimmed); comment = "" } label: { lbl("Discuss in Muse", "bubble.left.and.bubble.right", icons) }
                .disabled(trimmed.isEmpty || store.museBusy).help("Talk it through in the Muse chat")
            Spacer(minLength: 8)
            Button { send(picked: Array(selected), comment: trimmed) } label: { Label(selected.isEmpty ? "Use my words" : "Send", systemImage: "arrow.up.circle.fill") }
                .buttonStyle(.borderedProminent).disabled(trimmed.isEmpty && selected.isEmpty)
                .help("Answer with the cards you tapped and/or your comment (Return). Your own words are checked for anything far off the usual way.")
        }.fixedSize(horizontal: !icons, vertical: false)
    }

    @ViewBuilder func lbl(_ t: String, _ i: String, _ icons: Bool) -> some View {
        if icons { Image(systemName: i) } else { Label(t, systemImage: i) }
    }

    func footer(idx: Int, answered: Bool) -> some View {
        HStack {
            Button { store.guideMove(step, from: ref.key, by: -1) } label: { Label("Back", systemImage: "chevron.left") }.disabled(idx == 0)
                .keyboardShortcut("[", modifiers: .command)
            Spacer()
            Group {
                Button { store.planFill(step) } label: { Label("Fill the rest for me", systemImage: "wand.and.stars") }
                    .disabled(store.planBusy).help("Claude drafts every open field of this \(step.noun ?? "page") from what you decided; guesses are flagged")
            }
            Button(answered ? "Next field" : "Skip for now") { store.guideMove(step, from: ref.key, by: 1) }
                .keyboardShortcut("]", modifiers: .command)
        }
    }

    func send(picked: [Int], comment c: String) {
        let t = c.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !picked.isEmpty || !t.isEmpty, !store.planBusy else { return }
        store.guideKey[step.id] = ref.key   // pin, so answering never makes the guide jump on its own
        if editing, store.value(ref) != editStart { store.editedRefs.insert(ref) }
        editing = false
        store.planAnswer(ref, picked: picked, comment: t)
        comment = ""; selected = []
    }
}

struct ReactBubble: View {
    let text: String
    var scale = 1.0
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "sparkles").font(.caption).foregroundStyle(.white).frame(width: 24, height: 24).background(Circle().fill(Theme.gradient))
            Text(text).font(.system(size: 15.5 * scale)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10).background(RoundedRectangle(cornerRadius: 12).fill(Theme.accent.opacity(0.08)))
    }
}

struct IdeaChoice: View {
    let number: Int
    let item: Suggestion
    var scale = 1.0
    let siriPick: Bool
    let selected: Bool
    let dimmed: Bool
    let toggle: () -> Void, use: () -> Void
    @State private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Text("\(number)").font(.system(size: 13 * scale, weight: .bold)).foregroundStyle(.white).frame(width: 24 * scale, height: 24 * scale).background(Circle().fill(Theme.gradient))
                Text(item.title).font(.system(size: 18 * scale, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if siriPick { Image(systemName: "apple.logo").font(.caption).foregroundStyle(.blue).help("Siri's pick") }
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").foregroundStyle(selected ? Theme.accent : Color.secondary.opacity(0.5))
            }
            Text(item.text).font(.system(size: 16 * scale)).foregroundStyle(.primary.opacity(0.78)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            if item.tells > 0 { Label("\(item.tells) AI-ish phrase\(item.tells == 1 ? "" : "s")", systemImage: "exclamationmark.triangle").font(.caption2).foregroundStyle(Theme.warn) }
            Spacer(minLength: 0)
            Button("Use this", action: use).buttonStyle(.borderedProminent).controlSize(.regular)
                .keyboardShortcut(KeyEquivalent(Character("\(number)")), modifiers: .command)
        }
        .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(selected ? Theme.accent.opacity(0.12) : Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? AnyShapeStyle(Theme.accent) : siriPick ? AnyShapeStyle(LinearGradient(colors: [.blue, .purple, .pink], startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(Color.primary.opacity(hover ? 0.22 : 0.08)), lineWidth: selected || siriPick ? 1.6 : 1))
        .opacity(dimmed ? 0.45 : 1)
        .scaleEffect(hover ? 1.01 : 1).animation(.easeOut(duration: 0.12), value: hover)
        .onHover { hover = $0 }
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
        .help("Click to select (select several to combine) · ⌘\(number) uses it right away")
    }
}

struct QuestionDots: View {
    @EnvironmentObject var store: ProjectStore
    let step: StepDef
    let keys: [String]
    let current: String
    var body: some View {
        if let e = store.currentEntry(step) {
            HStack(spacing: 4) {
                ForEach(keys, id: \.self) { k in
                    let r = FieldRef(step: step.id, entry: e.id, key: k)
                    Button { store.guideJump(step, to: k) } label: {
                        Circle().fill(k == current ? AnyShapeStyle(Theme.accent) : store.isAnswered(r) ? AnyShapeStyle(Theme.good) : AnyShapeStyle(Color.primary.opacity(0.15)))
                            .frame(width: k == current ? 9 : 7, height: k == current ? 9 : 7)
                    }.buttonStyle(.plain).help(store.fieldDef(r)?.label ?? k)
                }
            }
        }
    }
}

struct FinishedCard: View {
    @EnvironmentObject var store: ProjectStore
    @AppStorage("textScale") private var baseScale = 1.0
    /// Without the Muse column the card has the whole window, so the text grows too.
    private var scale: Double { baseScale * (store.showMuse ? 1 : 1.25) }
    let step: StepDef
    var body: some View {
        let open = store.currentEntry(step).map { e in store.guideKeys(step).filter { !store.isAnswered(FieldRef(step: step.id, entry: e.id, key: $0)) } } ?? []
        let next = Schema.steps.firstIndex(where: { $0.id == step.id }).flatMap { $0 + 1 < Schema.steps.count ? Schema.steps[$0 + 1] : nil }
        let ek = store.currentEntry(step).map { "\(step.id):\($0.id.uuidString)" } ?? ""
        let checking = store.planBusy && (store.project?.planFixing == ek || store.pendingCheck != nil)
        let checked = store.project?.planChecked.contains(ek) ?? false
        VStack(spacing: 14) {
            Image(systemName: open.isEmpty ? "checkmark.seal.fill" : "flag.checkered").font(.system(size: 38)).foregroundStyle(open.isEmpty ? AnyShapeStyle(Theme.good) : AnyShapeStyle(Theme.gradient))
            Text(open.isEmpty ? "\(entryTitle) is done" : "End of \(entryTitle)").font(.system(size: 26, weight: .bold, design: .serif))
            Text(open.isEmpty ? "Every question here has an answer." : "\(open.count) question\(open.count == 1 ? " is" : "s are") still open. You can come back any time.")
                .font(.system(size: 16 * scale)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if checking {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Checking whether it all holds together…").font(.system(size: 16 * scale)) }
                    .padding(12).background(RoundedRectangle(cornerRadius: 10).fill(Theme.accent.opacity(0.08)))
            } else if checked {
                VStack(spacing: 4) {
                    Label("Plausibility check passed", systemImage: "checkmark.shield.fill").font(.system(size: 16 * scale, weight: .semibold)).foregroundStyle(Theme.good)
                    if let n = store.checkNote[ek], !n.isEmpty { Text(n).font(.system(size: 15 * scale)).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
                }
            } else if let e = store.planError, store.project?.planFixing == ek {
                Text(e).font(.callout).foregroundStyle(Theme.bad).lineLimit(3)
            }
            HStack(spacing: 10) {
                if let k = open.first { Button { store.guideJump(step, to: k) } label: { Label("Answer the open ones", systemImage: "arrow.uturn.backward") } }
                if let e = store.currentEntry(step) {
                    Button { store.planCheck(step, entry: e.id) } label: { Label(checked ? "Check again" : "Check plausibility", systemImage: "checkmark.shield") }
                        .disabled(store.planBusy).help("Claude tests what you decided against the research and the rest of the bible, then you fix what doesn't hold up")
                }
                Button { store.findHoles(step); store.guideKey[step.id] = nil; store.guideDone[step.id] = false } label: { Label("Find holes", systemImage: "magnifyingglass") }
                    .disabled(store.holesBusy || store.busyLabel != nil)
                if let noun = step.noun { Button { store.guideAddEntry(step) } label: { Label("Add another \(noun)", systemImage: "plus") } }
                if let n = next { Button { store.selectedStep = n.id } label: { Label("Next: \(n.title)", systemImage: "arrow.right") }.buttonStyle(.borderedProminent) }
            }.controlSize(.large)
        }
        .frame(maxWidth: .infinity).padding(32).popupCard()
    }
    var entryTitle: String {
        guard step.repeating, let e = store.currentEntry(step), !e.name.isEmpty else { return step.title }
        return e.name
    }
}

/// The very first card of a new novel: what the author already has in mind, so Claude starts from it.
struct SparkCard: View {
    @EnvironmentObject var store: ProjectStore
    @State private var idea = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "lightbulb.max.fill").foregroundStyle(Theme.gradient)
                Text("Before we start").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
            }
            Text("Do you have an idea in mind?").font(.system(size: 26, weight: .bold, design: .serif))
            Text("Anything counts: a scene, a character, a world, a “what if”, a feeling, a book you wish existed. A few words are enough. Claude builds the first questions from it, so the plan starts with your story instead of a random one.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $idea).font(.system(size: 15)).scrollContentBackground(.hidden).padding(8).frame(minHeight: 120, maxHeight: 260)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.12)))
            HStack {
                Button { store.setSpark("") } label: { Label("No idea yet, show me directions", systemImage: "safari") }
                    .help("Claude starts with four very different kinds of story to choose from")
                Spacer()
                Button { store.setSpark(idea) } label: { Label("Start with this idea", systemImage: "arrow.right.circle.fill") }
                    .buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.return, modifiers: .command)
                    .disabled(idea.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24).popupCard()
    }
}

/// A heads-up about an answer that strays from the usual way.
struct NoteView: View {
    @EnvironmentObject var store: ProjectStore
    let ref: FieldRef
    let note: AnswerNote
    @AppStorage("textScale") private var baseScale = 1.0
    /// Without the Muse column the card has the whole window, so the text grows too.
    private var scale: Double { baseScale * (store.showMuse ? 1 : 1.25) }
    var body: some View {
        let col = note.level >= 2 ? Theme.bad : Theme.warn
        VStack(alignment: .leading, spacing: 6) {
            Label(note.level >= 2 ? "This clashes with the bible or a core rule" : "Unusual choice", systemImage: note.level >= 2 ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                .font(.caption.weight(.bold)).foregroundStyle(col)
            Text(note.text).font(.system(size: 15 * scale)).fixedSize(horizontal: false, vertical: true)
            if !note.usual.isEmpty { Text("Usually: \(note.usual)").font(.system(size: 13.5 * scale)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Button("Keep it, it's intentional") { store.answerNotes[ref] = nil; if store.recentNoteRef == ref { store.recentNoteRef = nil } }
                Button("Ideas that fix this") { store.brainstorm(ref, steer: "Keep the author's intent but fix this: \(note.text)", popover: false) }
                Spacer()
                Text(note.offline ? "Lorewright check" : "Claude").font(.caption2).foregroundStyle(.tertiary)
            }.controlSize(.small)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(col.opacity(0.1)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(col.opacity(0.3)))
    }
}

struct NoteBanner: View {
    @EnvironmentObject var store: ProjectStore
    let ref: FieldRef
    let note: AnswerNote
    let step: StepDef
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: note.level >= 2 ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill").foregroundStyle(note.level >= 2 ? Theme.bad : Theme.warn)
            VStack(alignment: .leading, spacing: 2) {
                Text("About your answer to \(store.fieldDef(ref)?.label ?? "the last question")").font(.caption.weight(.bold))
                Text(note.text).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Go back") {
                if let e = store.entries(step.id).first(where: { $0.id == ref.entry }) { store.selectedEntry[step.id] = e.id }
                store.guideJump(step, to: ref.key); store.recentNoteRef = nil
            }
            Button("It's intentional") { store.answerNotes[ref] = nil; store.recentNoteRef = nil }
        }
        .controlSize(.small).padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(.regularMaterial))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke((note.level >= 2 ? Theme.bad : Theme.warn).opacity(0.4)))
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

/// Small animated gradient orb, so Siri's voice is recognisable at a glance.
struct SiriOrb: View {
    @State private var spin = false
    var body: some View {
        Circle().fill(AngularGradient(colors: [.blue, .purple, .pink, .orange, .blue], center: .center))
            .rotationEffect(.degrees(spin ? 360 : 0))
            .overlay(Circle().fill(.white.opacity(0.25)).blur(radius: 3).padding(6))
            .onAppear { withAnimation(.linear(duration: 6).repeatForever(autoreverses: false)) { spin = true } }
    }
}

extension View {
    /// The floating "pop-up" look of the guide's cards.
    func popupCard() -> some View {
        background(RoundedRectangle(cornerRadius: 18).fill(Color(nsColor: .windowBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.primary.opacity(0.08)))
            .shadow(color: .black.opacity(0.12), radius: 18, y: 8)
    }
}
