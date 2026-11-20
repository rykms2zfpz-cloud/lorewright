import SwiftUI
import AppKit

enum Theme {
    static let accent = Color(red: 0.42, green: 0.33, blue: 0.93)
    static let accent2 = Color(red: 0.83, green: 0.40, blue: 0.70)
    static let gradient = LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let good = Color(red: 0.25, green: 0.68, blue: 0.45)
    static let warn = Color(red: 0.93, green: 0.60, blue: 0.18)
    static let bad = Color(red: 0.88, green: 0.32, blue: 0.32)
    static let paper = Color(nsColor: .textBackgroundColor)
    static let panel = Color(nsColor: .windowBackgroundColor)
    static let raised = Color(nsColor: .controlBackgroundColor)
}

/// Text sizes that follow the author's text-size setting (⌘+ / ⌘−).
struct Scaled: ViewModifier {
    @AppStorage("textScale") private var scale = 1.0
    var size: CGFloat; var weight: Font.Weight = .regular; var design: Font.Design = .default
    func body(content: Content) -> some View { content.font(.system(size: size * scale, weight: weight, design: design)) }
}
extension View {
    func scaled(_ size: CGFloat, _ weight: Font.Weight = .regular, design: Font.Design = .default) -> some View { modifier(Scaled(size: size, weight: weight, design: design)) }
}

@main
struct LorewrightApp: App {
    @StateObject private var library = Library()
    init() {
        if ProcessInfo.processInfo.environment["LOREWRIGHT_DUMP_PROMPT"] != nil { print(Prompts.system(bans: "")); exit(0) }
        NSApplication.shared.setActivationPolicy(.regular); NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(library).tint(Theme.accent).frame(minWidth: 1120, minHeight: 700)
                .task { Updater.shared.start() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in library.open?.close() }
        }
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            CommandGroup(after: .appInfo) { Button("Check for Updates…") { Updater.shared.check(userInitiated: true) } }
            CommandGroup(replacing: .newItem) {
                Button("New Novel") { library.create() }.keyboardShortcut("n")
                Button("Show Story Bible in Finder") { if let p = library.open { NSWorkspace.shared.reveal(p.folder.appendingPathComponent("Story Bible.md")) } }
                    .keyboardShortcut("e", modifiers: [.command, .shift]).disabled(library.open == nil)
                Button("Close Novel") { library.closeNovel() }.keyboardShortcut("w", modifiers: [.command, .shift]).disabled(library.open == nil)
            }
            CommandGroup(after: .toolbar) {
                Button("Bigger Text") { TextScale.step(+0.1) }.keyboardShortcut("=", modifiers: .command)
                Button("Smaller Text") { TextScale.step(-0.1) }.keyboardShortcut("-", modifiers: .command)
                Button("Normal Text Size") { UserDefaults.standard.set(1.0, forKey: "textScale") }.keyboardShortcut("0", modifiers: .command)
                Divider()
                Button("Toggle Story Bible") { UserDefaults.standard.set(!UserDefaults.standard.bool(forKey: "hideBible"), forKey: "hideBible") }.keyboardShortcut("b", modifiers: .command)
            }
        }
        Settings { SettingsView() }
    }
}

struct RootView: View {
    @EnvironmentObject var library: Library
    var body: some View {
        if let p = library.open { NovelView(planner: p).id(p.folder) } else { LibraryView() }
    }
}

enum TextScale {
    static func step(_ d: Double) {
        let cur = UserDefaults.standard.object(forKey: "textScale") as? Double ?? 1.0
        UserDefaults.standard.set(min(1.7, max(0.85, ((cur + d) * 100).rounded() / 100)), forKey: "textScale")
    }
}

struct SettingsView: View {
    @AppStorage("textScale") private var scale = 1.0
    @AppStorage("claudeModel") private var model = "sonnet"
    @AppStorage("claudePath") private var path = ""
    @AppStorage("claudeEffort") private var effort = "low"
    var body: some View {
        Form {
            Picker("Claude model", selection: $model) {
                Text("Sonnet (fast, recommended)").tag("sonnet"); Text("Opus (richest ideas, slower)").tag("opus"); Text("Haiku (fastest, simplest)").tag("haiku")
            }
            Picker("Thinking", selection: $effort) {
                Text("Quick (recommended)").tag("low"); Text("Deep (slower replies)").tag("")
            }
            Text("Changes take effect when you next open a novel.").font(.caption).foregroundStyle(.secondary)
            TextField("Claude path (optional)", text: $path)
            LabeledContent("Claude") { Text(Claude.find()?.path ?? "Not found. Install the Claude desktop app.").font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
            LabeledContent("Text size") {
                HStack { Slider(value: $scale, in: 0.85...1.7, step: 0.05).frame(width: 200); Text("\(Int((scale * 100).rounded()))%").monospacedDigit().frame(width: 44) }
            }
            UpdateSettingsSection()
        }
        .formStyle(.grouped).frame(width: 520).padding()
    }
}

// MARK: - Library (start screen)

struct LibraryView: View {
    @EnvironmentObject var library: Library
    @State private var toTrash: NovelRef?

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                Image(systemName: "book.pages").font(.system(size: 40, weight: .light)).foregroundStyle(Theme.gradient)
                Text("Lorewright").scaled(34, .bold, design: .serif)
                Text("Plan your fantasy web novel in a conversation. You end up with a complete, checked story bible.")
                    .scaled(15).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 460)
                Button { library.create() } label: { Label("New novel", systemImage: "plus").scaled(15, .semibold).padding(.horizontal, 14).padding(.vertical, 6) }
                    .buttonStyle(.borderedProminent).controlSize(.large).padding(.top, 8)
            }
            .padding(.top, 56).padding(.bottom, 28)

            if library.novels.isEmpty {
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 280, maximum: 360), spacing: 16)], spacing: 16) {
                        ForEach(library.novels) { n in
                            NovelCard(novel: n).onTapGesture { library.openNovel(n.folder) }
                                .contextMenu {
                                    Button("Open") { library.openNovel(n.folder) }
                                    Button("Show in Finder") { NSWorkspace.shared.reveal(n.folder) }
                                    Divider()
                                    Button("Move to Trash…", role: .destructive) { toTrash = n }
                                }
                        }
                    }
                    .padding(28).frame(maxWidth: 1180)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.panel)
        .onAppear { library.reload() }
        .confirmationDialog("Move “\(toTrash?.title ?? "")” to the Trash?", isPresented: Binding(get: { toTrash != nil }, set: { if !$0 { toTrash = nil } })) {
            Button("Move to Trash", role: .destructive) { if let n = toTrash { library.trash(n) }; toTrash = nil }
        } message: { Text("The novel's folder goes to the Trash. You can put it back from there.") }
    }
}

struct NovelCard: View {
    var novel: NovelRef
    @State private var hover = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(novel.title).scaled(17, .semibold, design: .serif).lineLimit(1)
                Spacer()
                if novel.legacy { Text("older version").scaled(11).padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(Theme.warn.opacity(0.18))) }
                else if novel.stage == .done { Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.good) }
            }
            Text(novel.idea.isEmpty ? "No idea written down yet." : novel.idea).scaled(13).foregroundStyle(.secondary).lineLimit(3).frame(maxWidth: .infinity, minHeight: 50, alignment: .topLeading)
            HStack(spacing: 8) {
                ProgressView(value: novel.progress).tint(Theme.accent)
                Text(novel.modified, style: .relative).scaled(11).foregroundStyle(.tertiary).fixedSize()
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(hover ? Theme.accent.opacity(0.6) : Color.primary.opacity(0.08), lineWidth: hover ? 1.5 : 1))
        .shadow(color: .black.opacity(hover ? 0.10 : 0.04), radius: hover ? 10 : 4, y: 2)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.12), value: hover)
    }
}
