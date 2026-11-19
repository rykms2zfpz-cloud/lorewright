import Foundation
import PDFKit

// MARK: - Text sample import (EPUB, PDF, TXT/MD, Royal Road, Scribble Hub, any article-like URL)

enum Samples {
    static let maxWords = 150_000

    static func load(file: URL) async throws -> (String, String) {
        let ext = file.pathExtension.lowercased()
        let name = file.deletingPathExtension().lastPathComponent
        let text: String
        switch ext {
        case "epub": text = try await Task.detached { try epub(file) }.value
        case "pdf":
            guard let d = PDFDocument(url: file), let s = d.string else { throw Claude.Failure(errorDescription: "Couldn't read that PDF.") }
            text = s
        default: text = try String(contentsOf: file, encoding: .utf8)
        }
        return (name, clip(text))
    }

    static func clip(_ s: String) -> String {
        let w = s.split(whereSeparator: \.isWhitespace)
        return w.count > maxWords ? w.prefix(maxWords).joined(separator: " ") : s
    }

    static func epub(_ file: URL) throws -> String {
        func unzip(_ args: [String]) throws -> Data {
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/unzip"); p.arguments = args
            let o = Pipe(); p.standardOutput = o; p.standardError = Pipe()
            try p.run(); let d = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); return d
        }
        let list = String(decoding: try unzip(["-Z1", file.path]), as: UTF8.self).components(separatedBy: "\n")
        let skip = ["nav", "toc", "cover", "title", "copyright", "contents", "colophon", "dedication", "acknowledg"]
        let pages = list.filter { n in
            let l = n.lowercased()
            return (l.hasSuffix(".xhtml") || l.hasSuffix(".html") || l.hasSuffix(".htm")) && !skip.contains { (l as NSString).lastPathComponent.contains($0) }
        }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        var out = "", words = 0
        for p in pages {
            let t = htmlToText(String(decoding: try unzip(["-p", file.path, p]), as: UTF8.self))
            out += t + "\n\n"; words += wordCount(t)
            if words > maxWords { break }
        }
        if words < 200 { throw Claude.Failure(errorDescription: "That EPUB has no readable text (it may be DRM-protected).") }
        return out
    }

    static func fetch(_ urlString: String) async throws -> (String, String) {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespaces)), url.scheme?.hasPrefix("http") == true else {
            throw Claude.Failure(errorDescription: "That doesn't look like a web address.")
        }
        let html = try await get(url)
        let host = url.host ?? ""
        var texts: [String] = []
        if host.contains("royalroad.com") {
            if let c = between(html, open: "chapter-inner chapter-content", close: "</div>") { texts.append(htmlToText(c)) }
            else {
                // Fiction page: take the first few chapters.
                let re = try NSRegularExpression(pattern: "href=\"(/fiction/\\d+/[^\"]+/chapter/\\d+/[^\"]+)\"")
                var seen: [String] = []
                for m in re.matches(in: html, range: NSRange(location: 0, length: (html as NSString).length)) {
                    let p = (html as NSString).substring(with: m.range(at: 1))
                    if !seen.contains(p) { seen.append(p) }
                }
                for p in seen.prefix(4) {
                    guard let u = URL(string: "https://www.royalroad.com" + p), let h = try? await get(u),
                          let c = between(h, open: "chapter-inner chapter-content", close: "</div>") else { continue }
                    texts.append(htmlToText(c))
                }
            }
        } else if host.contains("scribblehub.com") {
            if let c = between(html, open: "id=\"chp_raw\"", close: "</div>") { texts.append(htmlToText(c)) }
        }
        if texts.isEmpty {
            // Generic: paragraphs from the page.
            let re = try NSRegularExpression(pattern: "<p[^>]*>(.*?)</p>", options: [.dotMatchesLineSeparators])
            let ns = html as NSString
            let paras = re.matches(in: html, range: NSRange(location: 0, length: ns.length)).map { htmlToText(ns.substring(with: $0.range(at: 1))) }
            texts.append(paras.filter { wordCount($0) > 3 }.joined(separator: "\n\n"))
        }
        let text = texts.joined(separator: "\n\n")
        if wordCount(text) < 300 {
            throw Claude.Failure(errorDescription: "Found too little text at that address. For Royal Road or Scribble Hub, paste a chapter link (Scribble Hub needs chapter links; Royal Road also accepts the fiction page).")
        }
        return (host + url.path, clip(text))
    }

    static func get(_ url: URL) async throws -> String {
        var r = URLRequest(url: url, timeoutInterval: 25)
        r.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        let (d, resp) = try await URLSession.shared.data(for: r)
        if let h = resp as? HTTPURLResponse, h.statusCode >= 400 { throw Claude.Failure(errorDescription: "The site answered with error \(h.statusCode).") }
        return String(decoding: d, as: UTF8.self)
    }

    /// Content of the element whose opening tag contains `open`, up to the first closing `close` after it.
    static func between(_ html: String, open: String, close: String) -> String? {
        guard let a = html.range(of: open), let gt = html[a.upperBound...].firstIndex(of: ">") else { return nil }
        let start = html.index(after: gt)
        guard let end = html.range(of: close, range: start..<html.endIndex) else { return nil }
        // Chapter bodies can contain nested divs (author notes); take up to the last closing of the first block run.
        return String(html[start..<end.lowerBound])
    }

    static func htmlToText(_ html: String) -> String {
        var s = html
        s = s.replacingOccurrences(of: "<(script|style)[^>]*>.*?</\\1>", with: "", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "</p>|<br\\s*/?>|</div>|</h[1-6]>", with: "\n\n", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        let ents = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&nbsp;": " ", "&rsquo;": "’", "&lsquo;": "‘",
                    "&ldquo;": "“", "&rdquo;": "”", "&mdash;": "—", "&ndash;": "–", "&hellip;": "…"]
        for (k, v) in ents { s = s.replacingOccurrences(of: k, with: v) }
        s = s.replacingOccurrences(of: "&#(\\d+);", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\s*\\n\\s*\\n\\s*", with: "\n\n", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: stats

    static func paragraphs(_ text: String) -> [String] {
        text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    static func sentences(_ text: String) -> [String] {
        let flat = text.replacingOccurrences(of: "\n", with: " ")
        guard let re = try? NSRegularExpression(pattern: "[.!?…]+[\"”’')\\]]*\\s+(?=[\"“‘'A-Z0-9—])") else { return [flat] }
        let ns = flat as NSString
        var out: [String] = [], last = 0
        for m in re.matches(in: flat, range: NSRange(location: 0, length: ns.length)) {
            out.append(ns.substring(with: NSRange(location: last, length: m.range.upperBound - last))); last = m.range.upperBound
        }
        if last < ns.length { out.append(ns.substring(from: last)) }
        return out.filter { wordCount($0) > 0 }
    }

    static func stats(_ text: String) -> TextStats {
        var st = TextStats()
        let words = max(wordCount(text), 1)
        st.words = wordCount(text)
        let sent = sentences(text).map(wordCount)
        st.sentences = sent.count
        if !sent.isEmpty {
            let mean = Double(sent.reduce(0, +)) / Double(sent.count)
            st.avgSentence = mean
            st.sdSentence = (sent.map { pow(Double($0) - mean, 2) }.reduce(0, +) / Double(sent.count)).squareRoot()
            st.shortShare = Double(sent.filter { $0 <= 6 }.count) / Double(sent.count)
            st.longShare = Double(sent.filter { $0 >= 30 }.count) / Double(sent.count)
        }
        let paras = paragraphs(text)
        st.avgParagraph = paras.isEmpty ? 0 : Double(paras.map(wordCount).reduce(0, +)) / Double(paras.count)
        if let re = try? NSRegularExpression(pattern: "[“\"][^”\"]{1,500}[”\"]") {
            let ns = text as NSString
            let q = re.matches(in: text, range: NSRange(location: 0, length: ns.length)).reduce(0) { $0 + $1.range.length }
            st.dialogueShare = Double(q) / Double(max(ns.length, 1))
        }
        func per1k(_ n: Int) -> Double { Double(n) * 1000 / Double(words) }
        let tokens = text.lowercased().split { !$0.isLetter && $0 != "'" && $0 != "’" }
        st.adverbsPer1k = per1k(tokens.filter { $0.count > 4 && $0.hasSuffix("ly") }.count)
        st.firstPersonPer1k = per1k(tokens.filter { ["i", "me", "my", "i'm", "i’m", "i've", "i’ve", "i'd", "i’d", "myself"].contains(String($0)) }.count)
        st.dashPer1k = per1k(text.filter { $0 == "—" }.count)
        st.semicolonPer1k = per1k(text.filter { $0 == ";" }.count)
        st.exclaimPer1k = per1k(text.filter { $0 == "!" }.count)
        st.questionPer1k = per1k(text.filter { $0 == "?" }.count)
        return st
    }

    /// Three short passages that show the voice: opening, most dialogue-heavy, longest narration.
    static func excerpts(_ text: String) -> [String] {
        let paras = paragraphs(text).filter { (30...220).contains(wordCount($0)) }
        guard !paras.isEmpty else { return [] }
        func q(_ p: String) -> Double { Double(p.filter { "“”\"".contains($0) }.count) / Double(max(p.count, 1)) }
        var out: [String] = []
        if let o = paras.prefix(max(paras.count / 6, 1)).first(where: { wordCount($0) >= 50 }) { out.append(o) }
        if let d = paras.max(by: { q($0) < q($1) }), q(d) > 0.02, !out.contains(d) { out.append(d) }
        if let n = paras.filter({ q($0) == 0 }).max(by: { wordCount($0) < wordCount($1) }), !out.contains(n) { out.append(n) }
        return out.map { p in wordCount(p) > 170 ? p.split(separator: " ").prefix(170).joined(separator: " ") + " …" : p }
    }
}

extension TextStats {
    var summary: String {
        func f(_ v: Double, _ d: Int = 1) -> String { String(format: "%.\(d)f", v) }
        return "\(words) words · sentence length avg \(f(avgSentence)) (sd \(f(sdSentence))) · ≤6-word sentences \(f(shortShare * 100, 0))% · ≥30-word \(f(longShare * 100, 0))% · paragraph avg \(f(avgParagraph)) words · dialogue \(f(dialogueShare * 100, 0))% of text · -ly adverbs \(f(adverbsPer1k))/1k · em dashes \(f(dashPer1k))/1k · semicolons \(f(semicolonPer1k))/1k · ! \(f(exclaimPer1k))/1k · ? \(f(questionPer1k))/1k · first-person pronouns \(f(firstPersonPer1k, 0))/1k"
    }
}
