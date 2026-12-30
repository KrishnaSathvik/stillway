import Foundation

/// Where everything sits in time. The player, the saved film and the strip of scenes all read this.
public struct Timing: Equatable, Sendable {
    public struct Slot: Equatable, Sendable, Identifiable {
        public var id: Scene.ID
        public var start: Double
        public var length: Double
        /// When the voice starts, counted from the start of the film.
        public var voiceAt: Double
        /// How this scene comes in.
        public var join: Join
        public var joinLength: Double
        public var end: Double { start + length }
    }
    public var opening: Double
    public var closing: Double
    public var slots: [Slot]
    public var length: Double

    public static let shortest = 1.5
    /// Words a second at a calm pace.
    public static let wordsASecond = 2.5
    /// A silent moment before the voice starts, so that a new picture is seen first.
    static let lead = 0.35

    public init(_ film: Film) {
        opening = film.opening.map { $0.overPicture ? 0 : $0.length } ?? 0
        closing = film.closing.map { $0.overPicture ? 0 : $0.length } ?? 0
        var t = opening
        slots = []
        for (i, scene) in film.scenes.enumerated() {
            let length = Self.length(of: scene, pace: film.narrator.pace)
            let join = i == 0 ? (opening > 0 ? .blend : .cut) : (scene.join ?? film.join)
            let before = slots.last?.length ?? 10
            slots.append(Slot(id: scene.id, start: t, length: length, voiceAt: t + min(Self.lead, length / 4), join: join, joinLength: min(join.length, length / 2, before / 2)))
            t += length
        }
        self.length = t + closing
    }

    public static func length(of scene: Scene, pace: Double = 1) -> Double {
        let voice = voiceLength(of: scene, pace: pace)
        // A length set by hand holds as long as the voice still fits.
        if let fixed = scene.length { return max(fixed, shortest, voice > 0 ? voice + lead + 0.1 : 0) }
        if voice > 0 { return max(shortest, voice + lead + scene.breath) }
        if let p = scene.picture, p.kind == .clip, let c = p.clipLength { return max(shortest, min((c - scene.clipStart) / max(scene.speed, 0.1), 12)) }
        return 4
    }

    /// How long the voice takes: measured once it exists, estimated before that.
    public static func voiceLength(of scene: Scene, pace: Double = 1) -> Double {
        if let s = scene.spoken { return s.length }
        let n = scene.words.split(whereSeparator: \.isWhitespace).count
        return n == 0 ? 0 : Double(n) / (wordsASecond * max(pace, 0.4)) + 0.2
    }

    public func slot(at time: Double) -> Slot? { slots.last { $0.start <= time + 0.0001 } ?? slots.first }
    public subscript(_ id: Scene.ID) -> Slot? { slots.first { $0.id == id } }
}

/// A line of captions and when it shows.
public struct CaptionLine: Equatable, Sendable, Identifiable {
    public var id: Double { start }
    public var words: [TimedWord]
    public var start: Double
    public var end: Double
    public var text: String { words.map(\.text).joined(separator: " ") }
}

public enum CaptionMaker {
    /// Short lines that break where a reader would pause.
    public static func lines(for film: Film, letters: Int = 34) -> [CaptionLine] {
        let timing = Timing(film)
        return film.scenes.flatMap { scene -> [CaptionLine] in
            guard let slot = timing[scene.id], scene.hasWords else { return [] }
            return lines(words: timings(of: scene, pace: film.narrator.pace), offset: slot.voiceAt, until: slot.end, letters: letters)
        }
    }

    /// Word times: the real ones where the voice gave them, otherwise spread by the length of each word.
    public static func timings(of scene: Scene, pace: Double = 1) -> [TimedWord] {
        let said = scene.words.split(whereSeparator: \.isWhitespace).map(String.init)
        if let s = scene.spoken, s.timings.count == said.count { return zip(said, s.timings).map { TimedWord($0, at: $1.at, length: $1.length) } }
        let total = Timing.voiceLength(of: scene, pace: pace)
        let weight = said.map { Double($0.count) + 2 + ($0.last.map { ".!?".contains($0) } == true ? 5 : $0.last == "," ? 2 : 0) }
        let sum = max(weight.reduce(0, +), 1)
        var t = 0.0
        return zip(said, weight).map { w, k in
            let l = total * k / sum
            defer { t += l }
            return TimedWord(w, at: t, length: l)
        }
    }

    static func lines(words: [TimedWord], offset: Double, until: Double, letters: Int) -> [CaptionLine] {
        var groups: [[TimedWord]] = [], now: [TimedWord] = []
        func count(_ w: [TimedWord]) -> Int { w.reduce(-1) { $0 + $1.text.count + 1 } }
        for (i, w) in words.enumerated() {
            if !now.isEmpty, count(now + [w]) > letters { groups.append(now); now = [] }
            now.append(w)
            let last = w.text.last ?? " "
            let left = count(Array(words[(i + 1)...]))
            if ".!?…".contains(last) || (",;:".contains(last) && count(now) > letters / 2 && left > 8) { groups.append(now); now = [] }
        }
        if !now.isEmpty { groups.append(now) }
        // A single short word on its own line reads like a mistake: give it to the line before when it fits.
        var tidy: [[TimedWord]] = []
        for g in groups {
            if g.count == 1, let before = tidy.last, !".!?".contains(before.last?.text.last ?? " "), count(before + g) <= letters + 6 { tidy[tidy.count - 1] += g } else { tidy.append(g) }
        }
        return tidy.enumerated().map { i, g in
            let start = offset + g[0].at
            let next = i + 1 < tidy.count ? offset + tidy[i + 1][0].at : until - 0.1
            let end = min(max(offset + g[g.count - 1].end + 0.35, start + 0.6), next)
            return CaptionLine(words: g.map { TimedWord($0.text, at: $0.at + offset, length: $0.length) }, start: start, end: max(end, start + 0.2))
        }
    }

    /// A subtitle file other players can read.
    public static func file(for film: Film) -> String {
        func t(_ s: Double) -> String {
            let ms = Int((s * 1000).rounded())
            return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60000 % 60, ms / 1000 % 60, ms % 1000)
        }
        return lines(for: film).enumerated().map { "\($0 + 1)\n\(t($1.start)) --> \(t($1.end))\n\($1.text)\n" }.joined(separator: "\n")
    }
}

public enum Say {
    /// "1:05"
    public static func clock(_ s: Double) -> String { let n = Int(max(0, s).rounded()); return "\(n / 60):" + String(format: "%02d", n % 60) }

    /// "45 seconds", "a minute and a half", "3 minutes"
    public static func length(_ s: Double) -> String {
        let n = Int(s.rounded())
        if n < 1 { return "0 seconds" }
        if n == 1 { return "1 second" }
        if n < 58 { return "\(n) seconds" }
        if n <= 62 { return "1 minute" }
        if (86...94).contains(n) { return "a minute and a half" }
        let m = n / 60, r = n % 60
        if r <= 2 { return "\(m) minutes" }
        if r >= 58 { return "\(m + 1) minutes" }
        return "\(m) min \(r) sec"
    }

    static let small = ["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Eleven", "Twelve"]
    /// "Twelve scenes", "1 scene" as "One scene", "24 scenes"
    /// "Make it warmer" as what will happen: "Makes it warmer".
    public static func does(_ t: String) -> String {
        guard let first = t.split(separator: " ").first, first.allSatisfy(\.isLetter) else { return t }
        let w = String(first), end = w.lowercased().hasSuffix("sh") || w.lowercased().hasSuffix("ch") || w.lowercased().hasSuffix("ss") || w.lowercased() == "go" ? "es" : "s"
        return w + end + String(t.dropFirst(w.count))
    }
    /// For headlines: "one minute", "three minutes", and the plain length otherwise.
    public static func spelled(_ s: Double) -> String {
        let l = length(s), p = l.split(separator: " ")
        guard p.count == 2, let n = Int(p[0]), n < small.count, n > 0 else { return l }
        return "\(small[n].lowercased()) \(p[1])"
    }
    public static func count(_ n: Int, _ one: String, _ many: String? = nil) -> String {
        "\(n < small.count ? small[max(n, 0)] : "\(n)") \(n == 1 ? one : many ?? one + "s")"
    }
    public static func number(_ n: Int, _ one: String, _ many: String? = nil) -> String { "\(n) \(n == 1 ? one : many ?? one + "s")" }

    public static func money(_ d: Double) -> String {
        if d > 0, d < 0.01 { return "under 1¢" }
        let whole = (d * 100).rounded() / 100
        return whole == whole.rounded() && whole >= 10 ? "$\(Int(whole))" : String(format: "$%.2f", whole)
    }

    public static func list(_ words: [String]) -> String {
        switch words.count {
        case 0: ""
        case 1: words[0]
        case 2: "\(words[0]) and \(words[1])"
        default: words.dropLast().joined(separator: ", ") + " and " + words[words.count - 1]
        }
    }
}
