import SwiftUI

// MARK: - The story bible as it grows. Everything is editable; Claude hears about hand edits with the next message.

struct BiblePanel: View {
    @ObservedObject var planner: Planner
    @State private var editing: EditTarget?
    @State private var showEmpty = false

    struct EditTarget: Identifiable { var id: String { path }; var path: String; var label: String; var hint: String }

    var b: Bible { planner.project.bible }
    var openPaths: Set<String> { Set(planner.project.openFindings.map(\.path).filter { !$0.isEmpty }) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Story Bible").scaled(15, .semibold, design: .serif)
                Spacer()
                Toggle("Empty fields", isOn: $showEmpty).toggleStyle(.switch).controlSize(.mini).scaled(11).help("Also show fields nobody has filled yet")
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            Divider()
            if b.isEmpty && !showEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "book.closed").font(.system(size: 30, weight: .light)).foregroundStyle(.tertiary)
                    Text("Fills up while you talk with Claude.").scaled(13).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 20) {
                        if !planner.project.idea.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("YOUR IDEA").scaled(10.5, .bold).foregroundStyle(.secondary)
                                Text(planner.project.idea).scaled(13).foregroundStyle(.secondary).textSelection(.enabled)
                            }
                        }
                        ForEach(Workflow.phases) { ph in phaseBlock(ph) }
                    }
                    .padding(16)
                }
            }
        }
        .background(Theme.panel)
        .sheet(item: $editing) { t in
            EditSheet(target: t, text: b.value(t.path)) { planner.edit(t.path, $0) }
        }
    }

    @ViewBuilder func phaseBlock(_ ph: PhaseDef) -> some View {
        let secs = Workflow.sections(in: ph.id)
        let hasAny = secs.contains { s in s.isList ? !(b.lists[s.id] ?? []).isEmpty : !(b.pages[s.id] ?? [:]).isEmpty }
        if hasAny || showEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: ph.symbol).scaled(11).foregroundStyle(Theme.accent)
                    Text(ph.title.uppercased()).scaled(11, .bold).foregroundStyle(Theme.accent)
                    if planner.project.phaseStatus[ph.id] == "done" { Image(systemName: "checkmark").scaled(10, .bold).foregroundStyle(Theme.good) }
                }
                ForEach(secs) { sec in sectionBlock(sec, multi: secs.count > 1) }
            }
        }
    }

    @ViewBuilder func sectionBlock(_ sec: SectionDef, multi: Bool) -> some View {
        if sec.isList {
            let es = b.lists[sec.id] ?? []
            if !es.isEmpty || showEmpty {
                if multi || true { Text(sec.title).scaled(13, .semibold) }
                ForEach(es) { e in EntityCard(entity: e, sec: sec, showEmpty: showEmpty, flagged: openPaths) { k in
                    let f = sec.fields.first { $0.key == k }
                    editing = EditTarget(path: "\(sec.id)/\(e.name).\(k)", label: "\(e.name) · \(Workflow.label(sec.id, k))", hint: f?.hint ?? "")
                } }
                if showEmpty && es.isEmpty { Text("No \(sec.noun!)s yet").scaled(12).foregroundStyle(.tertiary) }
            }
        } else {
            let f = b.pages[sec.id] ?? [:]
            if !f.isEmpty || showEmpty {
                if multi { Text(sec.title).scaled(13, .semibold).padding(.top, 2) }
                let keys = sec.fields.map(\.key) + f.keys.filter { k in !sec.fields.contains { $0.key == k } }.sorted()
                ForEach(keys, id: \.self) { k in
                    let v = f[k] ?? ""
                    let def = sec.fields.first { $0.key == k }
                    if !v.isEmpty || showEmpty {
                        FieldRow(label: Workflow.label(sec.id, k), value: v, hint: def?.hint ?? "", required: def?.required ?? false, flagged: openPaths.contains("\(sec.id).\(k)")) {
                            editing = EditTarget(path: "\(sec.id).\(k)", label: Workflow.label(sec.id, k), hint: def?.hint ?? "")
                        }
                    }
                }
            }
        }
    }
}

struct FieldRow: View {
    var label: String
    var value: String
    var hint: String
    var required: Bool
    var flagged: Bool
    var edit: () -> Void
    @State private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Text(label).scaled(11.5, .semibold).foregroundStyle(.secondary)
                if flagged { Circle().fill(Theme.warn).frame(width: 6, height: 6).help("The final check has an open point here") }
                Spacer()
                if hover { Image(systemName: "pencil").scaled(11).foregroundStyle(.secondary) }
            }
            if value.isEmpty {
                Text(required ? "Needed: \(hint)" : hint).scaled(12.5).italic().foregroundStyle(.tertiary)
            } else {
                MD(text: value, size: 13)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9).fill(hover ? Color.primary.opacity(0.05) : Color.primary.opacity(0.025)))
        .contentShape(Rectangle())
        .onTapGesture(perform: edit)
        .onHover { hover = $0 }
    }
}

struct EntityCard: View {
    var entity: Entity
    var sec: SectionDef
    var showEmpty: Bool
    var flagged: Set<String>
    var edit: (String) -> Void
    @State private var open = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { open.toggle() } label: {
                HStack {
                    Image(systemName: "chevron.right").scaled(10, .semibold).rotationEffect(.degrees(open ? 90 : 0)).foregroundStyle(.secondary)
                    Text(entity.name).scaled(14, .semibold, design: .serif)
                    if let r = entity.fields["role"], !r.isEmpty { Text(r).scaled(11.5).foregroundStyle(.secondary).lineLimit(1) }
                    Spacer()
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if open {
                let keys = sec.fields.map(\.key).filter { $0 != "role" || showEmpty } + entity.fields.keys.filter { k in !sec.fields.contains { $0.key == k } }.sorted()
                ForEach(keys, id: \.self) { k in
                    let v = entity.fields[k] ?? ""
                    let def = sec.fields.first { $0.key == k }
                    if !v.isEmpty || showEmpty {
                        FieldRow(label: Workflow.label(sec.id, k), value: v, hint: def?.hint ?? "", required: def?.required ?? false,
                                 flagged: flagged.contains("\(sec.id)/\(entity.name).\(k)")) { edit(k) }
                    }
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
    }
}

struct EditSheet: View {
    var target: BiblePanel.EditTarget
    @State var text: String
    var save: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(target.label).scaled(16, .semibold)
            if !target.hint.isEmpty { Text(target.hint).scaled(12).foregroundStyle(.secondary) }
            TextEditor(text: $text).scaled(14).scrollContentBackground(.hidden).padding(8)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.raised))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.1)))
                .frame(minHeight: 200)
            Text("Claude takes your change as canon from the next message on.").scaled(11).foregroundStyle(.tertiary)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save(text); dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            }
        }
        .padding(20).frame(width: 520, height: 400)
    }
}
