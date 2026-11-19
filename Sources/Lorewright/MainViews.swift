import SwiftUI
import AppKit

// MARK: - Welcome

struct WelcomeView: View {
    @EnvironmentObject var store: ProjectStore
    @State private var spark = ""
    @State private var toDelete: URL?
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "books.vertical.fill").font(.system(size: 44)).foregroundStyle(Theme.gradient)
                Text("Lorewright").font(.system(size: 40, weight: .bold, design: .serif))
                Text("Plan a fantasy web novel until no hole is left. Claude asks one small question at a time and builds the story bible with you. The title comes last, once you know what the book is.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Text("Your spark (optional)").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 6)
                TextField("A scene, a character, a “what if”… or leave it empty", text: $spark, axis: .vertical)
                    .textFieldStyle(.roundedBorder).lineLimit(2...5).onSubmit { store.create(spark: spark) }
                Button { store.create(spark: spark) } label: { Label("Start a new novel", systemImage: "sparkles").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                Spacer()
            }
            .padding(40).frame(width: 440)
            Divider()
            VStack(alignment: .leading) {
                Text("Your novels").font(.headline).padding(.bottom, 6)
                if store.projectList.isEmpty { Text("Nothing yet.").foregroundStyle(.secondary) }
                ScrollView { VStack(spacing: 8) {
                    ForEach(store.projectList, id: \.self) { u in
                        HStack(spacing: 8) {
                            Button { store.open(u) } label: {
                                HStack {
                                    Image(systemName: "book.closed.fill").foregroundStyle(Theme.accent)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(ProjectStore.title(of: u))
                                        let sub = ProjectStore.subtitle(of: u)
                                        if !sub.isEmpty { Text(sub).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                                    }
                                    Spacer(); Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                                }
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Button { toDelete = u } label: { Image(systemName: "trash") }.buttonStyle(.borderless).foregroundStyle(.secondary).help("Move this novel to the Trash")
                        }.card(12)
                    }
                } }
                Spacer()
            }.padding(40).frame(maxWidth: .infinity)
        }
        .onAppear { store.refreshList() }
        .confirmationDialog("Move “\(toDelete.map { ProjectStore.title(of: $0) } ?? "")” to the Trash?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } })) {
            Button("Move to Trash", role: .destructive) { if let u = toDelete { store.trash(u) }; toDelete = nil }
        } message: { Text("The whole story bible goes to the Trash. You can put it back from there until you empty it.") }
    }
}

// MARK: - Main layout

struct MainView: View {
    @EnvironmentObject var store: ProjectStore
    var body: some View {
        NavigationSplitView {
            SidebarView().navigationSplitViewColumnWidth(min: 250, ideal: 280, max: 340)
        } detail: {
            if let step = Schema.step(store.selectedStep) { StepView(step: step).id(step.id) }
        }
        .inspector(isPresented: $store.showMuse) { MuseView().inspectorColumnWidth(min: 260, ideal: 300, max: 440) }
        .navigationTitle(store.project.map { $0.title == ProjectStore.untitled ? "New novel" : $0.title } ?? "Lorewright")
        .toolbar {
            ToolbarItem(placement: .navigation) { Button { store.close() } label: { Label("All novels", systemImage: "chevron.backward") } }
            ToolbarItem { Button { store.showMuse.toggle() } label: { Label("Muse", systemImage: "bubble.left.and.text.bubble.right") }.help("Chat with Claude about this step") }
        }
        .sheet(isPresented: Binding(get: { !store.proposals.isEmpty }, set: { if !$0 { store.proposals = [] } })) { ProposalSheet() }
        .overlay(alignment: .bottom) { StatusPill().padding(.bottom, 14) }
    }
}

struct StatusPill: View {
    @EnvironmentObject var store: ProjectStore
    var body: some View {
        if let b = store.busyLabel {
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text(b) }.padding(.horizontal, 14).padding(.vertical, 9)
                .background(.regularMaterial, in: Capsule()).overlay(Capsule().stroke(Color.primary.opacity(0.1)))
        } else if let t = store.toast {
            Text(t).lineLimit(3).padding(.horizontal, 14).padding(.vertical, 9).frame(maxWidth: 560)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.1)))
                .onTapGesture { store.toast = nil }
        }
    }
}

// MARK: - Sidebar: the steps and where you are

struct SidebarView: View {
    @EnvironmentObject var store: ProjectStore
    var body: some View {
        List(selection: Binding<String?>(get: { store.selectedStep }, set: { if let v = $0 { store.selectedStep = v } })) {
            VStack(alignment: .leading, spacing: 8) {
                HStack { Text("Story bible").font(.headline); Spacer(); Text("\(Int(store.overallProgress * 100))%").font(.headline).foregroundStyle(Theme.accent) }
                ProgressView(value: store.overallProgress).tint(Theme.accent)
                if let n = store.nextStep {
                    Button { store.selectedStep = n.id } label: { Label("Next: \(n.title)", systemImage: "arrow.right.circle.fill").font(.callout) }.buttonStyle(.link)
                } else { Label("Everything is filled in. Run the checks.", systemImage: "checkmark.seal.fill").font(.callout).foregroundStyle(Theme.good) }
            }.padding(.vertical, 6).selectionDisabled()
            ForEach(Schema.phases, id: \.name) { phase in
                Section(phase.name) { ForEach(phase.steps) { StepRow(step: $0).tag($0.id) } }
            }
        }
        .listStyle(.sidebar)
    }
}

struct StepRow: View {
    @EnvironmentObject var store: ProjectStore
    let step: StepDef
    var body: some View {
        let prog = store.progress(step)
        let done = store.isComplete(step)
        let current = store.selectedStep == step.id
        HStack(spacing: 9) {
            ZStack {
                if done { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good) }
                else {
                    Circle().stroke(Color.primary.opacity(0.18), lineWidth: 2)
                    Circle().trim(from: 0, to: prog).stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round)).rotationEffect(.degrees(-90))
                    if current { Circle().fill(Theme.accent).frame(width: 7, height: 7) }
                }
            }.frame(width: 17, height: 17)
            Image(systemName: step.icon).frame(width: 18).foregroundStyle(current ? Theme.accent : .secondary)
            Text(step.title).fontWeight(current ? .semibold : .regular).lineLimit(1)
            Spacer()
            if step.repeating && !store.entries(step.id).isEmpty { Text("\(store.entries(step.id).count)").font(.caption2).foregroundStyle(.secondary).padding(.horizontal, 6).padding(.vertical, 1).background(Capsule().fill(Color.primary.opacity(0.08))) }
        }.padding(.vertical, 2)
    }
}

// MARK: - Step page

struct StepView: View {
    @EnvironmentObject var store: ProjectStore
    let step: StepDef
    @State private var showDraft = false
    @State private var confirmDelete = false

    @AppStorage("guided") private var guided = true
    @State private var showStyleLab = false

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header.id("top")
                switch step.special {
                case "checks": ChecksView()
                case "export": ExportView()
                default:
                    if guided && !step.fields.isEmpty {
                        if step.special == "style" {
                            DisclosureGroup(isExpanded: $showStyleLab) { StyleLab().padding(.top, 8) } label: {
                                Label("Style Lab: capture a voice from a sample first (optional)", systemImage: "waveform.and.magnifyingglass").font(.callout)
                            }
                        }
                        if step.special == "timeline" { TimelineCard() }
                        GuideView(step: step)
                    } else {
                        if step.special == "style" { StyleLab() }
                        if step.special == "timeline" { TimelineCard() }
                        entryBar
                        if let e = store.currentEntry(step) {
                            ForEach(step.fields) { f in FieldCard(step: step, entry: e, field: f).id("\(e.id)-\(f.key)") }
                            nextButton
                        }
                    }
                }
            }
            .padding(.horizontal, 32).padding(.vertical, 26).frame(maxWidth: guided ? 860 : 900).frame(maxWidth: .infinity)
        }
        .background(guided ? AnyShapeStyle(LinearGradient(colors: [Theme.accent.opacity(0.06), Theme.accent2.opacity(0.03), .clear], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.clear))
        .onChange(of: store.guideRef) { withAnimation { proxy.scrollTo("top", anchor: .top) } }
        }
        .onAppear { store.ensureEntry(step) }
        .sheet(isPresented: $showDraft) { DraftSeedSheet(step: step) }
    }

    var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: step.icon).font(.title2).foregroundStyle(Theme.gradient)
                Text(step.title).font(.system(size: 30, weight: .bold, design: .serif)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
                if !step.fields.isEmpty {
                    Picker("", selection: $guided) {
                        Label("Guided", systemImage: "rectangle.stack").tag(true)
                        Label("All fields", systemImage: "list.bullet.rectangle").tag(false)
                    }.pickerStyle(.segmented).labelsHidden().fixedSize().help("Guided: one question at a time with ideas. All fields: the full story-bible form.")
                    Menu {
                        Button { store.findHoles(step) } label: { Label("Find holes", systemImage: "magnifyingglass") }.disabled(store.holesBusy || store.busyLabel != nil)
                        Button { showDraft = true } label: { Label("Draft every empty field…", systemImage: "sparkles") }.disabled(store.busyLabel != nil || store.currentEntry(step) == nil)
                    } label: { Image(systemName: "wand.and.stars") }.menuStyle(.borderlessButton).fixedSize().help("Find holes · Draft the whole step")
                }
            }
            Text(step.intro).foregroundStyle(.secondary)
            if !step.fields.isEmpty && !guided {
                HStack(spacing: 10) {
                    ProgressView(value: store.progress(step)).tint(store.isComplete(step) ? Theme.good : Theme.accent).frame(maxWidth: 260)
                    Text(store.isComplete(step) ? "Complete" : "\(Int(store.progress(step) * 100))% of required fields").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder var entryBar: some View {
        if let noun = step.noun {
            VStack(alignment: .leading, spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.entries(step.id)) { e in
                            let sel = store.currentEntry(step)?.id == e.id
                            Button { store.selectedEntry[step.id] = e.id } label: {
                                Text(e.name.isEmpty ? "New \(noun)" : e.name).padding(.horizontal, 12).padding(.vertical, 6)
                                    .background(Capsule().fill(sel ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.primary.opacity(0.07))))
                                    .foregroundStyle(sel ? Color.white : Color.primary)
                            }.buttonStyle(.plain)
                        }
                        Button { store.addEntry(step) } label: { Label("Add \(noun)", systemImage: "plus") }.buttonStyle(.bordered).controlSize(.small)
                    }
                }
                if let e = store.currentEntry(step) {
                    HStack {
                        TextField("Name this \(noun)", text: store.nameBinding(step.id, e.id)).textFieldStyle(.plain).font(.system(size: 22, weight: .semibold, design: .serif))
                        Spacer()
                        Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }.buttonStyle(.borderless)
                            .confirmationDialog("Delete this \(noun)?", isPresented: $confirmDelete) { Button("Delete", role: .destructive) { store.deleteEntry(step, e.id) } }
                    }
                } else {
                    Text("Add your first \(noun) to begin.").foregroundStyle(.secondary)
                }
                if step.minEntries > 0 { Text("Needs at least \(step.minEntries) · you have \(store.entries(step.id).count)").font(.caption).foregroundStyle(store.entries(step.id).count >= step.minEntries ? Theme.good : Theme.warn) }
            }
        }
    }

    @ViewBuilder var nextButton: some View {
        if let i = Schema.steps.firstIndex(where: { $0.id == step.id }), i + 1 < Schema.steps.count {
            HStack { Spacer(); Button { store.selectedStep = Schema.steps[i + 1].id } label: { Label("Continue: \(Schema.steps[i + 1].title)", systemImage: "arrow.right") }.controlSize(.large) }
        }
    }
}

// MARK: - Field card with brainstorm popup

struct FieldCard: View {
    @EnvironmentObject var store: ProjectStore
    let step: StepDef
    let entry: Entry
    let field: FieldDef
    var ref: FieldRef { FieldRef(step: step.id, entry: entry.id, key: field.key) }

    var body: some View {
        let text = store.value(ref)
        let tells = Tells.count(text)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(field.label).font(.headline)
                if field.required { Circle().fill(store.isFilled(field, text) ? Theme.good : Theme.warn).frame(width: 7, height: 7).help(store.isFilled(field, text) ? "Filled" : "Required") }
                Spacer()
                if tells >= 2 { Label("AI-like ×\(tells)", systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(Theme.warn)
                    .help(Tells.summary(text).map { "\($0.0) ×\($0.1)" }.joined(separator: ", ")) }
                Button { openIdeas() } label: {
                    if store.ideasRef == ref && store.ideasBusy { HStack(spacing: 4) { ProgressView().controlSize(.mini); Text("Thinking") } }
                    else if store.ideasRef == ref && !store.suggestions.isEmpty { Label("\(store.suggestions.count) ideas", systemImage: "sparkles") }
                    else { Label("Ideas", systemImage: "sparkles") }
                }.buttonStyle(.bordered).controlSize(.small)
                    .popover(isPresented: Binding(get: { store.activeRef == ref }, set: { if !$0 { store.activeRef = nil } }), arrowEdge: .trailing) { IdeasPopover(ref: ref, field: field) }
                Menu {
                    Button("Humanize this text") { store.humanize(ref) }.disabled(wordCount(text) < 4)
                    Button("Ask Siri (on this Mac)") { store.appleOpinionOnField(ref) }.disabled(wordCount(text) < 4)
                    Button("Is this unusual?") { store.conventionCheck(ref) }.disabled(wordCount(text) < 1)
                } label: { Image(systemName: "ellipsis.circle") }.menuStyle(.borderlessButton).fixedSize()
            }
            Text(field.hint).font(.caption).foregroundStyle(.secondary)
            if let q = store.holes[ref] {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "questionmark.circle.fill").foregroundStyle(Theme.warn)
                    Text(q).font(.callout)
                    Spacer()
                    Button("Brainstorm") { store.brainstorm(ref, steer: "Answer this open question: \(q)") }.controlSize(.small)
                }.padding(10).background(RoundedRectangle(cornerRadius: 8).fill(Theme.warn.opacity(0.12)))
            }
            TextEditor(text: store.binding(ref))
                .font(.system(size: 14)).scrollContentBackground(.hidden).padding(6)
                .frame(height: height(text))
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.1)))
            if wordCount(text) > 0 { Text("\(wordCount(text)) words").font(.caption2).foregroundStyle(.tertiary) }
            if store.checkingRefs.contains(ref) { HStack(spacing: 6) { ProgressView().controlSize(.mini); Text("Checking…").font(.caption).foregroundStyle(.secondary) } }
            if let n = store.answerNotes[ref] { NoteView(ref: ref, note: n) }
        }
        .card()
    }

    func openIdeas() {
        if store.ideasRef == ref && (store.ideasBusy || !store.suggestions.isEmpty || store.ideasError != nil) { store.activeRef = ref } else { store.brainstorm(ref) }
    }

    func height(_ t: String) -> CGFloat {
        if !field.long { return 38 }
        let lines = t.components(separatedBy: "\n").reduce(0) { $0 + max(1, $1.count / 95 + 1) }
        return CGFloat(min(max(lines, 4), 14)) * 20 + 16
    }
}

struct IdeasPopover: View {
    @EnvironmentObject var store: ProjectStore
    let ref: FieldRef
    let field: FieldDef
    @State private var steer = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Image(systemName: "sparkles").foregroundStyle(Theme.gradient); Text("Ideas for \(field.label)").font(.headline); Spacer() }
            HStack {
                TextField("Steer: darker, tie it to the guild, less obvious…", text: $steer).textFieldStyle(.roundedBorder).onSubmit { store.brainstorm(ref, steer: steer) }
                Button("Again") { store.brainstorm(ref, steer: steer) }.disabled(store.ideasBusy)
            }
            if store.ideasBusy { HStack { ProgressView().controlSize(.small); Text("Claude is thinking…").foregroundStyle(.secondary) }.padding(.vertical, 20) }
            if let e = store.ideasError { Text(e).foregroundStyle(Theme.bad).font(.callout) }
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(store.suggestions) { s in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack { Text(s.title).font(.subheadline.weight(.semibold)); Spacer()
                                if s.tells > 0 { Label("\(s.tells) AI-ish", systemImage: "exclamationmark.triangle").font(.caption2).foregroundStyle(Theme.warn) } }
                            Text(s.text).font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                            if !s.why.isEmpty { Text(s.why).font(.caption).foregroundStyle(.secondary) }
                            if let o = s.opinion { Label(o, systemImage: "apple.logo").font(.caption).padding(8).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06))) }
                            HStack {
                                Button("Use") { store.setValue(ref, s.text); store.activeRef = nil }.buttonStyle(.borderedProminent).controlSize(.small)
                                Button("Add") { let c = store.value(ref); store.setValue(ref, c.isEmpty ? s.text : c + "\n\n" + s.text); store.activeRef = nil }.controlSize(.small)
                                Button { store.appleOpinion(s, ref: ref) } label: { Label("Ask Siri", systemImage: "apple.logo") }.controlSize(.small).disabled(s.opinion != nil)
                                Spacer()
                                Button { store.brainstorm(ref, steer: "More like this one, with variations: \(s.text)") } label: { Text("More like this") }.controlSize(.small).buttonStyle(.link)
                            }
                        }.card(12)
                    }
                }
            }.frame(maxHeight: 420)
        }
        .padding(16).frame(width: 520)
    }
}

// MARK: - Draft seed and proposal sheets

struct DraftSeedSheet: View {
    @EnvironmentObject var store: ProjectStore
    @Environment(\.dismiss) var dismiss
    let step: StepDef
    @State private var seed = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Draft \(store.currentEntry(step).map { $0.name.isEmpty ? step.title : $0.name } ?? step.title)").font(.title2.bold())
            Text("Give Claude a spark in a few words (optional). It fills only the empty fields and shows you everything before anything is saved.").foregroundStyle(.secondary)
            TextEditor(text: $seed).frame(height: 110).padding(6).background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor))).overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.12)))
            HStack { Spacer(); Button("Cancel") { dismiss() }
                Button("Draft") { if let e = store.currentEntry(step) { store.draft(step: step, entry: e, seed: seed) }; dismiss() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction) }
        }.padding(24).frame(width: 520)
    }
}

struct ProposalSheet: View {
    @EnvironmentObject var store: ProjectStore
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.proposalTitle).font(.title2.bold())
            Text("Untick anything you don't want. Nothing changes until you apply.").foregroundStyle(.secondary)
            ScrollView {
                VStack(spacing: 10) {
                    ForEach($store.proposals) { $p in
                        VStack(alignment: .leading, spacing: 6) {
                            Toggle(isOn: $p.include) { Text(p.label).font(.headline) }
                            if !p.old.isEmpty { Text(p.old).font(.callout).strikethrough().foregroundStyle(.secondary).lineLimit(5) }
                            TextEditor(text: $p.new).font(.callout).frame(height: 90).scrollContentBackground(.hidden).padding(4)
                                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                        }.card(12)
                    }
                }
            }
            HStack { Spacer(); Button("Discard") { store.proposals = [] }
                Button("Apply \(store.proposals.filter(\.include).count)") { store.applyProposals() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction) }
        }.padding(24).frame(width: 640, height: 600)
    }
}

// MARK: - Muse chat (free brainstorming)

struct MuseView: View {
    @EnvironmentObject var store: ProjectStore
    @State private var text = ""
    var body: some View {
        VStack(spacing: 0) {
            HStack { Image(systemName: "bubble.left.and.text.bubble.right").foregroundStyle(Theme.gradient); Text("Muse").font(.headline); Spacer() }.padding(12)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if store.museMessages.isEmpty { Text("Think out loud. Muse knows your bible, the question on screen and the four ideas, so you can say “combine 1 and 3” or “why not a curse instead?”.").foregroundStyle(.secondary).font(.callout) }
                    ForEach(store.museMessages) { m in
                        VStack(alignment: m.mine ? .trailing : .leading, spacing: 4) {
                            Text(m.text).textSelection(.enabled).font(.callout).padding(10).frame(maxWidth: .infinity, alignment: m.mine ? .trailing : .leading)
                                .background(RoundedRectangle(cornerRadius: 10).fill(m.mine ? Theme.accent.opacity(0.18) : Color.primary.opacity(0.06)))
                            if !m.mine, !m.text.hasPrefix("⚠︎"), let r = store.guideRef, let f = store.fieldDef(r) {
                                Button { store.setValue(r, m.text) } label: { Label("Use as \(f.label)", systemImage: "arrow.down.doc") }.buttonStyle(.link).font(.caption)
                            }
                        }.id(m.id)
                    }
                    if store.museBusy { ProgressView().controlSize(.small).id("busy") }
                }.padding(12)
            }
            .defaultScrollAnchor(.bottom)
            Divider()
            HStack {
                TextField("Ask, pitch, or push back…", text: $text, axis: .vertical).textFieldStyle(.roundedBorder).lineLimit(1...4).onSubmit(send)
                Button(action: send) { Image(systemName: "arrow.up.circle.fill").font(.title2) }.buttonStyle(.plain).disabled(text.isEmpty || store.museBusy)
            }.padding(12)
        }
    }
    func send() { let t = text.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }; text = ""; store.muse(t) }
}
