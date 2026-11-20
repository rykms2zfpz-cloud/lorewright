import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Claude (headless CLI that ships with the Claude desktop app; uses the user's own login)

enum Claude {
    struct Failure: LocalizedError { var errorDescription: String? }

    static var model: String { UserDefaults.standard.string(forKey: "claudeModel") ?? "sonnet" }

    static func find() -> URL? {
        let fm = FileManager.default
        if let p = UserDefaults.standard.string(forKey: "claudePath"), fm.isExecutableFile(atPath: p) { return URL(fileURLWithPath: p) }
        let home = fm.homeDirectoryForCurrentUser
        let base = home.appendingPathComponent("Library/Application Support/Claude/claude-code")
        var found: [(URL, Date)] = []
        for v in (try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? [] {
            for h in (try? fm.contentsOfDirectory(at: v, includingPropertiesForKeys: nil)) ?? [] {
                let exe = h.appendingPathComponent("claude.app/Contents/MacOS/claude")
                if fm.isExecutableFile(atPath: exe.path) {
                    found.append((exe, (try? exe.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast))
                }
            }
        }
        if let n = found.max(by: { $0.1 < $1.1 }) { return n.0 }
        for p in [".claude/local/claude", ".local/bin/claude"] where fm.isExecutableFile(atPath: home.appendingPathComponent(p).path) { return home.appendingPathComponent(p) }
        for p in ["/opt/homebrew/bin/claude", "/usr/local/bin/claude"] where fm.isExecutableFile(atPath: p) { return URL(fileURLWithPath: p) }
        return nil
    }

    /// Where planning sessions live. Fixed (not the novel's folder) so renaming a novel never loses its session.
    static let sessionDir: URL = {
        let d = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Lorewright/Sessions")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    struct Session { var id: String; var fresh: Bool }

    /// One lean, tool-less call. The prompt goes through stdin so size is no issue.
    /// With `session`, earlier turns come from Claude's prompt cache (`--resume`) instead of being sent again.
    /// With `schema`, the reply is the structured output as a JSON string.
    static func run(system: String, prompt: String, session: Session? = nil, schema: String? = nil, effort: String? = nil) async throws -> String {
        guard let exe = find() else { throw Failure(errorDescription: "Claude wasn't found. Install the Claude desktop app, or set the path in Settings.") }
        return try await withCheckedThrowingContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process()
                p.executableURL = exe
                p.currentDirectoryURL = session == nil ? FileManager.default.temporaryDirectory : sessionDir
                var args = ["-p", "--output-format", "json", "--model", model, "--tools", "",
                            "--strict-mcp-config", "--setting-sources", "", "--disable-slash-commands",
                            "--system-prompt", system]
                if let schema { args += ["--json-schema", schema] }
                if let effort { args += ["--effort", effort] }
                if let s = session { args += s.fresh ? ["--session-id", s.id] : ["--resume", s.id] } else { args += ["--no-session-persistence"] }
                p.arguments = args
                var env = ProcessInfo.processInfo.environment
                env["PATH"] = (env["PATH"] ?? "/usr/bin:/bin") + ":/opt/homebrew/bin:/usr/local/bin"
                p.environment = env
                let inp = Pipe(), out = Pipe(), err = Pipe()
                p.standardInput = inp; p.standardOutput = out; p.standardError = err
                do { try p.run() } catch { cont.resume(throwing: error); return }
                inp.fileHandleForWriting.write(prompt.data(using: .utf8) ?? Data())
                try? inp.fileHandleForWriting.close()
                var errData = Data()
                let g = DispatchGroup()
                g.enter(); DispatchQueue.global().async { errData = err.fileHandleForReading.readDataToEndOfFile(); g.leave() }
                let data = out.fileHandleForReading.readDataToEndOfFile()
                g.wait(); p.waitUntilExit()
                let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                if schema != nil, let so = o?["structured_output"], let d = try? JSONSerialization.data(withJSONObject: so), let str = String(data: d, encoding: .utf8) {
                    cont.resume(returning: str)
                } else if let o, let r = o["result"] as? String {
                    if (o["is_error"] as? Bool) == true || schema != nil { cont.resume(throwing: Failure(errorDescription: r.isEmpty ? "Claude's answer couldn't be read." : String(r.prefix(300)))) } else { cont.resume(returning: r) }
                } else {
                    let msg = String(data: errData, encoding: .utf8) ?? ""
                    cont.resume(throwing: Failure(errorDescription: msg.isEmpty ? "Claude returned nothing (exit \(p.terminationStatus))." : String(msg.prefix(300))))
                }
            }
        }
    }

    /// Pulls the first JSON object out of a reply (models sometimes wrap it in prose or fences).
    static func json(_ text: String) -> [String: Any]? {
        guard let a = text.firstIndex(of: "{"), let b = text.lastIndex(of: "}"), a < b else { return nil }
        return (try? JSONSerialization.jsonObject(with: Data(text[a...b].utf8))) as? [String: Any]
    }
}

// MARK: - Apple's on-device model: the "third opinion"

enum AppleAI {
    static var unavailableReason: String? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available: return nil
            case .unavailable(let r):
                switch r {
                case .deviceNotEligible: return "This Mac can't run Apple's on-device model."
                case .appleIntelligenceNotEnabled: return "Turn on Apple Intelligence in System Settings."
                case .modelNotReady: return "macOS is still downloading Apple's on-device model."
                @unknown default: return "Apple's on-device model isn't available."
                }
            }
        }
        #endif
        return "On-device opinions need macOS 26 or later."
    }

    static func opinion(_ prompt: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let s = LanguageModelSession(instructions: "You are a blunt second reader of fantasy novel plans. In at most 60 words say whether the idea is clear and consistent, what is missing, and the single biggest risk. No praise padding, no lists.")
            return try await s.respond(to: String(prompt.prefix(3000))).content
        }
        #endif
        throw Claude.Failure(errorDescription: "On-device model unavailable.")
    }

    /// Siri's pitch on Claude's four options: which one it would take, why, and one twist of its own.
    static func pitch(_ prompt: String) async throws -> (pick: Int?, text: String) {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let s = LanguageModelSession(instructions: """
            You are Siri, a level-headed second voice helping a novelist choose between four options for their fantasy book. \
            You get the author's idea, a question and four numbered options. Choose the option that fits the author's idea and the book best \
            and that a reader would enjoy most. Start with the word Pick and its number, for example 'Pick 3:', then in at most 40 words say \
            plainly why it suits this story. Do not invent new plot elements, creatures, powers or twists. If a small, practical tweak would \
            make the chosen option clearer or easier to use, you may name it in one short sentence. Plain sentences, no lists, no praise.
            """)
            let r = try await s.respond(to: String(prompt.prefix(3200)), options: GenerationOptions(temperature: 0.3)).content.trimmingCharacters(in: .whitespacesAndNewlines)
            var pick: Int?
            if let m = r.range(of: #"(?i)pick\s*(n\s*)?[:#=]?\s*(\d)"#, options: .regularExpression), let d = r[m].last(where: \.isNumber) { pick = Int(String(d)) }
            let text = r.replacingOccurrences(of: #"^(?i)pick\s*(n\s*)?[:#=]?\s*\d\s*[:.\-–—]?\s*"#, with: "", options: .regularExpression)
            return (pick, text)
        }
        #endif
        throw Claude.Failure(errorDescription: "On-device model unavailable.")
    }
}

// MARK: - AI-tell linter (offline, instant)

struct TellHit: Identifiable { let id = UUID(); var range: NSRange; var category: String; var advice: String; var weight: Int; var matched: String }

enum Tells {
    struct Rule { var re: NSRegularExpression; var category: String; var weight: Int; var advice: String }
    static let rules: [Rule] = Knowledge.read("tells.txt").components(separatedBy: "\n").compactMap { line in
        if line.hasPrefix("#") { return nil }
        let p = line.components(separatedBy: "\t")
        guard p.count >= 4, let re = try? NSRegularExpression(pattern: p[0], options: [.caseInsensitive]) else { return nil }
        return Rule(re: re, category: p[1], weight: Int(p[2]) ?? 1, advice: p[3])
    }

    static func scan(_ text: String) -> [TellHit] {
        let ns = text as NSString
        var hits: [TellHit] = []
        for r in rules {
            for m in r.re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                hits.append(TellHit(range: m.range, category: r.category, advice: r.advice, weight: r.weight, matched: ns.substring(with: m.range)))
            }
        }
        return hits.sorted { $0.range.location < $1.range.location }
    }

    /// Weighted hits per 100 words; low-weight patterns only count when they cluster.
    static func score(_ text: String) -> Double {
        let w = max(wordCount(text), 1)
        let hits = scan(text)
        var total = 0.0
        var byCat: [String: Int] = [:]
        for h in hits { byCat[h.category, default: 0] += 1 }
        for h in hits {
            if h.weight == 1 { total += (byCat[h.category] ?? 0) >= max(3, w / 120) ? 0.5 : 0 } else { total += Double(h.weight) }
        }
        return total * 100 / Double(w)
    }

    static func summary(_ text: String) -> [(String, Int)] {
        var c: [String: Int] = [:]
        for h in scan(text) where h.weight > 1 || h.category == "Em dash" { c[h.category, default: 0] += 1 }
        return c.sorted { $0.value > $1.value }.map { ($0.key, $0.value) }
    }

    /// Count of meaningful hits (ignores light patterns), for badges.
    static func count(_ text: String) -> Int { scan(text).filter { $0.weight > 1 }.count }
}
