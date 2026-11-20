import SwiftUI
import AppKit

// MARK: - The window of an open novel: phases | chat | bible

struct NovelView: View {
    @EnvironmentObject var library: Library
    @ObservedObject var planner: Planner
    @AppStorage("hideBible") private var hideBible = false

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(planner: planner).frame(width: 220)
            Divider()
            ChatPane(planner: planner).frame(minWidth: 480, maxWidth: .infinity)
            if !hideBible {
                Divider()
                BiblePanel(planner: planner).frame(width: 360)
            }
        }
        .background(Theme.paper)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button { library.closeNovel() } label: { Label("Library", systemImage: "chevron.left") }.help("Back to all novels")
            }
            ToolbarItem(placement: .principal) { Text(planner.project.displayTitle).font(.headline) }
            ToolbarItem(placement: .primaryAction) {
                Button { hideBible.toggle() } label: { Label("Story Bible", systemImage: "sidebar.right") }.help("Show or hide the story bible (⌘B)")
            }
        }
    }
}

// MARK: - Sidebar: where the plan stands

struct Sidebar: View {
    @ObservedObject var planner: Planner
    var p: Project { planner.project }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    Text("PLAN").scaled(11, .semibold).foregroundStyle(.secondary).padding(.horizontal, 10).padding(.bottom, 4)
                    ForEach(Workflow.phases) { ph in PhaseRow(planner: planner, phase: ph) }

                    Text("FINAL CHECK").scaled(11, .semibold).foregroundStyle(.secondary).padding(.horizontal, 10).padding(.top, 18).padding(.bottom, 4)
                    checkBlock
                }
                .padding(10)
            }
            Divider()
            HStack {
                Button { NSWorkspace.shared.reveal(planner.folder.appendingPathComponent("Story Bible.md")) } label: { Label("Story Bible.md", systemImage: "doc.text") }
                    .buttonStyle(.borderless).scaled(12).help("Show the exported bible in Finder")
                Spacer()
            }
            .padding(12)
        }
        .background(Theme.panel)
    }

    @ViewBuilder var checkBlock: some View {
        switch p.stage {
        case .checking:
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Prompts.areas, id: \.id) { a in
                    HStack(spacing: 8) {
                        let st = planner.checking[a.title] ?? "running"
                        if st == "running" { ProgressView().controlSize(.small) }
                        else { Image(systemName: st == "done" ? "checkmark.circle.fill" : "exclamationmark.circle").foregroundStyle(st == "done" ? Theme.good : Theme.warn) }
                        Text(a.title).scaled(13)
                    }
                }
            }.padding(.horizontal, 10)
        case .finetune, .done:
            VStack(alignment: .leading, spacing: 4) {
                if p.findings.isEmpty { Text("Nothing to fix.").scaled(13).foregroundStyle(.secondary).padding(.horizontal, 10) }
                ForEach(p.findings) { f in FindingRow(finding: f) }
                Button { planner.runCheck() } label: { Label(p.stage == .done ? "Check again" : "Run the check again", systemImage: "arrow.clockwise") }
                    .buttonStyle(.borderless).scaled(12).padding(.horizontal, 10).padding(.top, 8).disabled(planner.busy)
            }
        case .planning:
            VStack(alignment: .leading, spacing: 8) {
                Text("Runs by itself when the plan is complete: the whole bible against the Writer's Reference, then we fix what's missing together.")
                    .scaled(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button { planner.runCheck() } label: { Label("Check now", systemImage: "checklist") }
                    .controlSize(.small).disabled(planner.busy || p.bible.isEmpty)
            }.padding(.horizontal, 10)
        }
    }
}

struct PhaseRow: View {
    @ObservedObject var planner: Planner
    var phase: PhaseDef
    @State private var hover = false

    var body: some View {
        let st = planner.project.phaseStatus[phase.id]
        let current = planner.project.stage == .planning && planner.project.currentPhase == phase.id
        let prog = planner.project.bible.progress(phase.id)
        Button { planner.goto(phase) } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle().stroke(Color.primary.opacity(0.12), lineWidth: 2.5)
                    Circle().trim(from: 0, to: st == "done" ? 1 : prog).stroke(st == "done" ? Theme.good : Theme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90))
                    if st == "done" { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.good) }
                }
                .frame(width: 18, height: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(phase.title).scaled(13.5, current || st == "active" ? .semibold : .regular).foregroundStyle(st == "done" ? .secondary : .primary)
                }
                Spacer()
                Image(systemName: phase.symbol).scaled(11).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(current ? Theme.accent.opacity(0.12) : hover ? Color.primary.opacity(0.05) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("Work on \(phase.title) now: \(phase.goal)")
    }
}

struct FindingRow: View {
    var finding: Finding
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: finding.status == .fixed ? "checkmark.circle.fill" : finding.status == .skipped ? "minus.circle" : "circle.fill")
                .scaled(finding.status == .open ? 7 : 12)
                .foregroundStyle(finding.status == .fixed ? Theme.good : finding.status == .skipped ? Color.secondary : [Color.secondary, Theme.warn, Theme.bad][finding.severity])
                .frame(width: 14, height: 16)
            Text(finding.title).scaled(12.5).foregroundStyle(finding.status == .open ? .primary : .secondary)
                .strikethrough(finding.status == .fixed, color: .secondary).lineLimit(2)
        }
        .padding(.horizontal, 10).padding(.vertical, 2)
        .help("\(finding.area) · \(finding.severityName)\n\(finding.problem)\nFix: \(finding.fix)")
    }
}

// MARK: - The chat

struct ChatPane: View {
    @ObservedObject var planner: Planner
    @State private var draft = ""
    @State private var picked: Set<Int> = []
    @FocusState private var focused: Bool

    var openAsk: ChatMessage? {
        guard !planner.busy, let m = planner.project.messages.last(where: { $0.ask != nil }), !m.answered,
              planner.project.messages.last?.id == m.id else { return nil }
        return m
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(planner.project.messages) { m in MessageRow(message: m, isOpen: m.id == openAsk?.id).id(m.id) }
                        if planner.busy && planner.project.stage != .checking { LiveRow(text: Reply.visible(planner.live), writingBible: planner.earlyAsk != nil).id("live") }
                        if let e = planner.error { ErrorRow(text: e) { planner.retry() }.id("error") }
                        Color.clear.frame(height: 4).id("bottom")
                    }
                    .padding(.horizontal, 28).padding(.top, 24).padding(.bottom, 12)
                    .frame(maxWidth: 820).frame(maxWidth: .infinity)
                }
                .onChange(of: planner.project.messages.count) { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("bottom", anchor: .bottom) } }
                .onChange(of: planner.live.count / 80) { proxy.scrollTo("bottom", anchor: .bottom) }
                .onChange(of: openAsk?.id) { picked = []; proxy.scrollTo("bottom", anchor: .bottom) }
                .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
            }

            VStack(spacing: 10) {
                if let m = openAsk, let ask = m.ask {
                    AskCard(ask: ask, picked: $picked, onSend: { submit() }, onMore: { planner.more(m.id, steer: draft); draft = "" }, onDecide: { planner.decide(m.id) })
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if let ask = planner.earlyAsk, !planner.hasQueued {
                    AskCard(ask: ask, picked: $picked, onSend: { submit() }, onMore: nil, onDecide: nil)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if planner.needsNudge && draft.isEmpty {
                    HStack {
                        Button { planner.goOn() } label: { Label("Continue", systemImage: "arrow.right") }.controlSize(.large)
                        Text("or write to Claude below").scaled(12).foregroundStyle(.secondary)
                        Spacer()
                    }
                }
                Composer(draft: $draft, focused: $focused, placeholder: placeholder, canSend: canSend, busy: planner.busy) { submit() }
            }
            .padding(.horizontal, 28).padding(.bottom, 18).padding(.top, 6)
            .frame(maxWidth: 820).frame(maxWidth: .infinity)
            .animation(.easeOut(duration: 0.18), value: openAsk?.id)
            .animation(.easeOut(duration: 0.18), value: planner.earlyAsk)
        }
        .onAppear { focused = true }
    }

    var placeholder: String {
        if planner.busy && planner.earlyAsk == nil { return "Claude is writing…" }
        if planner.hasQueued { return "Sending as soon as the bible is updated…" }
        guard let a = openAsk?.ask ?? planner.earlyAsk else { return "Write to Claude…" }
        return a.options.isEmpty ? "Write your answer…" : picked.isEmpty ? "Or write your own answer…" : "Add a thought to your pick (optional)…"
    }

    var canSend: Bool {
        let hasText = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if planner.busy { return planner.earlyAsk != nil && !planner.hasQueued && (hasText || !picked.isEmpty) }
        return hasText || (!picked.isEmpty && openAsk != nil)
    }

    func submit() {
        guard canSend else { return }
        if planner.busy {
            planner.queueAnswer(picked: Array(picked), text: draft)
            draft = ""; picked = []
            return
        }
        if let m = openAsk { planner.answer(m.id, picked: Array(picked), text: draft) } else { planner.send(draft) }
        draft = ""; picked = []
    }
}

struct MessageRow: View {
    var message: ChatMessage
    var isOpen: Bool

    var body: some View {
        switch message.role {
        case .author:
            HStack {
                Spacer(minLength: 80)
                MD(text: message.text, size: 15)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Theme.accent.opacity(0.13)))
            }
        case .note:
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "info.circle").scaled(12).foregroundStyle(.secondary).padding(.top, 2)
                MD(text: message.text, size: 13).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.035)))
        case .claude:
            HStack(alignment: .top, spacing: 12) {
                Avatar()
                VStack(alignment: .leading, spacing: 10) {
                    if !message.text.isEmpty { MD(text: message.text, size: 15.5) }
                    if !message.changes.isEmpty { Changes(items: message.changes) }
                    if let a = message.ask, !isOpen {
                        HStack(spacing: 6) {
                            Image(systemName: "questionmark.bubble").scaled(11)
                            Text(a.question).scaled(12.5)
                        }.foregroundStyle(.tertiary)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct Avatar: View {
    var body: some View {
        ZStack { Circle().fill(Theme.gradient); Image(systemName: "sparkle").font(.system(size: 12, weight: .bold)).foregroundStyle(.white) }
            .frame(width: 26, height: 26).padding(.top, 1)
    }
}

struct Changes: View {
    var items: [String]
    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "square.and.pencil").scaled(11).foregroundStyle(Theme.accent).padding(.top, 1)
            Text("Bible: " + items.prefix(8).joined(separator: " · ") + (items.count > 8 ? " · +\(items.count - 8)" : ""))
                .scaled(12).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(Capsule().fill(Theme.accent.opacity(0.07)))
    }
}

struct LiveRow: View {
    var text: String
    var writingBible = false
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Avatar()
            VStack(alignment: .leading, spacing: 8) {
                if text.isEmpty { TypingDots().padding(.top, 8) } else { MD(text: text, size: 15.5) }
            }
            Spacer(minLength: 0)
        }
    }
}

struct TypingDots: View {
    @State private var on = false
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3) { i in
                Circle().fill(Color.secondary).frame(width: 7, height: 7).opacity(on ? 0.9 : 0.25)
                    .animation(.easeInOut(duration: 0.55).repeatForever().delay(Double(i) * 0.18), value: on)
            }
        }.onAppear { on = true }
    }
}

struct ErrorRow: View {
    var text: String
    var retry: () -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.bad)
            Text(text).scaled(13).textSelection(.enabled)
            Spacer()
            Button("Try again", action: retry)
        }
        .padding(12).background(RoundedRectangle(cornerRadius: 10).fill(Theme.bad.opacity(0.08)))
    }
}

// MARK: - The pop-up card with options

struct AskCard: View {
    var ask: Ask
    @Binding var picked: Set<Int>
    var onSend: () -> Void
    var onMore: (() -> Void)?
    var onDecide: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if !ask.header.isEmpty {
                    Text(ask.header.uppercased()).scaled(10.5, .bold).foregroundStyle(Theme.accent)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(Theme.accent.opacity(0.12)))
                }
                if ask.multi == true { Text("pick any").scaled(11).foregroundStyle(.secondary) }
                Spacer()
                if ask.options.count > 1, let onMore, let onDecide {
                    Button(action: onMore) { Label("Other ideas", systemImage: "arrow.triangle.2.circlepath") }.help("New options for the same question. Text in the box below steers them.")
                    Button(action: onDecide) { Label("You decide", systemImage: "wand.and.stars") }.help("Claude picks what serves the book best")
                } else if onMore == nil {
                    HStack(spacing: 5) { ProgressView().controlSize(.mini); Text("updating the bible").scaled(11).foregroundStyle(.secondary) }
                }
            }
            .buttonStyle(.borderless).scaled(12)

            Text(ask.question).scaled(16, .semibold).fixedSize(horizontal: false, vertical: true)

            if !ask.options.isEmpty {
                VStack(spacing: 6) {
                    ForEach(Array(ask.options.enumerated()), id: \.offset) { i, o in
                        OptionRow(index: i, option: o, selected: picked.contains(i), multi: ask.multi == true) {
                            if ask.multi == true { if picked.contains(i) { picked.remove(i) } else { picked.insert(i) } }
                            else { picked = picked == [i] ? [] : [i] }
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.accent.opacity(0.35), lineWidth: 1))
        .shadow(color: .black.opacity(0.08), radius: 14, y: 4)
    }
}

struct OptionRow: View {
    var index: Int
    var option: AskOption
    var selected: Bool
    var multi: Bool
    var onTap: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    if multi { RoundedRectangle(cornerRadius: 5).stroke(selected ? Theme.accent : Color.secondary.opacity(0.5), lineWidth: 1.5) }
                    else { Circle().fill(selected ? Theme.accent : Color.primary.opacity(0.07)) }
                    if selected && multi { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.accent) }
                    else { Text("\(index + 1)").scaled(12, .semibold).foregroundStyle(selected ? .white : .secondary) }
                }
                .frame(width: 24, height: 24)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(option.label).scaled(14.5, .semibold)
                        if option.recommended == true {
                            Text("Recommended").scaled(10.5, .medium).foregroundStyle(Theme.good)
                                .padding(.horizontal, 6).padding(.vertical, 1).background(Capsule().fill(Theme.good.opacity(0.12)))
                        }
                    }
                    if !option.description.isEmpty { Text(option.description).scaled(13).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 11).fill(selected ? Theme.accent.opacity(0.10) : hover ? Color.primary.opacity(0.045) : Color.primary.opacity(0.02)))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(selected ? Theme.accent.opacity(0.7) : Color.primary.opacity(0.06), lineWidth: selected ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(selected ? "Selected. Press Return or the arrow to send." : "Select")
    }
}

struct Composer: View {
    @Binding var draft: String
    var focused: FocusState<Bool>.Binding
    var placeholder: String
    var canSend: Bool
    var busy: Bool
    var send: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField(placeholder, text: $draft, axis: .vertical)
                .textFieldStyle(.plain).scaled(15).lineLimit(1...8)
                .focused(focused)
                .onSubmit { send() }
                .padding(.vertical, 6)
            Button(action: send) {
                Image(systemName: busy ? "ellipsis" : "arrow.up").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 30, height: 30).background(Circle().fill(canSend ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Color.secondary.opacity(0.3))))
            }
            .buttonStyle(.plain).disabled(!canSend).keyboardShortcut(.return, modifiers: .command)
        }
        .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 22).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.primary.opacity(0.12)))
    }
}

// MARK: - Light Markdown (bold, italic, lists, paragraphs)

struct MD: View {
    var text: String
    var size: CGFloat
    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.55) {
            ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, para in
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(para.enumerated()), id: \.offset) { _, line in
                        if let item = bullet(line) {
                            HStack(alignment: .firstTextBaseline, spacing: 7) { Text("•").scaled(size).foregroundStyle(.secondary); inline(item) }
                        } else { inline(line) }
                    }
                }
            }
        }
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
    }

    var paragraphs: [[String]] {
        text.components(separatedBy: "\n\n").map { $0.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }.filter { !$0.isEmpty }
    }

    func bullet(_ l: String) -> String? {
        let t = l.trimmingCharacters(in: .whitespaces)
        for p in ["- ", "* ", "• "] where t.hasPrefix(p) { return String(t.dropFirst(2)) }
        return nil
    }

    func inline(_ s: String) -> some View {
        let a = (try? AttributedString(markdown: s.replacingOccurrences(of: "#### ", with: "").replacingOccurrences(of: "### ", with: ""),
                                       options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
        return Text(a).scaled(size).lineSpacing(size * 0.22)
    }
}
