import Foundation

/// Lays out a film from what the person brings, with nothing but the phone.
/// It never puts words in their mouth: where it can't know, it asks.
public enum PlanMaker {
    public struct Wish: Equatable, Sendable {
        public var length: Double?
        public var shape: Shape
        public init(length: Double? = nil, shape: Shape = .wide) { self.length = length; self.shape = shape }
    }

    // MARK: From a sentence

    public static func film(idea text: String, wish: Wish = .init(), exactly: Double? = nil) -> Film {
        let idea = Idea(text)
        let length = exactly ?? idea.length ?? wish.length ?? 60
        let beats = StoryShapes.beats(for: idea.kind)
        let perScene: Double = length <= 30 ? 5 : length <= 90 ? 7.5 : 11
        let count = min(max(Int((length / perScene).rounded()), 3), beats.count)
        let picked = most(beats, count)
        let each = length / Double(picked.count)
        var film = Film(title: idea.title, idea: text.trimmed, story: story(idea), origin: .idea,
                        scenes: picked.map { Scene(name: $0.name, see: $0.see, ask: $0.ask, length: (each * 2).rounded() / 2) })
        fit(&film, to: length)
        film.shape = idea.shape ?? wish.shape
        film.wantedLength = length
        film.limit = idea.limit
        finish(&film, mood: idea.mood)
        film.opening = TitleCard(idea.title)
        return film
    }

    /// The parts that matter most, still in the order of the story.
    static func most(_ beats: [StoryShapes.Beat], _ count: Int) -> [StoryShapes.Beat] {
        let order = beats.indices.sorted { a, b in beats[a].weight == beats[b].weight ? a < b : beats[a].weight > beats[b].weight }
        return order.prefix(count).sorted().map { beats[$0] }
    }

    static func story(_ idea: Idea) -> String {
        guard !idea.subject.isEmpty else { return "" }
        // "Happy birthday Priya" is a greeting, not a subject.
        if Idea.has(idea.subject.lowercased().split(separator: " ").first.map(String.init) ?? "", ["happy", "dear", "congratulations", "congrats", "thank", "thanks", "goodbye", "hello", "hi", "welcome", "good", "merry", "get", "make", "show", "tell", "i", "we", "he", "she", "they", "it", "this", "there", "when", "once"]) { return idea.subject.prefix(1).uppercased() + idea.subject.dropFirst() + "." }
        return "A film about " + lowerFirst(idea.subject) + "." + more(idea.text)
    }
    /// What else was said: "He could fix anything." Lengths and limits aren't part of the story.
    static func more(_ text: String) -> String {
        let all = text.replacingOccurrences(of: "\n", with: " ").split(omittingEmptySubsequences: true) { ".!?".contains($0) }
        guard all.count > 1, all.count < 8 else { return "" }
        let kept = all.dropFirst().map { String($0).trimmed }.filter { l in l.count > 8 && l.first?.isUppercase == true && !l.contains("$") && l.firstMatch(of: /\d+\s*(?:-|\s)?(?:sec|min|dollar)/) == nil && !Idea.has(l.lowercased(), ["minute", "minutes", "seconds", "budget", "spend", "make it", "wide", "tall", "square", "vertical"]) }
        return kept.isEmpty ? "" : " " + kept.joined(separator: ". ") + "."
    }

    static func lowerFirst(_ s: String) -> String {
        guard let f = s.first, let w = s.split(separator: " ").first else { return s }
        let keep = w == "I" || w.count > 1 && w.dropFirst().contains(where: \.isUppercase) || !["A", "An", "The", "My", "Our", "His", "Her", "How", "Why", "When", "What", "Their", "Two", "Three", "One", "Your"].contains(String(w))
        return keep ? s : f.lowercased() + s.dropFirst()
    }

    // MARK: From a script

    /// Every word stays as written. Only headings, stage directions and speaker names are kept out of the voice.
    public static func film(script text: String, title: String? = nil, wish: Wish = .init()) -> Film {
        var scenes: [Scene] = []
        var heading: String?, sees: [String] = []
        for block in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let line = block.trimmed
            if line.isEmpty { continue }
            if let h = Self.heading(line) { heading = h; continue }
            var spoken = line
            while let r = spoken.range(of: #"[\[(][^\])]{2,200}[\])]"#, options: .regularExpression), Self.isDirection(String(spoken[r])) {
                sees.append(String(spoken[r].dropFirst().dropLast()).trimmed); spoken.removeSubrange(r)
            }
            spoken = spoken.replacingOccurrences(of: #"^(?:[A-Z][A-Z .'’]{1,24}|Narrator|NARRATOR|Voiceover|VO|V\.O\.)\s*:\s*"#, with: "", options: .regularExpression)
            spoken = spoken.replacingOccurrences(of: "  ", with: " ").trimmed
            if spoken.isEmpty { continue }
            for (i, part) in group(SentenceMaker.sentences(spoken)).enumerated() {
                let see = i == 0 ? sees.joined(separator: ". ") : ""
                let name = i == 0 ? heading : nil
                if i == 0 { sees = []; heading = nil }
                // Very short lines belong with the one before, unless a new heading started.
                if name == nil, see.isEmpty, let last = scenes.last, words(last.words) + words(part) <= 16 {
                    scenes[scenes.count - 1].words += " " + part
                } else {
                    scenes.append(Scene(name: name ?? self.name(from: part), words: part, see: see))
                }
            }
        }
        if !sees.isEmpty || heading != nil { scenes.append(Scene(name: heading ?? "Last picture", see: sees.joined(separator: ". "))) }
        unique(&scenes)
        let idea = Idea(text)
        let opening = scenes.first?.words ?? ""
        var film = Film(title: title?.trimmed.isEmpty == false ? title!.trimmed : scenes.first.map { self.name(from: $0.words, most: 5) } ?? "New film",
                        idea: text, story: SentenceMaker.sentences(opening).first ?? opening, origin: .script, scenes: scenes)
        film.keepsWords = true
        film.shape = wish.shape
        finish(&film, mood: idea.mood)
        return film
    }

    static func heading(_ line: String) -> String? {
        if let m = line.wholeMatch(of: /(?i)(?:#+\s*)?(?:scene|part|chapter)\s*\d+\s*[:.\-–—]*\s*(.*)/) { let n = String(m.1).trimmed; return n.isEmpty ? nil : tidy(n) }
        if let m = line.firstMatch(of: /^#+\s+(.{2,60})$/) { return tidy(String(m.1)) }
        if let m = line.wholeMatch(of: /(?:INT|EXT)\.?(?:\/EXT\.?)?\s+(.{2,80})/) { return tidy(String(m.1).lowercased().replacingOccurrences(of: " - ", with: ", ")) }
        return nil
    }
    static func tidy(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
    static func isDirection(_ s: String) -> Bool { s.hasPrefix("[") || s.split(separator: " ").count >= 2 && (s.first == "(") }

    static func words(_ s: String) -> Int { s.split(whereSeparator: \.isWhitespace).count }

    /// Sentences that belong together, about eight seconds of voice each.
    static func group(_ sentences: [String], goal: Int = 20, most: Int = 30) -> [String] {
        var out: [String] = [], now = ""
        for s in sentences {
            if !now.isEmpty, words(now) >= goal || words(now) + words(s) > most { out.append(now); now = "" }
            now += (now.isEmpty ? "" : " ") + s
        }
        if !now.isEmpty { if let last = out.last, words(now) < 6, words(last) < most { out[out.count - 1] = last + " " + now } else { out.append(now) } }
        return out
    }

    static let weak: Set<String> = ["a", "an", "the", "and", "but", "or", "so", "of", "in", "on", "at", "to", "for", "with", "from", "by", "is", "are", "was", "were", "be", "it", "that", "this", "as", "if", "my", "his", "her", "their", "our", "your", "had", "has", "have", "who", "which", "would", "could", "did", "do", "i", "we", "he", "she", "they", "you", "not"]

    /// A short name made of the scene's own first words.
    public static func name(from text: String, most: Int = 4) -> String {
        var w = text.split(whereSeparator: \.isWhitespace).map(String.init)
        while w.count > 3, let f = w.first?.lowercased(), ["and", "but", "so", "then", "well", "or"].contains(f.trimmingCharacters(in: .punctuationCharacters)) { w.removeFirst() }
        if let stop = w.prefix(most).firstIndex(where: { ".,;:!?…".contains($0.last ?? " ") }) { w = Array(w[...stop]) }
        w = Array(w.prefix(most))
        // "Every morning my grandfather" → "Every morning": a new thought starts at the small word.
        if let cut = w.indices.dropFirst(2).first(where: { ["my", "his", "her", "the", "who", "he", "she", "i", "we", "they", "it", "that", "a"].contains(w[$0].lowercased()) }) { w = Array(w[..<cut]) }
        while w.count > 1, weak.contains(w[w.count - 1].lowercased()) { w.removeLast() }
        let s = w.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?…\"“”'‘() "))
        return s.isEmpty ? "Scene" : tidy(s)
    }

    /// Two scenes with one name would be hard to talk about.
    public static func unique(_ scenes: inout [Scene]) {
        var seen: [String: Int] = [:]
        for i in scenes.indices {
            let key = scenes[i].name.lowercased(), n = (seen[key] ?? 0) + 1
            seen[key] = n
            if n > 1 { scenes[i].name += " \(n)" }
        }
    }

    // MARK: From photos and clips

    public struct Brought: Equatable, Sendable {
        public var picture: Picture
        /// What the phone sees in it: "Beach", "Dog".
        public var label: String?
        public init(picture: Picture, label: String? = nil) { self.picture = picture; self.label = label }
    }

    public static func film(pictures: [Brought], title: String? = nil, wish: Wish = .init(), origin: Film.Origin = .photos) -> Film {
        let sorted = pictures.allSatisfy { $0.picture.taken != nil } ? pictures.sorted { $0.picture.taken! < $1.picture.taken! } : pictures
        var scenes = sorted.enumerated().map { i, b -> Scene in
            var s = Scene(name: b.label ?? (b.picture.kind == .clip ? "Video \(i + 1)" : "Photo \(i + 1)"))
            s.use(b.picture)
            s.ask = "What was happening here?"
            if b.picture.kind == .photo { s.move = Move(i % 3 == 1 ? .away : i % 3 == 2 ? (i % 2 == 0 ? .left : .right) : .closer, amount: 0.4) }
            return s
        }
        unique(&scenes)
        var film = Film(title: title?.trimmed.isEmpty == false ? title!.trimmed : dated(sorted.compactMap(\.picture.taken)) ?? "New film", origin: origin, scenes: scenes)
        film.shape = wish.shape
        film.wantedLength = wish.length
        if let l = wish.length { fit(&film, to: l) }
        finish(&film, mood: .warm)
        film.narrator.kind = .silent
        return film
    }

    static func dated(_ dates: [Date]) -> String? {
        guard let a = dates.min(), let b = dates.max() else { return nil }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US")
        f.dateFormat = b.timeIntervalSince(a) < 36 * 3600 ? "MMMM d" : "MMMM yyyy"
        return f.string(from: a)
    }

    // MARK: From a recording

    /// The recording stays whole. Scenes begin where the person starts a new thought.
    public static func film(voice file: String, length: Double, words said: [TimedWord], title: String? = nil, wish: Wish = .init()) -> Film {
        var scenes: [Scene] = [], now: [TimedWord] = [], from = 0.0
        func close(_ until: Double) {
            guard !now.isEmpty else { return }
            let text = now.map(\.text).joined(separator: " ")
            var s = Scene(name: name(from: text), words: text)
            s.spoken = Spoken(file: file, start: from, length: until - from, timings: now.map { TimedWord($0.text, at: $0.at - from, length: $0.length) }, made: "own")
            s.breath = 0
            scenes.append(s); now = []; from = until
        }
        for (i, w) in said.enumerated() {
            now.append(w)
            guard i + 1 < said.count else { break }
            let gap = said[i + 1].at - w.end, so = w.end - from
            let stop = ".!?…".contains(w.text.last ?? " ")
            if (stop && so > 5) || (gap > 1.1 && so > 3) || (so > 12 && gap > 0.3) || so > 18 { close(w.end + gap / 2) }
        }
        close(length)
        if scenes.isEmpty {
            // Nothing was understood, or nobody spoke. The sound still carries the film.
            let n = max(1, Int((length / 8).rounded()))
            scenes = (0..<n).map { i in
                var s = Scene(name: "Part \(i + 1)", length: length / Double(n))
                s.spoken = Spoken(file: file, start: Double(i) * length / Double(n), length: length / Double(n), made: "own"); s.breath = 0
                return s
            }
        }
        unique(&scenes)
        let text = said.map(\.text).joined(separator: " ")
        var film = Film(title: title?.trimmed.isEmpty == false ? title!.trimmed : scenes.first.map { $0.hasWords ? name(from: $0.words, most: 5) : "My recording" } ?? "My recording",
                        idea: text, story: SentenceMaker.sentences(text).first ?? "", origin: .voice, scenes: scenes)
        film.narrator.kind = .own
        film.keepsWords = true
        film.shape = wish.shape
        finish(&film, mood: .calm)
        return film
    }

    // MARK: Shared

    /// Scales the scenes so the film comes as close to a length as the voice allows.
    public static func fit(_ film: inout Film, to goal: Double) {
        for _ in 0..<8 {
            let t = Timing(film), off = goal - t.length
            if abs(off) < 0.05 || film.scenes.isEmpty { return }
            // Scenes that can still give or take.
            let free = film.scenes.indices.filter { i in
                let now = t.slots[i].length
                return off > 0 || now > least(film.scenes[i], pace: film.narrator.pace) + 0.01
            }
            guard !free.isEmpty else { return }
            let sum = free.reduce(0) { $0 + t.slots[$1].length }
            for i in free {
                let now = t.slots[i].length
                film.scenes[i].length = max(least(film.scenes[i], pace: film.narrator.pace), now + off * now / sum)
            }
        }
    }

    /// Another length, chosen by the person. As long as nothing was written or added, the number of scenes changes with it.
    public static func change(length goal: Double?, of film: inout Film) {
        film.wantedLength = goal
        guard let goal else { for i in film.scenes.indices where film.scenes[i].hasWords { film.scenes[i].length = nil }; return }
        if film.origin == .idea, film.told != true, film.scenes.allSatisfy({ !$0.hasWords && $0.picture == nil && $0.wanted == nil }) {
            film.scenes = self.film(idea: film.idea, wish: Wish(length: goal, shape: film.shape), exactly: goal).scenes; return
        }
        fit(&film, to: goal)
    }
    /// Tall when most photos are taken upright, wide otherwise.
    public static func shape(for pictures: [Brought]) -> Shape { pictures.filter { $0.picture.ratio < 1 }.count * 2 > pictures.count ? .tall : .wide }

    /// The shortest a scene can be and still say its words.
    public static func least(_ scene: Scene, pace: Double = 1) -> Double {
        let v = Timing.voiceLength(of: scene, pace: pace)
        return v > 0 ? max(Timing.shortest, v + Timing.lead + 0.1) : Timing.shortest
    }

    static func finish(_ film: inout Film, mood: Idea.Mood) {
        film.music = Music(.tune(Tunes.fitting(mood).id))
        var last: Move.Kind = .away
        for i in film.scenes.indices where film.scenes[i].picture == nil {
            // Never the same movement twice in a row.
            let kinds: [Move.Kind] = [.closer, .right, .away, .left]
            let k = kinds[i % kinds.count] == last ? .closer : kinds[i % kinds.count]
            film.scenes[i].move = Move(k, amount: mood == .still ? 0.25 : 0.4); last = k
        }
    }

    /// Fills empty scenes with pictures, in order. Extra pictures become new scenes at the end when asked to.
    public static func fill(_ film: inout Film, with pictures: [Brought], extras: Bool = false) {
        var left = pictures
        for i in film.scenes.indices where film.scenes[i].picture == nil && !left.isEmpty { film.scenes[i].use(left.removeFirst().picture) }
        guard extras else { return }
        for b in left {
            var s = Scene(name: b.label ?? "Extra picture"); s.use(b.picture); film.scenes.append(s)
        }
        unique(&film.scenes)
    }
}

/// The music that ships with Stillway.
public struct Tune: Identifiable, Equatable, Sendable {
    public var id: String, name: String, feels: String, mood: Idea.Mood
}
public enum Tunes {
    public static let all: [Tune] = [
        Tune(id: "window", name: "Window seat", feels: "Quiet piano", mood: .still),
        Tune(id: "kitchen", name: "Kitchen light", feels: "Warm and slow", mood: .warm),
        Tune(id: "walking", name: "Walking home", feels: "Calm, moving along", mood: .calm),
        Tune(id: "morning", name: "Good morning", feels: "Hopeful, it grows", mood: .hopeful),
        Tune(id: "saturday", name: "Saturday", feels: "Light and happy", mood: .happy),
        Tune(id: "ridge", name: "The ridge", feels: "Wide and strong", mood: .big),
    ]
    public static func fitting(_ mood: Idea.Mood) -> Tune { all.first { $0.mood == mood } ?? all[0] }
    public static func named(_ id: String) -> Tune? { all.first { $0.id == id } }
}
public enum PlaceSounds {
    public static let all: [(id: String, name: String)] = [("rain", "Rain"), ("wind", "Wind"), ("waves", "Waves"), ("fire", "Fire"), ("night", "Night"), ("train", "Train"), ("room", "Quiet room"), ("birds", "Birds")]
    public static func name(_ id: String) -> String { all.first { $0.id == id }?.name ?? id }
}
