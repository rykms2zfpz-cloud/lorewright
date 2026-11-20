import Foundation

// MARK: - Claude (the headless CLI that ships with the Claude desktop app; uses the author's own login)

enum Claude {
    struct Failure: LocalizedError { var errorDescription: String? }

    static var model: String { UserDefaults.standard.string(forKey: "claudeModel") ?? "sonnet" }
    /// "low" = quick replies (default); "" = Claude's own default, which thinks longer.
    static var effortArgs: [String] { let e = UserDefaults.standard.string(forKey: "claudeEffort") ?? "low"; return e.isEmpty ? [] : ["--effort", e] }

    static func find() -> URL? {
        let fm = FileManager.default
        if let p = UserDefaults.standard.string(forKey: "claudePath"), !p.isEmpty, fm.isExecutableFile(atPath: p) { return URL(fileURLWithPath: p) }
        let home = fm.homeDirectoryForCurrentUser
        let base = home.appendingPathComponent("Library/Application Support/Claude/claude-code")
        var found: [(URL, Date)] = []
        for v in (try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? [] {
            var candidates = [v.appendingPathComponent("claude.app/Contents/MacOS/claude")]
            for h in (try? fm.contentsOfDirectory(at: v, includingPropertiesForKeys: nil)) ?? [] { candidates.append(h.appendingPathComponent("claude.app/Contents/MacOS/claude")) }
            for exe in candidates where fm.isExecutableFile(atPath: exe.path) {
                found.append((exe, (try? exe.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast))
            }
        }
        if let n = found.max(by: { $0.1 < $1.1 }) { return n.0 }
        for p in [".claude/local/claude", ".local/bin/claude"] where fm.isExecutableFile(atPath: home.appendingPathComponent(p).path) { return home.appendingPathComponent(p) }
        for p in ["/opt/homebrew/bin/claude", "/usr/local/bin/claude"] where fm.isExecutableFile(atPath: p) { return URL(fileURLWithPath: p) }
        return nil
    }

    /// Where the planning sessions live. Fixed, so renaming or moving a novel never loses its session.
    static let sessionDir: URL = {
        let d = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Lorewright/Sessions")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    static let baseArgs = ["--tools", "", "--strict-mcp-config", "--setting-sources", "", "--disable-slash-commands"]

    static var environment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = (env["PATH"] ?? "/usr/bin:/bin") + ":/opt/homebrew/bin:/usr/local/bin"
        return env
    }

    /// One tool-less call without a session (used by the final check, several run side by side).
    /// With `schema`, the reply is the structured output as a JSON string.
    static func once(system: String, prompt: String, schema: String? = nil) async throws -> String {
        guard let exe = find() else { throw Failure(errorDescription: "Claude wasn't found. Install the Claude desktop app, or set its path in Settings.") }
        return try await withCheckedThrowingContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process()
                p.executableURL = exe
                p.currentDirectoryURL = FileManager.default.temporaryDirectory
                var args = ["-p", "--output-format", "json", "--model", model, "--no-session-persistence"] + baseArgs + ["--system-prompt", system]
                if let schema { args += ["--json-schema", schema] }
                p.arguments = args
                p.environment = environment
                let inp = Pipe(), out = Pipe(), err = Pipe()
                p.standardInput = inp; p.standardOutput = out; p.standardError = err
                do { try p.run() } catch { cont.resume(throwing: error); return }
                inp.fileHandleForWriting.write(Data(prompt.utf8))
                try? inp.fileHandleForWriting.close()
                var errData = Data()
                let g = DispatchGroup()
                g.enter(); DispatchQueue.global().async { errData = err.fileHandleForReading.readDataToEndOfFile(); g.leave() }
                let data = out.fileHandleForReading.readDataToEndOfFile()
                g.wait(); p.waitUntilExit()
                let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                if schema != nil, let so = o?["structured_output"], let d = try? JSONSerialization.data(withJSONObject: so), let s = String(data: d, encoding: .utf8) {
                    cont.resume(returning: s)
                } else if let o, let r = o["result"] as? String, (o["is_error"] as? Bool) != true, schema == nil {
                    cont.resume(returning: r)
                } else {
                    let msg = (o?["result"] as? String) ?? String(data: errData, encoding: .utf8) ?? ""
                    cont.resume(throwing: Failure(errorDescription: msg.isEmpty ? "Claude returned nothing (exit \(p.terminationStatus))." : String(msg.prefix(300))))
                }
            }
        }
    }
}

// MARK: - One open conversation
//
// A single `claude -p` process stays open for the whole time a novel is open. Messages go in through stdin as
// stream-json and the reply streams back token by token, so there is no start-up cost per turn and text appears
// at once, the way it does in the Claude app. Earlier turns stay in the session (and Claude's prompt cache).

final class ChatProcess: @unchecked Sendable {
    enum Event { case text(String), done(String), failed(String), exited(String) }

    let sessionID: String
    private let resume: Bool
    private let system: String
    private var process: Process?
    private var input: FileHandle?
    private var buffer = Data()
    private var stderrText = ""
    private let queue = DispatchQueue(label: "lorewright.chat")
    private var onEvent: (Event) -> Void
    private(set) var running = false

    init(sessionID: String, resume: Bool, system: String, onEvent: @escaping (Event) -> Void) {
        self.sessionID = sessionID; self.resume = resume; self.system = system; self.onEvent = onEvent
    }

    func start() throws {
        guard let exe = Claude.find() else { throw Claude.Failure(errorDescription: "Claude wasn't found. Install the Claude desktop app, or set its path in Settings.") }
        let p = Process()
        p.executableURL = exe
        p.currentDirectoryURL = Claude.sessionDir
        p.arguments = ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--include-partial-messages", "--verbose",
                       "--model", Claude.model] + Claude.effortArgs + Claude.baseArgs + ["--system-prompt", system]
            + (resume ? ["--resume", sessionID] : ["--session-id", sessionID])
        p.environment = Claude.environment
        let inp = Pipe(), out = Pipe(), err = Pipe()
        p.standardInput = inp; p.standardOutput = out; p.standardError = err
        out.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            guard let self, !d.isEmpty else { return }
            self.queue.async { self.consume(d) }
        }
        err.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            guard let self, !d.isEmpty else { return }
            self.queue.async { self.stderrText += String(decoding: d, as: UTF8.self); if self.stderrText.count > 4000 { self.stderrText = String(self.stderrText.suffix(2000)) } }
        }
        p.terminationHandler = { [weak self] proc in
            out.fileHandleForReading.readabilityHandler = nil
            err.fileHandleForReading.readabilityHandler = nil
            guard let self else { return }
            self.queue.async {
                self.running = false
                let msg = self.stderrText.trimmingCharacters(in: .whitespacesAndNewlines)
                self.onEvent(.exited(msg.isEmpty ? "Claude stopped (exit \(proc.terminationStatus))." : String(msg.suffix(400))))
            }
        }
        try p.run()
        process = p; input = inp.fileHandleForWriting; running = true
    }

    func send(_ text: String) {
        let msg: [String: Any] = ["type": "user", "message": ["role": "user", "content": text]]
        guard let d = try? JSONSerialization.data(withJSONObject: msg) else { return }
        input?.write(d + Data("\n".utf8))
    }

    func stop() {
        onEvent = { _ in }
        try? input?.close()
        if process?.isRunning == true { process?.terminate() }
        process = nil; running = false
    }

    private func consume(_ d: Data) {
        buffer.append(d)
        while let nl = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<nl]
            buffer.removeSubrange(buffer.startIndex...nl)
            guard !line.isEmpty, let o = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any], let type = o["type"] as? String else { continue }
            switch type {
            case "stream_event":
                if let ev = o["event"] as? [String: Any], ev["type"] as? String == "content_block_delta",
                   let delta = ev["delta"] as? [String: Any], delta["type"] as? String == "text_delta", let t = delta["text"] as? String {
                    onEvent(.text(t))
                }
            case "result":
                let r = o["result"] as? String ?? ""
                if (o["is_error"] as? Bool) == true { onEvent(.failed(r.isEmpty ? "Claude reported an error." : String(r.prefix(400)))) } else { onEvent(.done(r)) }
            default: break
            }
        }
    }
}
