import Foundation

/// What can be read from one sentence without guessing: length, shape, money, what it's about.
public struct Idea: Equatable, Sendable {
    /// Everything that was written, as it was written.
    public var text = ""
    public var subject: String
    public var title: String
    public var length: Double?
    public var shape: Shape?
    public var limit: Double?
    public var kind: Kind
    public var mood: Mood

    public enum Kind: String, CaseIterable, Sendable { case person, child, memory, trip, day, story, thing, howTo, explain, message, pet, general }
    public enum Mood: String, Sendable { case calm, warm, hopeful, happy, big, still }

    public init(_ text: String) {
        self.text = text
        let t = text.trimmed
        let low = " " + t.lowercased().replacingOccurrences(of: "’", with: "'") + " "
        length = Self.length(in: low)
        shape = Self.shape(in: low)
        limit = Self.money(in: low)
        subject = Self.subject(in: t)
        title = Self.title(from: subject)
        kind = Self.kind(of: low)
        mood = Self.mood(of: low, kind: kind)
    }

    static func has(_ t: String, _ words: [String]) -> Bool { words.contains { t.range(of: "\\b" + $0 + "\\b", options: .regularExpression) != nil } }

    static func length(in t: String) -> Double? {
        let s = Numbers.digits(t)
        if s.contains("minute and a half") { return 90 }
        if s.contains("half a minute") || s.contains("half-minute") { return 30 }
        if s.contains("half an hour") { return 1800 }
        if let m = s.firstMatch(of: /(\d+(?:\.\d+)?)\s*(?:-|\s)?(?:minutes?|mins?)\b(?:\s*(?:and\s*)?(\d+)\s*(?:seconds?|secs?|s)\b)?/) {
            return (Double(m.1) ?? 1) * 60 + (m.2.flatMap { Double($0) } ?? 0)
        }
        if let m = s.firstMatch(of: /(\d+)\s*(?:-|\s)?(?:seconds?|secs?|s)\b/) { return Double(m.1) }
        if let m = s.firstMatch(of: /\b(\d{1,2}):(\d\d)\b(?!\s*(?:am|pm|a\.m|p\.m|o'clock))/), s.contains("long") || s.contains("to \(m.1):") { return (Double(m.1) ?? 0) * 60 + (Double(m.2) ?? 0) }
        if has(s, ["a minute", "one minute", "minute-long", "minute long"]) { return 60 }
        return nil
    }

    static func shape(in t: String) -> Shape? {
        if has(t, ["vertical", "tall", "reel", "reels", "tiktok", "tik tok", "shorts", "9:16", "for my phone", "phone screen", "upright", "stories"]) { return .tall }
        if has(t, ["square", "1:1"]) { return .square }
        if has(t, ["4:5", "portrait shape", "instagram post"]) { return .portrait }
        if has(t, ["youtube", "wide", "widescreen", "horizontal", "landscape shape", "16:9", "tv", "television"]) { return .wide }
        return nil
    }

    static func money(in t: String) -> Double? {
        t.firstMatch(of: /\$\s?(\d+(?:\.\d{1,2})?)/).flatMap { Double($0.1) } ?? t.firstMatch(of: /(\d+(?:\.\d{1,2})?)\s*(?:dollars|bucks|usd)/).flatMap { Double($0.1) }
    }

    /// "Create a three-minute emotional short film about an Indian man who misses his friends. Keep it under $15." → "an Indian man who misses his friends"
    static func subject(in text: String) -> String {
        let first = SentenceMaker.sentences(text).first ?? text
        var s = first.trimmed
        if let r = s.range(of: #"^(?:please\s+)?(?:can you\s+|could you\s+|i want to\s+|i'd like to\s+|i’d like to\s+|i want\s+|help me\s+)?(?:(?:create|make|build|do|produce|turn|write)\s+)?(?:me\s+)?(?:(?:an?|the|my|one|some)\s+)?(?:[\w’'$:\-]+[\s,]+){0,8}?(?:film|movie|video|short|reel|clip|story|documentary|ad|advert|advertisement|trailer|tribute|montage|slideshow|vlog|tiktok)\s*(?:that is\s+)?(?:about|on|of|for|showing|where|telling|explaining|celebrating|to|with)\s+"#, options: [.regularExpression, .caseInsensitive]) {
            s = String(s[r.upperBound...])
        }
        // How long, what shape and for how much are said elsewhere on the screen.
        let extra = #"[\s,;]*(?:\b(?:in|about|around|exactly|under|for|at most|max|less than|not more than|keep it under|with a budget of)\s+)*(?:\$\s?\d+(?:\.\d+)?|\d+\s*(?:dollars|bucks)|(?:\d+|one|two|three|four|five|ten|fifteen|twenty|thirty|sixty|ninety|a|half a)[\s-]*(?:seconds?|secs?|minutes?|mins?)(?:\s+long)?)\s*[.!?]*$"#
        while let r = s.range(of: extra, options: [.regularExpression, .caseInsensitive]), r.lowerBound > s.startIndex { s = String(s[..<r.lowerBound]) }
        while let l = s.last, ".!?,; ".contains(l) { s.removeLast() }
        return s
    }

    static let joiners: Set<String> = ["a", "an", "the", "of", "in", "on", "at", "to", "for", "and", "or", "with", "from", "by", "who", "that", "is", "are", "was", "his", "her", "their", "its", "as", "but", "into"]

    static func title(from subject: String) -> String {
        var subject = subject
        // "A man who misses his childhood friends" is a film about the friends.
        if let m = subject.firstMatch(of: /(?i)\b(?:misses|miss|missing|remembers|remembering|looks for|searches for|dreams of|waits for)\s+(?:his|her|their|my|our|the|an?|old)?\s*(.{4,})$/) { subject = String(m.1) }
        var words = subject.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        while let f = words.first?.lowercased(), ["a", "an", "the", "my", "our", "how", "about", "some"].contains(f), words.count > 1, !(f == "how" && words.count > 2) { words.removeFirst() }
        // Stop where a new thought begins.
        if let cut = words.indices.dropFirst().first(where: { ["who", "which", "that", "because", "when", "while", "living", "where", "before", "after", "but", "so"].contains(words[$0].lowercased()) }) { words = Array(words[..<cut]) }
        if let cut = words.firstIndex(where: { $0.last.map { ",;:.!?".contains($0) } ?? false }) { words = Array(words[...cut]) }
        words = Array(words.prefix(6))
        while let l = words.last?.lowercased(), joiners.contains(l) { words.removeLast() }
        let made = words.enumerated().map { i, w -> String in
            i > 0 && joiners.contains(w.lowercased()) ? w.lowercased() : w.prefix(1).uppercased() + w.dropFirst()
        }.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ",;:.!? "))
        return made.isEmpty ? "New film" : made
    }

    static func kind(of t: String) -> Kind {
        if has(t, ["why", "what is", "what are", "how does", "how do", "how did", "explain", "explains", "explained", "explaining", "history of", "facts about", "the science of"]), !has(t, ["how do i", "how do you"]) { return .explain }
        if has(t, ["how to", "how do", "how does", "how i make", "explain", "explains", "explaining", "recipe", "tutorial", "lesson", "teach", "teaches", "learn", "steps", "guide"]) { return .howTo }
        if has(t, ["product", "ad", "advert", "advertisement", "commercial", "sell", "selling", "launch", "brand", "business", "store", "customers", "sale", "app"]) { return .thing }
        if has(t, ["my dog", "my cat", "our dog", "our cat", "puppy", "kitten", "pet"]) { return .pet }
        if has(t, ["my daughter", "my son", "our daughter", "our son", "my baby", "our baby", "my kid", "my kids", "our kids", "my child", "my niece", "my nephew", "my grandson", "my granddaughter", "first year"]), !has(t, ["wedding", "birthday", "graduation", "party"]) { return .child }
        if has(t, ["wedding", "birthday", "graduation", "party", "anniversary", "concert", "match", "game day", "christmas", "diwali", "holi", "eid", "thanksgiving", "new year", "baby shower", "first day", "day"]) { return .day }
        if has(t, ["trip", "travel", "travelling", "traveling", "vacation", "holiday", "hike", "hiking", "road trip", "journey to", "visit", "national park", "camping", "weekend in", "summer in", "week in", "days in"]) { return .trip }
        if has(t, ["friends", "childhood", "college", "memories", "memory", "misses", "miss", "remember", "school days", "growing up", "nostalgic", "years ago", "used to"]) { return .memory }
        if has(t, ["grandfather", "grandmother", "grandpa", "grandma", "dad", "mom", "mum", "father", "mother", "amma", "nanna", "brother", "sister", "wife", "husband", "son", "daughter", "uncle", "aunt", "teacher", "friend", "coach", "nurse", "portrait of"]) { return .person }
        if has(t, ["motivation", "motivational", "inspire", "inspiring", "never give up", "keep going", "advice", "message", "thank you", "speech"]) { return .message }
        if has(t, ["once upon", "fairy", "dragon", "robot", "princess", "monster", "lion", "alien", "detective", "wizard", "a boy", "a girl", "a man", "a woman", "a child", "a king", "a fox", "an old man", "an old woman", "ghost", "story of a", "a little", "character"]) { return .story }
        return .general
    }

    static func mood(of t: String, kind: Kind) -> Mood {
        if has(t, ["sad", "emotional", "quiet", "slow", "misses", "miss", "goodbye", "lost", "grief", "lonely"]) { return has(t, ["hopeful", "hope", "happy ending"]) ? .hopeful : .still }
        if has(t, ["hope", "hopeful", "inspiring", "inspire", "motivational", "proud"]) { return .hopeful }
        if has(t, ["fun", "funny", "happy", "party", "upbeat", "energetic", "exciting", "birthday"]) { return .happy }
        if has(t, ["epic", "cinematic", "dramatic", "adventure", "mountain", "mountains"]) { return .big }
        switch kind {
        case .person, .memory, .child: return .warm
        case .trip: return .big
        case .day, .pet, .thing: return .happy
        case .message: return .hopeful
        default: return .calm
        }
    }
}

/// "three" → "3", "third" → "3rd".
enum Numbers {
    static let words: [(String, Int)] = [("twenty", 20), ("nineteen", 19), ("eighteen", 18), ("seventeen", 17), ("sixteen", 16), ("fifteen", 15), ("fourteen", 14), ("thirteen", 13), ("twelve", 12), ("eleven", 11), ("ten", 10), ("nine", 9), ("eight", 8), ("seven", 7), ("six", 6), ("five", 5), ("four", 4), ("three", 3), ("two", 2), ("one", 1), ("thirty", 30), ("forty", 40), ("forty-five", 45), ("fifty", 50), ("sixty", 60), ("ninety", 90)]
    static let places: [(String, Int)] = [("first", 1), ("second", 2), ("third", 3), ("fourth", 4), ("fifth", 5), ("sixth", 6), ("seventh", 7), ("eighth", 8), ("ninth", 9), ("tenth", 10), ("eleventh", 11), ("twelfth", 12)]

    static func digits(_ t: String) -> String {
        var s = t
        for (w, n) in words.sorted(by: { $0.0.count > $1.0.count }) { s = s.replacingOccurrences(of: "\\b\(w)\\b", with: "\(n)", options: .regularExpression) }
        return s
    }
    static func order(_ t: String) -> String {
        var s = t
        for (w, n) in places {
            // "a second" and "10 second" are time, "the second scene" is an order.
            if w == "second" { s = s.replacingOccurrences(of: "\\b(?<=the |scene |my )second\\b(?! long)", with: "2nd", options: .regularExpression); continue }
            s = s.replacingOccurrences(of: "\\b\(w)\\b", with: "\(n)\(["st", "nd", "rd"].indices.contains(n - 1) ? ["st", "nd", "rd"][n - 1] : "th")", options: .regularExpression)
        }
        return s
    }
}

public enum SentenceMaker {
    static let short: Set<String> = ["mr.", "mrs.", "ms.", "dr.", "st.", "vs.", "etc.", "e.g.", "i.e.", "a.m.", "p.m.", "no.", "jr.", "sr."]

    /// Whole sentences, exactly as written.
    public static func sentences(_ text: String) -> [String] {
        var out: [String] = [], now = ""
        let chars = Array(text)
        for (i, c) in chars.enumerated() {
            if c == "\n" { if !now.trimmed.isEmpty { out.append(now.trimmed) }; now = ""; continue }
            now.append(c)
            guard ".!?…।".contains(c) else { continue }
            let next = i + 1 < chars.count ? chars[i + 1] : " "
            if ".!?…\"”’')".contains(next) { continue }
            guard next.isWhitespace else { continue }
            let word = now.split(whereSeparator: \.isWhitespace).last.map { $0.lowercased() } ?? ""
            if short.contains(word) || word.range(of: "^[a-z]\\.$", options: .regularExpression) != nil && word != "i." { continue }
            out.append(now.trimmed); now = ""
        }
        // A closing quote right after the full stop belongs to the sentence before.
        if !now.trimmed.isEmpty { out.append(now.trimmed) }
        return out
    }
}
