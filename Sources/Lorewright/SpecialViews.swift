import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Style Lab: capture an exact voice from a sample

struct StyleLab: View {
    @EnvironmentObject var store: ProjectStore
    @State private var url = ""
    @State private var loading = false
    @State private var scene = "A tired courier reaches a locked gate at night and has to talk her way in."

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Image(systemName: "waveform.and.magnifyingglass").foregroundStyle(Theme.gradient); Text("Style Lab").font(.headline); Spacer() }
            Text("Add one or more samples of the voice you want: an EPUB, PDF or text file, or a Royal Road / Scribble Hub chapter link. Lorewright measures the prose locally, then Claude turns the numbers and excerpts into rules your whole bible follows.")
                .font(.callout).foregroundStyle(.secondary)
            HStack {
                Button { pickFile() } label: { Label("Add file…", systemImage: "doc.badge.plus") }
                TextField("https://www.royalroad.com/fiction/…  or a chapter link", text: $url).textFieldStyle(.roundedBorder).onSubmit(addURL)
                Button("Add link", action: addURL).disabled(url.isEmpty || loading)
                if loading { ProgressView().controlSize(.small) }
            }
            ForEach(store.project?.samples ?? []) { s in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) { Text(s.name).font(.subheadline.weight(.semibold)); Text(s.stats.summary).font(.caption).foregroundStyle(.secondary) }
                    Spacer()
                    Button { store.project?.samples.removeAll { $0.id == s.id } } label: { Image(systemName: "xmark.circle") }.buttonStyle(.borderless)
                }.padding(10).background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
            }
            if !(store.project?.samples.isEmpty ?? true) {
                Button { store.analyzeStyle() } label: { Label("Capture voice with Claude", systemImage: "wand.and.stars") }.buttonStyle(.borderedProminent).disabled(store.busyLabel != nil)
                Divider()
                Text("Voice test").font(.subheadline.weight(.semibold))
                Text("Claude writes a short passage in the captured voice. The measured numbers are compared with your sample, so you can see how close the match is.").font(.caption).foregroundStyle(.secondary)
                HStack { TextField("Scene", text: $scene).textFieldStyle(.roundedBorder)
                    Button("Write test") { store.voiceTest(scene: scene) }.disabled(store.busyLabel != nil) }
                if !store.voiceText.isEmpty, let t = store.voiceStats, let ref = store.combinedStats() { voiceResult(t, ref) }
            }
        }.card()
    }

    @ViewBuilder func voiceResult(_ t: TextStats, _ r: TextStats) -> some View {
        Text(store.voiceText).font(.callout).textSelection(.enabled).padding(10).background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
        let rows: [(String, Double, Double)] = [("Avg sentence length", r.avgSentence, t.avgSentence), ("Sentence length spread", r.sdSentence, t.sdSentence),
            ("Short sentences %", r.shortShare * 100, t.shortShare * 100), ("Paragraph length", r.avgParagraph, t.avgParagraph),
            ("Dialogue %", r.dialogueShare * 100, t.dialogueShare * 100), ("-ly adverbs /1k", r.adverbsPer1k, t.adverbsPer1k), ("Em dashes /1k", r.dashPer1k, t.dashPer1k)]
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 4) {
            GridRow { Text("Measure").bold(); Text("Sample").bold(); Text("Test").bold(); Text("Match").bold() }.font(.caption)
            ForEach(rows, id: \.0) { row in
                let diff = abs(row.1 - row.2) / max(abs(row.1), 1)
                GridRow {
                    Text(row.0); Text(String(format: "%.1f", row.1)); Text(String(format: "%.1f", row.2))
                    Text(diff < 0.2 ? "close" : diff < 0.45 ? "off" : "far").foregroundStyle(diff < 0.2 ? Theme.good : diff < 0.45 ? Theme.warn : Theme.bad)
                }.font(.caption)
            }
        }
        Button { store.voiceRetune() } label: { Label("Retune to the sample's numbers", systemImage: "slider.horizontal.3") }.disabled(store.busyLabel != nil)
        let tc = Tells.count(store.voiceText)
        Text(tc == 0 ? "No AI tells found in the test passage." : "\(tc) AI tells in the test passage: " + Tells.summary(store.voiceText).map { "\($0.0) ×\($0.1)" }.joined(separator: ", ")).font(.caption).foregroundStyle(tc == 0 ? Theme.good : Theme.warn)
    }

    func pickFile() {
        let p = NSOpenPanel()
        p.allowedContentTypes = ["epub", "pdf", "txt", "md"].compactMap { UTType(filenameExtension: $0) }
        p.allowsMultipleSelection = true
        guard p.runModal() == .OK else { return }
        loading = true
        Task {
            for u in p.urls {
                do { let (n, t) = try await Samples.load(file: u); store.addSample(name: n, source: u.path, text: t) } catch { store.say(error.localizedDescription) }
            }
            loading = false
        }
    }

    func addURL() {
        guard !url.isEmpty else { return }
        loading = true
        let u = url
        Task {
            do { let (n, t) = try await Samples.fetch(u); store.addSample(name: n, source: u, text: t); url = "" } catch { store.say(error.localizedDescription) }
            loading = false
        }
    }
}

// MARK: - Timeline of breaker moments

func kindColor(_ k: String) -> Color {
    let s = k.lowercased()
    if s.contains("inciting") { return .blue }
    if s.contains("midpoint") { return Theme.accent }
    if s.contains("lost") || s.contains("low") || s.contains("death") { return Theme.bad }
    if s.contains("climax") { return .orange }
    if s.contains("reveal") { return .teal }
    if s.contains("betray") { return Theme.accent2 }
    if s.contains("power") { return Theme.good }
    return .gray
}

struct TimelineCard: View {
    @EnvironmentObject var store: ProjectStore
    var body: some View {
        let pts: [(Entry, Int)] = store.entries("breakers").compactMap { e in ints(e.values["chapter"] ?? "").first.map { (e, $0) } }.sorted { $0.1 < $1.1 }
        let arcs: [(String, Int, Int)] = store.entries("arcs").compactMap { a in
            let n = ints(a.values["span"] ?? ""); guard let s = n.first else { return nil }; return (a.name, s, n.count > 1 ? n[1] : s) }
        VStack(alignment: .leading, spacing: 8) {
            HStack { Image(systemName: "timeline.selection").foregroundStyle(Theme.gradient); Text("Breaker timeline").font(.headline); Spacer() }
            if pts.isEmpty {
                Text("Give each turning point a chapter number and it appears here, placed against your arcs.").font(.callout).foregroundStyle(.secondary)
            } else {
                let lo = min(pts.map(\.1).min() ?? 1, arcs.map(\.1).min() ?? 1), hi = max(pts.map(\.1).max() ?? 1, arcs.map(\.2).max() ?? 1, lo + 1)
                TimelinePlot(pts: pts, arcs: arcs, lo: lo, hi: hi).frame(height: 172)
            }
        }.card()
    }
}

// MARK: - Final checks

struct ChecksView: View {
    @EnvironmentObject var store: ProjectStore
    var body: some View {
        let all = store.offlineIssues + (store.project?.claudeReview ?? [])
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Button { store.runChecks() } label: { Label("Run checks", systemImage: "checklist") }.buttonStyle(.borderedProminent)
                Button { store.continuityReview() } label: { Label("Claude continuity review", systemImage: "sparkles") }.disabled(store.busyLabel != nil)
                Button { store.humanizeFlagged() } label: { Label("Humanize flagged text", systemImage: "wand.and.stars") }.disabled(store.busyLabel != nil)
            }
            Text("Checks cover open fields, broken references, chapter and arc arithmetic, setups without payoffs, thin secrets and AI-sounding text. The Claude review reads the entire bible for contradictions and gaps.").font(.callout).foregroundStyle(.secondary)
            if all.isEmpty { Text("Run the checks to see what is left.").foregroundStyle(.secondary).card() }
            else {
                HStack(spacing: 18) {
                    badge("\(all.filter { $0.level == 2 }.count) must fix", Theme.bad); badge("\(all.filter { $0.level == 1 }.count) should fix", Theme.warn); badge("\(all.filter { $0.level == 0 }.count) notes", .gray)
                }
                VStack(spacing: 8) {
                    ForEach(all) { i in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: i.level == 2 ? "xmark.octagon.fill" : i.level == 1 ? "exclamationmark.triangle.fill" : "info.circle.fill").foregroundStyle(i.level == 2 ? Theme.bad : i.level == 1 ? Theme.warn : .gray)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack { Text(i.place).font(.subheadline.weight(.semibold)); if i.fromClaude { Text("Claude").font(.caption2).padding(.horizontal, 5).background(Capsule().fill(Theme.accent.opacity(0.2))) } }
                                Text(i.text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer()
                            if let s = i.stepID { Button("Go") { store.selectedStep = s }.controlSize(.small) }
                        }.card(10)
                    }
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("Finish").font(.headline)
                Text(store.errorCount == 0 && !store.offlineIssues.isEmpty ? "No blocking problems. You can seal the bible and export it." : "Resolve the “must fix” items to seal the bible. You can still export a draft with open items marked.").font(.callout).foregroundStyle(.secondary)
                HStack {
                    Button { store.project?.sealed = true; store.exportAll(); store.selectedStep = "export" } label: { Label("Seal & export", systemImage: "checkmark.seal.fill") }
                        .buttonStyle(.borderedProminent).controlSize(.large).disabled(store.errorCount > 0 || store.offlineIssues.isEmpty)
                    Button("Export draft anyway") { store.exportAll(); store.selectedStep = "export" }
                }
            }.card()
        }
        .onAppear { if store.offlineIssues.isEmpty { store.runChecks() } }
    }
    func badge(_ t: String, _ c: Color) -> some View { Text(t).font(.callout.weight(.semibold)).foregroundStyle(c) }
}

// MARK: - Export

struct ExportView: View {
    @EnvironmentObject var store: ProjectStore
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if store.project?.sealed == true { Label("Sealed: every check passed.", systemImage: "checkmark.seal.fill").foregroundStyle(Theme.good) }
            VStack(alignment: .leading, spacing: 6) {
                Text("What you get").font(.headline)
                ForEach([("Story Bible.md", "The complete bible in Markdown, with OPEN markers for anything unanswered."),
                         ("Story Bible (editable).docx", "The same content as a Word/Pages document for comfortable reading and editing."),
                         ("Timeline.md", "Breaker moments in chapter order."), ("Brief.md", "A compact version for an AI to read before writing chapters, including the negative prompt sheet."),
                         ("Negative Prompt Sheet.md", "How not to sound like AI, plus your own banned list.")], id: \.0) { item in Label { Text("**\(item.0)** — \(item.1)") } icon: { Image(systemName: "doc.text") } }
            }.card()
            HStack {
                Button { store.exportAll(); store.say("Exported.") } label: { Label("Export everything", systemImage: "square.and.arrow.up") }.buttonStyle(.borderedProminent).controlSize(.large)
                Button { store.reveal() } label: { Label("Show in Finder", systemImage: "folder") }.controlSize(.large)
            }
            ForEach(store.exported, id: \.self) { u in Label(u.lastPathComponent, systemImage: "checkmark.circle.fill").foregroundStyle(Theme.good).font(.callout) }
        }
    }
}

struct TimelinePlot: View {
    @EnvironmentObject var store: ProjectStore
    let pts: [(Entry, Int)]
    let arcs: [(String, Int, Int)]
    let lo: Int, hi: Int

    var body: some View {
        GeometryReader { g in
            let w = g.size.width - 60
            ZStack(alignment: .topLeading) {
                ForEach(Array(arcs.enumerated()), id: \.offset) { i, a in
                    RoundedRectangle(cornerRadius: 5).fill(Theme.accent.opacity(i % 2 == 0 ? 0.14 : 0.07))
                        .frame(width: max(x(a.2, w) - x(a.1, w), 8), height: 22).position(x: (x(a.1, w) + x(a.2, w)) / 2, y: 88)
                    Text(a.0).font(.system(size: 9)).foregroundStyle(.secondary).position(x: (x(a.1, w) + x(a.2, w)) / 2, y: 88)
                }
                Rectangle().fill(Color.primary.opacity(0.25)).frame(width: w, height: 2).position(x: 30 + w / 2, y: 88)
                ForEach(Array(pts.enumerated()), id: \.offset) { i, p in marker(i, p, w, g.size.width) }
            }
        }
    }

    func x(_ c: Int, _ w: CGFloat) -> CGFloat { 30 + CGFloat(c - lo) / CGFloat(hi - lo) * w }

    @ViewBuilder func marker(_ i: Int, _ p: (Entry, Int), _ w: CGFloat, _ total: CGFloat) -> some View {
        let up = i % 2 == 0
        let px = x(p.1, w)
        let col = kindColor(p.0.values["kind"] ?? "")
        Path { path in path.move(to: CGPoint(x: px, y: 88)); path.addLine(to: CGPoint(x: px, y: up ? 50 : 126)) }.stroke(col.opacity(0.5), lineWidth: 1)
        Circle().fill(col).frame(width: 12, height: 12).position(x: px, y: 88)
        Button { store.selectedEntry["breakers"] = p.0.id } label: {
            VStack(spacing: 1) {
                Text("Ch. \(p.1)").font(.system(size: 9, weight: .bold))
                Text(p.0.name.isEmpty ? (p.0.values["kind"] ?? "") : p.0.name).font(.system(size: 10)).lineLimit(1)
            }.frame(width: 90)
        }.buttonStyle(.plain).position(x: min(max(px, 50), total - 50), y: up ? 32 : 144)
    }
}
