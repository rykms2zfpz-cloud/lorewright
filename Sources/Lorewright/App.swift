import SwiftUI
import AppKit

enum Theme {
    static let accent = Color(red: 0.46, green: 0.36, blue: 0.96)
    static let accent2 = Color(red: 0.86, green: 0.42, blue: 0.78)
    static let gradient = LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let good = Color(red: 0.30, green: 0.75, blue: 0.50)
    static let warn = Color(red: 0.95, green: 0.65, blue: 0.20)
    static let bad = Color(red: 0.92, green: 0.35, blue: 0.35)
}

extension View {
    func card(_ pad: CGFloat = 14) -> some View {
        padding(pad)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.07)))
    }
}

@main
struct LorewrightApp: App {
    @StateObject private var store = ProjectStore()
    init() { NSApplication.shared.setActivationPolicy(.regular); NSApplication.shared.activate(ignoringOtherApps: true) }

    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store).tint(Theme.accent).frame(minWidth: 1080, minHeight: 720)
                .task { Updater.shared.start() }
        }
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(after: .appInfo) { Button("Check for Updates…") { Updater.shared.check(userInitiated: true) } }
            CommandGroup(after: .newItem) {
                Button("Export Story Bible") { store.exportAll(); store.say("Exported to the project's Exports folder.") }.keyboardShortcut("e", modifiers: [.command, .shift])
                Button("Toggle Muse") { store.showMuse.toggle() }.keyboardShortcut("m", modifiers: [.command, .option])
            }
            CommandGroup(after: .toolbar) {
                Button("Bigger Text") { TextScale.step(+0.1) }.keyboardShortcut("=", modifiers: .command)
                Button("Smaller Text") { TextScale.step(-0.1) }.keyboardShortcut("-", modifiers: .command)
                Button("Normal Text Size") { UserDefaults.standard.set(1.0, forKey: "textScale") }.keyboardShortcut("0", modifiers: .command)
            }
        }
        Settings { SettingsView().environmentObject(store) }
    }
}

struct RootView: View {
    @EnvironmentObject var store: ProjectStore
    var body: some View {
        if store.project == nil { WelcomeView() } else { MainView() }
    }
}

enum TextScale {
    static func step(_ d: Double) {
        let cur = UserDefaults.standard.object(forKey: "textScale") as? Double ?? 1.0
        UserDefaults.standard.set(min(1.6, max(0.85, ((cur + d) * 100).rounded() / 100)), forKey: "textScale")
    }
}

struct SettingsView: View {
    @AppStorage("textScale") private var scale = 1.0
    @AppStorage("claudeModel") private var model = "sonnet"
    @AppStorage("claudePath") private var path = ""
    @AppStorage("siriAuto") private var siriAuto = true
    var body: some View {
        Form {
            Picker("Claude model", selection: $model) {
                Text("Sonnet (fast, default)").tag("sonnet"); Text("Opus (best ideas, slow)").tag("opus"); Text("Haiku (cheapest)").tag("haiku")
            }
            TextField("Claude path (optional)", text: $path)
            LabeledContent("Claude") { Text(Claude.find()?.path ?? "Not found. Install the Claude desktop app.").font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
            LabeledContent("Siri (Apple on-device model)") { Text(AppleAI.unavailableReason ?? "Ready").font(.caption).foregroundStyle(.secondary) }
            Toggle("Siri pitches in on every set of ideas", isOn: $siriAuto)
            LabeledContent("Card text size") {
                HStack { Slider(value: $scale, in: 0.85...1.6, step: 0.05).frame(width: 200); Text("\(Int((scale * 100).rounded()))%").monospacedDigit().frame(width: 44) }
            }
            UpdateSettingsSection()
        }
        .formStyle(.grouped).frame(width: 520).padding()
    }
}
