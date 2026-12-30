import Foundation

/// "Make the college memories warmer" → which scenes change, how, and what the button should say.
/// Runs on every iPhone, with nothing sent anywhere. Nothing is changed until the person agrees.
public struct Asker: Sendable {
    public struct Voice: Equatable, Sendable, Identifiable {
        public var id: String, name: String, accent: String
        public var woman: Bool?
        /// 1 plain, 2 better, 3 best.
        public var quality: Int
        public init(id: String, name: String, accent: String, woman: Bool?, quality: Int) { self.id = id; self.name = name; self.accent = accent; self.woman = woman; self.quality = quality }
    }
    public var voices: [Voice] = []
    public var people: [Person] = []
    public var places: [Place] = []
    /// The scene on screen: "this scene".
    public var current: Scene.ID?
    public init(voices: [Voice] = [], people: [Person] = [], places: [Place] = [], current: Scene.ID? = nil) { self.voices = voices; self.people = people; self.places = places; self.current = current }

    public struct Proposal: Equatable, Sendable {
        /// "Make 5 scenes warmer"
        public var title: String
        /// "Makes 5 scenes warmer."
        public var sentence: String = ""
        /// "Change 5 scenes"
        public var button: String
        public var film: Film
        /// The scenes that will be different, for the lines of light.
        public var scenes: [Scene.ID]
        /// Things worth knowing before saying yes.
        public var notes: [String]
    }
    public enum Page: Equatable, Sendable { case scene(Scene.ID), voice, words, music, captions, colors, titles, order, save, versions, cut(Double?), record }
    public enum Answer: Equatable, Sendable {
        case change(Proposal)
        /// Something the person does themselves: opens the right place.
        case open(Page, say: String)
        case undo
        /// Needs new words. The phone's own language model can do it where there is one.
        case write(ask: String, scenes: [Scene.ID])
        /// Needs a new picture from a service.
        case picture(ask: String, scenes: [Scene.ID])
        case cannot(String)
    }

    /// Things to try on this film. Only what really changes something, the most useful first.
    public static func examples(for film: Film) -> [String] {
        let l = Timing(film).length, asker = Asker()
        let all = [l > 34 ? "Make it shorter" : l < 20 ? "Make it longer" : nil, "Warmer colors", "Happier music", "Bigger captions", film.shape == .tall ? "Make it wide" : "Make it tall", "Slower voice", "Black and white", "Take out the pauses", "Move less"].compactMap { $0 }
        return all.filter { t in
            if !film.speaks, t.contains("voice") || t.contains("captions") || t.contains("pauses") { return false }
            if case .change(let p) = asker.read(t, film: film) { return p.film != film }; return false
        }
    }

    // MARK: Reading

    public func read(_ text: String, film: Film) -> Answer {
        var quotes: [String] = []
        var t = text.trimmed.replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "“", with: "\"").replacingOccurrences(of: "”", with: "\"")
        guard !t.isEmpty else { return .cannot("Say what you’d like to change, like “make it 30 seconds”.") }
        guard !film.scenes.isEmpty else { return .cannot("This film has no scenes yet.") }
        while let r = t.range(of: "\"[^\"]*\"", options: .regularExpression) {
            quotes.append(String(t[r].dropFirst().dropLast())); t.replaceSubrange(r, with: " ‹\(quotes.count - 1)› ")
        }
        var low = " " + t.lowercased() + " "
        // Said in one breath, but one thing.
        for (a, b) in [("black and white", "blackwhite"), ("black & white", "blackwhite"), ("black-and-white", "blackwhite"), ("in and out", "inout"), ("half a minute", "30 seconds"), ("minute and a half", "90 seconds")] { low = low.replacingOccurrences(of: a, with: b) }
        low = Numbers.digits(Numbers.order(low))
        if has(low, ["undo", "go back to before", "put it back", "take that back", "never mind that", "revert"]) { return .undo }

        // "scenes 2 and 3" must not be split at the "and".
        low = low.replacingOccurrences(of: #"(\d+)(?:th|nd|st|rd)?\s*(?:and|&)\s*(?:scene\s*)?(\d+)(?:th|nd|st|rd)?\b"#, with: "$1,$2", options: .regularExpression)
        let parts = low.replacingOccurrences(of: #"\s(?:and then|and also|and|then|also|plus|but(?! not))\s|[;.!?]\s"#, with: "|", options: .regularExpression)
            .split(separator: "|").map { " " + String($0).trimmed + " " }.filter { !$0.trimmed.isEmpty }

        var film2 = film, titles: [String] = [], buttons: [String] = [], notes: [String] = [], touched: Set<Scene.ID> = [], missed: [String] = [], scope: Scope?
        var first: Answer?
        for (n, whole) in (parts.isEmpty ? [low] : parts).enumerated() {
            // "Black and white except the ending": everything but what comes after.
            var part = whole, found: Scope?
            if let r = whole.range(of: #"\s(?:except(?: for)?|apart from|but not|other than|all but)\s"#, options: .regularExpression), let out = self.scope(" " + String(whole[r.upperBound...]).trimmed + " ", film2), !out.ids.isEmpty {
                part = String(whole[..<r.lowerBound]) + " "
                let inside = self.scope(part, film2)?.ids ?? film2.scenes.map(\.id), rest = inside.filter { !out.ids.contains($0) }
                if !rest.isEmpty { found = Scope(ids: rest, name: "everything except \(out.name)") }
            } else { found = self.scope(whole, film2) }
            let use = found ?? (n > 0 ? scope : nil)
            switch one(part, scope: use, film: film2, quotes: quotes, notes: &notes) {
            case .did(let new, let title, let button, let ids):
                film2 = new; titles.append(title); if let button { buttons.append(button) }; touched.formUnion(ids)
                if found != nil { scope = found }
            case .other(let a): if first == nil { first = a }
            case .no: missed.append(part.trimmed)
            }
        }
        if titles.isEmpty {
            // Joined words sometimes make sense only together.
            if parts.count > 1, first == nil, case .did(let new, let title, let button, let ids) = one(low, scope: self.scope(low, film), film: film, quotes: quotes, notes: &notes) {
                return finish(film, new, [title], button.map { [$0] } ?? [], ids, notes)
            }
            return first ?? unknown(low, film: film, text: text)
        }
        if case .cannot(let why)? = first { notes.append(why) }
        if let m = missed.first, parts.count > 1 { notes.append("I didn’t understand “\(m)”, so that part stays as it is.") }
        return finish(film, film2, titles, buttons, touched, notes)
    }

    func finish(_ old: Film, _ new: Film, _ titles: [String], _ buttons: [String], _ touched: Set<Scene.ID>, _ notes: [String]) -> Answer {
        var kept = new
        // A locked scene stays exactly as it is.
        var lockedNames: [String] = []
        for s in old.scenes where s.locked && touched.contains(s.id) {
            if let i = kept.index(s.id), kept.scenes[i] != s { kept.scenes[i] = s; lockedNames.append(s.name) }
        }
        var notes = notes
        if !lockedNames.isEmpty { notes.append("\(Say.list(lockedNames)) \(lockedNames.count == 1 ? "is" : "are") locked and stay\(lockedNames.count == 1 ? "s" : "") the same.") }
        if kept == old { return .cannot(notes.first ?? "It’s already like that.") }
        let ids = (old.scenes.map(\.id) + new.scenes.map(\.id).filter { old.index($0) == nil }).filter { touched.contains($0) && !(old[$0]?.locked ?? false) }
        kept.changed = Date()
        let button = buttons.count == 1 ? buttons[0] : ids.isEmpty ? "Change the film" : ids.count == old.scenes.count && ids.count > 1 ? "Change all \(ids.count) scenes" : "Change \(Say.number(ids.count, "scene"))"
        return .change(Proposal(title: titles.count == 1 ? titles[0] : titles.enumerated().map { $0 == 0 ? $1 : PlanMaker.lowerFirst2($1) }.joined(separator: ", "), sentence: Say.list(titles.enumerated().map { $0 == 0 ? Say.does($1) : PlanMaker.lowerFirst2(Say.does($1)) }) + ".", button: button, film: kept, scenes: ids, notes: notes))
    }

    enum Part { case did(Film, title: String, button: String?, Set<Scene.ID>), other(Answer), no }

    // MARK: Which scenes

    /// "the 5 college scenes", "the 3 scenes in the old kitchen", "the 2 Paris scenes": everyday words go small, real names stay.
    static func place(_ name: String, _ n: Int) -> String {
        if name.contains(" ") { return "the \(n == 1 ? "scene" : "\(n) scenes") in \(name.hasPrefix("The ") ? "the " + name.dropFirst(4) : name)" }
        let name = everyday.contains(name.lowercased()) ? name.lowercased() : name
        return n == 1 ? "the \(name) scene" : "the \(n) \(name) scenes"
    }
    static let everyday: Set<String> = ["airport", "apartment", "backyard", "balcony", "bar", "beach", "bedroom", "cafe", "café", "campus", "church", "city", "classroom", "college", "farm", "forest", "garage", "garden", "gym", "hills", "home", "hospital", "hostel", "hotel", "house", "kitchen", "lake", "library", "market", "mosque", "mountain", "mountains", "museum", "office", "outside", "park", "playground", "restaurant", "river", "roof", "rooftop", "school", "shop", "stadium", "station", "store", "street", "studio", "temple", "terrace", "theater", "train", "university", "village", "work", "workshop", "yard"]
    struct Scope: Equatable { var ids: [Scene.ID]; var name: String; var exact = true }

    func scope(_ t: String, _ film: Film) -> Scope? {
        let s = film.scenes, n = s.count
        func at(_ i: Int) -> Scope? { i >= 1 && i <= n ? Scope(ids: [s[i - 1].id], name: s[i - 1].name) : nil }
        if let m = t.firstMatch(of: /scenes?\s*(?:number\s*)?(\d+)\s*(?:-|–|to|through|until)\s*(?:scene\s*)?(\d+)/), let a = Int(m.1), let b = Int(m.2), a >= 1, a <= b, b <= n { return Scope(ids: s[(a - 1)...(b - 1)].map(\.id), name: "scenes \(a) to \(b)") }
        if let m = t.firstMatch(of: /scenes?\s*(?:number\s*)?(\d+(?:\s*,\s*\d+)+)/) {
            let nums = m.1.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }.filter { $0 >= 1 && $0 <= n }
            if !nums.isEmpty { return Scope(ids: nums.map { s[$0 - 1].id }, name: "scenes \(Say.list(nums.map(String.init)))") }
        }
        if let m = t.firstMatch(of: /(?:scene|picture|photo|clip|shot)\s*(?:number\s*)?(\d+)\b/), let i = Int(m.1) { return at(i) ?? Scope(ids: [], name: "scene \(i)") }
        if let m = t.firstMatch(of: /(\d+)(?:th|nd|rd|st)\s+(?:scene|picture|photo|clip|shot|1)/), let i = Int(m.1) { return at(i) ?? Scope(ids: [], name: "scene \(i)") }
        if let m = t.firstMatch(of: /(?:first|1st)\s+(\d+)\s+(?:scenes|pictures|photos|clips|shots)/), let k = Int(m.1) { return Scope(ids: s.prefix(k).map(\.id), name: "the first \(min(k, n)) scenes") }
        if let m = t.firstMatch(of: /last\s+(\d+)\s+(?:scenes|pictures|photos|clips|shots)/), let k = Int(m.1) { return Scope(ids: s.suffix(k).map(\.id), name: "the last \(min(k, n)) scenes") }
        if has(t, ["this scene", "this one", "this picture", "this photo", "this clip", "this part"]), let c = current, let x = film[c] { return Scope(ids: [c], name: x.name) }
        if has(t, ["last scene", "final scene", "last picture", "last photo", "last clip", "last shot"]) { return at(n) }
        if has(t, ["opening title", "opening titles", "end title", "closing title", "closing credits", "end credits"]) { return nil }
        // A scene called by its name.
        let named = s.filter { x in
            let k = x.name.lowercased().replacingOccurrences(of: "’", with: "'")
            return k.count > 2 && t.contains(" " + k + " ") || k.hasPrefix("the ") && t.contains(" " + k.dropFirst(4) + " ")
        }
        if let best = named.max(by: { $0.name.count < $1.name.count }) { return Scope(ids: [best.id], name: best.name) }
        if has(t, ["the opening", "the beginning", "the start", "the intro", "at the start", "at the beginning", "opening scene", "first scene", "first bit", "first part"]) { return Scope(ids: Array(s.prefix(max(1, n / 6)).map(\.id)), name: "the beginning") }
        if has(t, ["the ending", "the end", "at the end", "ending"]) { return Scope(ids: Array(s.suffix(max(1, n / 6)).map(\.id)), name: "the ending") }
        if has(t, ["the middle", "in the middle"]), n >= 3 { return Scope(ids: s[(n / 3)..<(n - n / 3)].map(\.id), name: "the middle") }
        // People and places the film knows.
        for p in people where p.name.count > 1 && t.contains(" " + p.name.lowercased()) {
            let ids = s.filter { $0.people.contains(p.id) }.map(\.id)
            if !ids.isEmpty { return Scope(ids: ids, name: ids.count == 1 ? "the scene with \(p.name)" : "the \(ids.count) scenes with \(p.name)") }
        }
        for p in places where p.name.count > 2 && t.contains(" " + p.name.lowercased().replacingOccurrences(of: "the ", with: "")) {
            let ids = s.filter { $0.place == p.id }.map(\.id)
            if !ids.isEmpty { return Scope(ids: ids, name: Self.place(p.name, ids.count)) }
        }
        if has(t, ["all", "every", "everything", "whole", "entire", "each"]) { return nil }
        // Words that appear in a scene: "the rain scene", "the photos of the lake".
        if let m = t.firstMatch(of: /(?:the|every|all)\s+([a-z' ]{3,40}?)\s+(?:scenes?|parts?|photos?|pictures?|clips?|memories|shots?)\b/) ?? t.firstMatch(of: /(?:scenes?|parts?|photos?|pictures?|clips?|shots?)\s+(?:of|with|about|where|at|in)\s+(?:the\s+|my\s+|a\s+)?([a-z' ]{3,30}?)\s*(?:$|\b(?:warmer|longer|shorter|darker|brighter|cooler|slower|faster|softer|more|less|look)\b)/) {
            let keys = m.1.split(separator: " ").map(String.init).filter { $0.count > 2 && !PlanMaker.weak.contains($0) && !["make", "first", "last", "other", "same"].contains($0) }
            let hits = s.filter { x in keys.contains { k in (x.name + " " + x.words + " " + x.see).lowercased().contains(k) } }
            if !keys.isEmpty, !hits.isEmpty, hits.count < n { return Scope(ids: hits.map(\.id), name: hits.count == 1 ? hits[0].name : "the \(hits.count) scenes with “\(keys.joined(separator: " "))”", exact: false) }
        }
        return nil
    }

    func has(_ t: String, _ w: [String]) -> Bool { Idea.has(t, w.map { NSRegularExpression.escapedPattern(for: $0) }) }

    // MARK: One request

    func one(_ t: String, scope: Scope?, film: Film, quotes: [String], notes: inout [String]) -> Part {
        if let scope, scope.ids.isEmpty { return .other(.cannot("There is no \(scope.name). This film has \(Say.number(film.scenes.count, "scene")).")) }
        let ids = scope?.ids ?? film.scenes.map(\.id)
        let who = scope.map { sc in sc.ids.count == 1 && film[sc.ids[0]]?.name == sc.name ? "“\(sc.name)”" : sc.name } ?? "the film"
        let quote = t.firstMatch(of: /‹(\d+)›/).flatMap { Int($0.1) }.flatMap { $0 < quotes.count ? quotes[$0].trimmed : nil }
        func every(_ f: (inout Scene) -> Void) -> Film { var g = film; for i in g.scenes.indices where ids.contains(g.scenes[i].id) { f(&g.scenes[i]) }; return g }
        func change(_ n: Int) -> String { n == film.scenes.count && n > 1 ? "Change all \(n) scenes" : "Change \(Say.number(n, "scene"))" }

        // Titles and names
        if let q = quote, has(t, ["call it", "name it", "rename", "title it", "called", "the title to", "new name", "the name to"]) {
            var g = film
            if let scope, scope.ids.count == 1, !has(t, ["film", "movie", "video"]) { g[scope.ids[0]]?.name = q; return .did(g, title: "Call the scene “\(q)”", button: "Rename the scene", Set(scope.ids)) }
            g.title = q; if g.opening != nil { g.opening?.text = q }
            return .did(g, title: "Call it “\(q)”", button: "Rename the film", [])
        }
        if has(t, ["title", "titles", "credits", "end card"]) {
            var g = film
            let end = has(t, ["end", "ending", "closing", "last", "credits"])
            if has(t, ["remove", "no", "without", "delete", "take out", "take off", "drop", "hide"]) {
                if end { g.closing = nil } else { g.opening = nil }
                return .did(g, title: end ? "Take the closing title out" : "Take the title out", button: "Take it out", Set([end ? film.scenes.last!.id : film.scenes[0].id]))
            }
            if let q = quote {
                if end { g.closing = TitleCard(q) } else { g.opening = TitleCard(q) }
                return .did(g, title: end ? "End with “\(q)”" : "Open with “\(q)”", button: "Add the title", Set([end ? film.scenes.last!.id : film.scenes[0].id]))
            }
            if has(t, ["add", "put", "show", "with"]) {
                // There is one already: the place to change it is more use than "it's already like that".
                if end ? film.closing != nil : film.opening != nil { return .other(.open(.titles, say: "Change the titles")) }
                if end { g.closing = TitleCard("The end") } else { g.opening = TitleCard(film.title) }
                return .did(g, title: end ? "Add a closing title" : "Open with the film’s title", button: "Add the title", Set([end ? film.scenes.last!.id : film.scenes[0].id]))
            }
            return .other(.open(.titles, say: "Titles"))
        }

        // Voice, words
        if has(t, ["pauses", "pause", "silence", "silences", "gaps", "gap", "dead air", "um", "ums"]) {
            if has(t, ["add", "longer", "more", "bigger"]) {
                let g = every { $0.breath = min($0.breath + 0.8, 4) }
                return .did(g, title: "Leave more room after each line", button: change(ids.count), Set(ids))
            }
            let spoken = ids.filter { film[$0]?.hasWords == true || film[$0]?.spoken != nil }
            if spoken.isEmpty { return .other(.cannot("Nobody speaks in \(who), so there are no pauses to take out.")) }
            var g = film
            for i in g.scenes.indices where spoken.contains(g.scenes[i].id) { g.scenes[i].breath = 0.1; g.scenes[i].length = nil; g.scenes[i].tight = true }
            return .did(g, title: "Take out the pauses", button: change(spoken.count), Set(spoken))
        }
        if let a = voice(t, film: film, quote: quote, scope: scope) { return a }
        if let a = music(t, film: film) { return a }
        if let a = captions(t, film: film) { return a }

        // Shape
        if let shape = Idea.shape(in: t), !has(t, ["story"]) {
            if film.shape == shape { return .other(.cannot("It’s already \(shape.name.lowercased()).")) }
            var g = film; g.shape = shape
            return .did(g, title: "Make it \(shape.name.lowercased())", button: "Make it \(shape.name.lowercased())", Set(film.scenes.map(\.id)))
        }

        // Scenes: out, twice, in two, another order
        if has(t, ["swap", "switch"]), let m = t.firstMatch(of: /(\d+)\D+(\d+)/), let a = Int(m.1), let b = Int(m.2), a >= 1, b >= 1, a <= film.scenes.count, b <= film.scenes.count, a != b {
            var g = film; g.scenes.swapAt(a - 1, b - 1)
            return .did(g, title: "Swap \(film.scenes[a - 1].name) and \(film.scenes[b - 1].name)", button: "Swap them", [film.scenes[a - 1].id, film.scenes[b - 1].id])
        }
        if has(t, ["move", "put", "bring", "place"]), let scope, scope.ids.count == 1 || t.firstMatch(of: /(?:before|after)\s+(?:scene\s*)?\d+/) != nil, let from = film.index(scope.ids[0]) {
            var to: Int?
            if let m = t.firstMatch(of: /(before|after)\s+(?:the\s+)?(?:scene\s*)?(\d+)/), let k = Int(m.2), k >= 1, k <= film.scenes.count { to = m.1 == "before" ? k - 1 : k }
            else if has(t, ["to the start", "to the beginning", "at the start", "at the beginning", "first", "to the front"]) { to = 0 }
            else if has(t, ["to the end", "at the end", "last"]) { to = film.scenes.count }
            if let to, has(t, ["to", "before", "after", "at", "first", "last"]), !(to == from || to == from + 1) {
                // "Move scene 4 before scene 2": the first number is the one that moves.
                var from = from
                if let m = t.firstMatch(of: /scene\s*(\d+)/), let k = Int(m.1), k >= 1, k <= film.scenes.count { from = k - 1 }
                var g = film; let s = g.scenes.remove(at: from); g.scenes.insert(s, at: to > from ? to - 1 : to)
                let place = to == 0 ? "to the start" : to == film.scenes.count ? "to the end" : "before \(film.scenes[to].name)"
                return .did(g, title: "Move \(s.name) \(place)", button: "Move it", [s.id])
            }
        }
        if has(t, ["remove", "delete", "cut out", "take out", "get rid of", "drop", "lose", "leave out"]), let scope, !has(t, ["color", "colour", "sound", "text", "writing", "words on"]) {
            if scope.ids.count >= film.scenes.count { return .other(.cannot("That would leave no film. Keep at least one scene.")) }
            var g = film; g.scenes.removeAll { scope.ids.contains($0.id) }
            return .did(g, title: "Take out \(who)", button: "Take out \(Say.number(scope.ids.count, "scene"))", Set(scope.ids))
        }
        if has(t, ["duplicate", "repeat", "twice", "copy"]), let scope, scope.ids.count == 1, let i = film.index(scope.ids[0]) {
            var g = film, s = g.scenes[i]; s.id = UUID(); s.name += " again"; g.scenes.insert(s, at: i + 1)
            return .did(g, title: "Show \(who) twice", button: "Copy the scene", [s.id])
        }
        if has(t, ["split", "in 2", "in half"]), let scope, scope.ids.count == 1 {
            var g = film
            guard let new = g.split(scope.ids[0]) else { return .other(.cannot("\(film[scope.ids[0]]!.name) is too short to split.")) }
            return .did(g, title: "Split \(who) in two", button: "Split the scene", [scope.ids[0], new])
        }

        // Words on the picture
        if quote == nil, has(t, ["text", "writing", "letters", "font"]), has(t, ["bigger", "larger", "smaller", "big", "small", "large"]) { return captions(" captions" + t, film: film) ?? .no }
        if let q = quote, has(t, ["write", "text", "put", "show", "add", "on screen", "over"]) {
            let target = scope?.ids ?? current.map { [$0] } ?? [film.scenes[0].id]
            let place: ScreenText.Place = has(t, ["top"]) ? .top : has(t, ["bottom"]) ? .bottom : .middle
            var g = film; for i in target { g[i]?.text = ScreenText(q, place: place) }
            return .did(g, title: "Write “\(q)” on \(film[target[0]]!.name)", button: "Add the words", Set(target))
        }
        if has(t, ["remove", "no", "without", "take off", "hide"]), has(t, ["text", "writing", "words on screen", "words on the screen"]) {
            let with = ids.filter { film[$0]?.text != nil }
            if with.isEmpty { return .other(.cannot("There’s no writing on \(who).")) }
            return .did(every { $0.text = nil }, title: "Take the writing off", button: change(with.count), Set(with))
        }

        // Joins
        if has(t, ["fade", "fades", "transition", "transitions", "melt", "dissolve", "crossfade", "straight cuts", "hard cuts", "slide between", "cuts"]) || has(t, ["between scenes", "between the scenes"]) {
            let j: Join = has(t, ["no", "none", "remove", "straight", "hard", "cuts", "without"]) ? .cut : has(t, ["black", "dark"]) ? .dark : has(t, ["white", "light"]) ? .light : has(t, ["slide", "swipe"]) ? .slide : .blend
            var g = film
            if let scope { for i in scope.ids { g[i]?.join = j } } else { g.join = j; for i in g.scenes.indices { g.scenes[i].join = nil } }
            let title = switch j { case .cut: "Switch from scene to scene at once"; case .blend: "Melt one scene into the next"; case .dark: "Go through black between scenes"; case .light: "Go through white between scenes"; case .slide: "Slide from scene to scene" }
            return .did(g, title: title, button: change(ids.count), Set(ids))
        }

        // Movement
        if has(t, ["still", "stop moving", "no movement", "no motion", "don't move", "stay still", "less movement", "less motion", "move less", "calmer pictures", "zoom", "pan", "movement", "motion", "move more", "moving"]) || has(t, ["closer", "drift"]) {
            if has(t, ["still", "stop", "no movement", "no motion", "don't", "no zoom", "without"]) || (has(t, ["no"]) && !has(t, ["not"])) {
                return .did(every { $0.move = Move(.still) }, title: scope == nil ? "Hold every picture still" : "Hold \(who) still", button: change(ids.count), Set(ids))
            }
            if has(t, ["less", "slower", "gentler", "softer"]) { return .did(every { $0.move.amount = max(0.1, $0.move.amount * 0.5) }, title: "Move more gently", button: change(ids.count), Set(ids)) }
            let kind: Move.Kind? = has(t, ["zoom out", "away", "wider"]) ? .away : has(t, ["zoom in", "zoom", "closer"]) ? .closer : has(t, ["left"]) ? .left : has(t, ["right"]) ? .right : has(t, ["up"]) ? .up : has(t, ["down"]) ? .down : nil
            if let kind { return .did(every { $0.move = Move(kind, amount: max($0.move.amount, 0.4)) }, title: scope == nil ? "\(kind.name) in every scene" : "\(kind.name) in \(who)", button: change(ids.count), Set(ids)) }
            return .did(every { if $0.move.kind == .still { $0.move.kind = .closer }; $0.move.amount = min(1, max(0.35, $0.move.amount * 1.7)) }, title: "Move more", button: change(ids.count), Set(ids))
        }

        // Colors
        if let (look, title) = color(t) {
            var g = film
            if let scope { for i in scope.ids { g[i]?.look = look } } else { g.look = look; g.lookAmount = 1; for i in g.scenes.indices { g.scenes[i].look = nil } }
            if g == film { return .other(.cannot("\(scope == nil ? "It’s" : "\(who.prefix(1).uppercased() + who.dropFirst()) \(ids.count > 1 && scope?.name.hasPrefix("the ") == true && scope?.name.contains("scenes") == true || scope?.name.hasPrefix("scenes") == true ? "are" : "is")") already like that.")) }
            return .did(g, title: scope == nil ? "Make it \(title)" : "Make \(who) \(title)", button: change(ids.count), Set(ids))
        }

        // Length and pace
        if let a = length(t, scope: scope, film: film, ids: ids, who: who, notes: &notes) { return a }

        // Needs new words or a new picture
        if has(t, ["rewrite", "reword", "funnier", "funny", "sadder", "more emotional", "simpler", "translate", "in spanish", "in hindi", "in telugu", "in french", "better words", "script", "story", "dialogue", "more interesting", "the words", "the narration", "what the voice says"]) {
            return .other(.write(ask: t.trimmed, scenes: ids))
        }
        if has(t, ["replace", "change", "different", "another", "new", "swap"]), has(t, ["picture", "photo", "clip", "image", "pictures", "photos"]), t.firstMatch(of: /\bwith (?:a|an|the|some)\b/) == nil {
            let id = scope?.ids.first ?? current ?? film.scenes[0].id
            return .other(.open(.scene(id), say: "Pick the new picture"))
        }
        if has(t, ["watercolor", "watercolour", "cartoon", "anime", "painting", "sketch", "clay", "3d", "animated", "animation", "rain", "rainy", "snow", "snowy", "night", "sunset", "background", "replace", "turn", "comic", "drawn", "wearing", "clothes", "dressed", "in new york", "look like"]) {
            return .other(.picture(ask: t.trimmed, scenes: ids))
        }
        return .no
    }

    func color(_ t: String) -> (Look, String)? {
        if has(t, ["blackwhite", "b&w", "bw", "monochrome", "no color", "no colour", "without color", "grayscale", "greyscale", "take the color out"]) { return (.blackWhite, "black and white") }
        if has(t, ["original colors", "original colours", "natural", "normal colors", "no filter", "real colors", "as they were"]) { return (.natural, "natural") }
        if has(t, ["warm", "warmer", "cozy", "cosy", "cozier", "golden", "sunnier", "sunny"]) { return (.warm, "warmer") }
        if has(t, ["cool", "cooler", "cold", "colder", "bluer", "blue", "icy"]) { return (.cool, "cooler") }
        if has(t, ["bright", "brighter", "lighter"]) { return (.bright, "brighter") }
        if has(t, ["dark", "darker", "dim", "dimmer", "moody", "moodier"]) { return (.dim, "darker") }
        if has(t, ["soft", "softer", "dreamy", "dreamier", "gentle", "gentler", "hazy"]) { return (.soft, "softer") }
        if has(t, ["colorful", "colourful", "more color", "more colour", "vivid", "rich", "richer", "vibrant", "saturated", "punchy", "pop"]) { return (.rich, "more colorful") }
        if has(t, ["old", "older", "vintage", "retro", "old film", "nostalgic", "film look", "grainy", "grain", "super 8", "90s", "80s", "70s"]) { return (.old, "look like old film") }
        if has(t, ["faded", "washed out", "paler", "pale", "muted", "less color", "less colour"]) { return (.faded, "more faded") }
        return nil
    }

    func length(_ t: String, scope: Scope?, film: Film, ids: [Scene.ID], who: String, notes: inout [String]) -> Part? {
        let now = Timing(film)
        if let goal = Idea.length(in: t), scope == nil || scope!.ids.count == film.scenes.count {
            guard goal >= 3 else { return .other(.cannot("A film needs at least 3 seconds.")) }
            if has(t, ["trailer", "short version", "teaser", "shorter version", "cut down", "highlight", "highlights", "version"]) { return .other(.open(.cut(goal), say: "Make a version of \(Say.length(goal))")) }
            if has(t, ["add", "longer by", "more"]) || t.contains(/(?:seconds?|minutes?)\s+longer/), !has(t, ["no more", "not more"]) { return total(now.length + goal, film, now, &notes) }
            if has(t, ["shorter by", "less", "cut", "remove", "take off", "trim"]) || t.contains(/(?:seconds?|minutes?)\s+shorter/), !has(t, ["to", "down to", "less than"]) { return total(now.length - goal, film, now, &notes) }
            return total(goal, film, now, &notes)
        }
        if let goal = Idea.length(in: t), let scope {
            let each = has(t, ["add", "longer by", "more"]) ? nil : goal
            var g = film, tight: [String] = []
            for i in scope.ids {
                guard let s = g[i] else { continue }
                let want = each ?? Timing.length(of: s, pace: g.narrator.pace) + goal, low = PlanMaker.least(s, pace: g.narrator.pace)
                if want < low - 0.05 { tight.append(s.name) }
                g[i]?.length = max(want, low)
            }
            if let n = tight.first { notes.append("The voice in \(n) needs a little longer than that.") }
            return .did(g, title: each == nil ? "Hold \(who) \(Say.length(goal)) longer" : "Make \(who) \(Say.length(goal))", button: "Change \(Say.number(scope.ids.count, "scene"))", Set(scope.ids))
        }
        if has(t, ["trailer", "teaser", "short version", "shorter version", "highlights"]) { return .other(.open(.cut(30), say: "Make a shorter version")) }
        let longer = has(t, ["longer", "extend", "slower", "slow", "slow down", "hold", "linger", "stretch", "more time", "slow motion", "slow-motion"])
        let shorter = has(t, ["shorter", "faster", "quicker", "speed up", "speed it up", "tighter", "snappier", "shorten", "less time", "fast", "hurry", "too long"])
        guard longer != shorter else { return has(t, ["too short"]) ? total(now.length * 1.25, film, now, &notes) : nil }
        if let scope {
            var g = film
            for i in scope.ids {
                guard let s = g[i] else { continue }
                if s.picture?.kind == .clip, has(t, ["slower", "slow", "slow down", "slow motion", "slow-motion", "faster", "speed up", "fast", "quicker"]) { g[i]?.speed = longer ? max(0.25, s.speed * 0.6) : min(4, s.speed * 1.5) }
                else { let pace = g.narrator.pace; g[i]?.length = max(PlanMaker.least(s, pace: pace), Timing.length(of: s, pace: pace) * (longer ? 1.35 : 0.72)) }
            }
            if g == film { return .other(.cannot("\(who.prefix(1).uppercased() + who.dropFirst()) can’t get shorter without losing words. Take some words out first.")) }
            return .did(g, title: longer ? "Hold \(who) longer" : "Make \(who) shorter", button: "Change \(Say.number(scope.ids.count, "scene"))", Set(scope.ids))
        }
        return total(now.length * (longer ? 1.2 : 0.8), film, now, &notes)
    }

    func total(_ goal: Double, _ film: Film, _ now: Timing, _ notes: inout [String]) -> Part {
        guard goal >= 3 else { return .other(.cannot("A film needs at least 3 seconds.")) }
        var g = film
        g.wantedLength = goal
        PlanMaker.fit(&g, to: goal)
        var got = Timing(g).length
        if got > goal + 0.5, film.scenes.contains(where: { $0.hasWords }), film.narrator.kind != .own {
            // The words don't fit. A slightly quicker voice is the first thing to try, up to what still sounds natural.
            let need = min(1.2, film.narrator.pace * got / goal)
            if need > film.narrator.pace + 0.02 {
                for i in g.scenes.indices where g.scenes[i].hasWords { g.scenes[i].spoken = nil }
                g.narrator.pace = need
                PlanMaker.fit(&g, to: goal); got = Timing(g).length
                notes.append("The voice speaks a little faster so the words fit.")
            }
        }
        // Far from what was asked: a version with fewer scenes gets there without rushing anyone.
        if got > goal + max(2, goal * 0.08), goal >= 8, goal <= now.length - 2 { return .other(.open(.cut(goal), say: "Make a version of \(Say.length(goal))")) }
        if got > goal + 0.5 { notes.append("The words need \(Say.length(got)). Take some out to get to \(Say.length(goal)).") }
        if abs(got - now.length) < 0.3 { return .other(.cannot(notes.last ?? "It’s already \(Say.length(now.length)).")) }
        let changed = zip(Timing(film).slots, Timing(g).slots).filter { abs($0.length - $1.length) > 0.04 }.map(\.0.id)
        return .did(g, title: "Make it \(Say.length(got))", button: "Make it \(Say.length(got))", Set(changed))
    }

    // MARK: Voice, music, captions

    func voice(_ t: String, film: Film, quote: String?, scope: Scope?) -> Part? {
        let about = has(t, ["voice", "narrator", "narration", "speaker", "speak", "speaks", "talk", "talks", "talking", "read it", "reads", "accent", "voiceover", "voice-over", "say it", "speech"])
        if let q = quote, has(t, ["say", "says", "voice", "words", "narration", "line"]), !has(t, ["title", "write", "on screen"]) {
            let id = scope?.ids.first ?? current ?? film.scenes[0].id
            var g = film; g[id]?.words = q; g[id]?.spoken = nil; g[id]?.length = nil
            return .did(g, title: "Say “\(q)” in \(film[id]!.name)", button: "Change the words", [id])
        }
        guard about else { return nil }
        let speaking = film.scenes.filter { $0.hasWords }.map(\.id)
        if has(t, ["my voice", "my own voice", "record", "i'll read", "i will read", "let me read"]) { return .other(.open(.record, say: "Record your voice")) }
        if has(t, ["no", "remove", "without", "mute", "turn off", "delete", "silent", "take out"]), !has(t, ["pauses"]) {
            if film.narrator.kind == .silent { return .other(.cannot("There is no voice in this film.")) }
            var g = film; g.narrator.kind = .silent
            return .did(g, title: "Take the voice out", button: "Take the voice out", Set(speaking))
        }
        if speaking.isEmpty { return .other(.open(.words, say: "Write the words first")) }
        if case .own = film.narrator.kind { return .other(.cannot("This is your own recording, so Stillway leaves it alone. You can record it again or pick another voice under Voice.")) }
        var g = film, title: String?
        func again() { for i in g.scenes.indices { g.scenes[i].spoken = nil } }
        let current: Voice? = { if case .phone(let id) = film.narrator.kind { return voices.first { $0.id == id } }; return nil }()
        func pick(_ ok: (Voice) -> Bool) -> Voice? { voices.filter { ok($0) && $0.id != current?.id }.max { $0.quality < $1.quality } }
        if has(t, ["woman", "woman's", "female", "girl", "lady", "women's"]) { if let v = pick({ $0.woman == true }) { g.narrator.kind = .phone(id: v.id); title = "Let \(v.name) read it" } else { return .other(.cannot("This iPhone has no other woman’s voice yet. You can add voices in the iPhone’s Settings, under Accessibility.")) } }
        else if has(t, ["man", "man's", "male", "guy", "men's"]) { if let v = pick({ $0.woman == false }) { g.narrator.kind = .phone(id: v.id); title = "Let \(v.name) read it" } else { return .other(.cannot("This iPhone has no other man’s voice yet. You can add voices in the iPhone’s Settings, under Accessibility.")) } }
        for (words, name) in [(["british", "english accent", "uk"], "British"), (["indian"], "Indian"), (["australian", "aussie"], "Australian"), (["irish"], "Irish"), (["american", "us accent"], "American"), (["scottish"], "Scottish"), (["south african"], "South African")] where has(t, words) {
            if let v = pick({ $0.accent == name }) { g.narrator.kind = .phone(id: v.id); title = "Let \(v.name) read it, with \("AIEOU".contains(name.first!) ? "an" : "a") \(name) accent" } else { return .other(.cannot("This iPhone has no \(name) voice yet. You can add voices in the iPhone’s Settings, under Accessibility.")) }
        }
        if has(t, ["calm", "calmer", "softer", "gentler", "quieter", "relaxed", "soothing", "warmer", "slower", "slow", "slow down"]) {
            g.narrator.pace = max(0.7, film.narrator.pace * 0.9)
            if !has(t, ["slower", "slow", "slow down"]) { g.narrator.pitch = max(0.8, film.narrator.pitch * 0.94) }
            title = title ?? (has(t, ["slower", "slow", "slow down"]) ? "Read it more slowly" : "Read it more calmly")
        } else if has(t, ["faster", "quicker", "speed up", "fast", "energetic", "excited", "livelier", "lively", "upbeat", "happier"]) {
            g.narrator.pace = min(1.35, film.narrator.pace * 1.12)
            if has(t, ["energetic", "excited", "livelier", "lively", "upbeat", "happier"]) { g.narrator.pitch = min(1.25, film.narrator.pitch * 1.05) }
            title = title ?? (g.narrator.pitch > film.narrator.pitch ? "Read it with more energy" : "Read it a little faster")
        } else if has(t, ["deeper", "deep", "lower"]) { g.narrator.pitch = max(0.7, film.narrator.pitch * 0.88); title = title ?? "Use a deeper voice" }
        else if has(t, ["higher", "younger"]) { g.narrator.pitch = min(1.4, film.narrator.pitch * 1.12); title = title ?? "Use a higher voice" }
        else if title == nil, has(t, ["different", "another", "other", "change", "new", "replace", "better"]) {
            if let v = pick({ _ in true }) { g.narrator.kind = .phone(id: v.id); title = "Let \(v.name) read it" } else { return .other(.open(.voice, say: "Voice")) }
        }
        guard let title else { return .other(.open(.voice, say: "Voice")) }
        if g.narrator == film.narrator { return .other(.cannot("The voice is already as far that way as it goes.")) }
        again()
        return .did(g, title: title, button: "Change the voice", Set(speaking))
    }

    func music(_ t: String, film: Film) -> Part? {
        guard has(t, ["music", "song", "tune", "soundtrack", "piano", "melody"]) else { return nil }
        var g = film
        let all = Set(film.scenes.map(\.id))
        if has(t, ["no", "remove", "without", "mute", "turn off", "delete", "stop", "take out"]) {
            if film.music == nil { return .other(.cannot("There is no music in this film.")) }
            g.music = nil; return .did(g, title: "Take the music out", button: "Take the music out", all)
        }
        if has(t, ["louder", "up", "stronger", "more"]) || has(t, ["quieter", "softer", "down", "lower", "less", "too loud", "too quiet"]) {
            guard var m = film.music else { return .other(.open(.music, say: "Pick some music first")) }
            let up = has(t, ["louder", "up", "stronger", "more", "too quiet"])
            m.volume = up ? min(1, m.volume + 0.2) : max(0.05, m.volume - 0.2)
            if m == film.music { return .other(.cannot(up ? "The music is already as loud as it goes." : "The music is already very quiet.")) }
            g.music = m; return .did(g, title: up ? "Turn the music up" : "Turn the music down", button: up ? "Turn it up" : "Turn it down", all)
        }
        let mood: Idea.Mood? = has(t, ["sad", "sadder", "quiet", "piano", "emotional", "slow", "slower"]) ? .still : has(t, ["warm", "warmer", "cozy"]) ? .warm : has(t, ["calm", "calmer", "peaceful", "relaxing"]) ? .calm : has(t, ["hopeful", "inspiring", "uplifting"]) ? .hopeful : has(t, ["happy", "happier", "fun", "upbeat", "cheerful", "faster", "lively"]) ? .happy : has(t, ["epic", "big", "bigger", "dramatic", "cinematic", "strong"]) ? .big : nil
        var id: String?
        if case .tune(let x)? = film.music?.source { id = x }
        let tune: Tune? = mood.map(Tunes.fitting) ?? Tunes.all.first { has(t, [$0.name.lowercased()]) } ?? (has(t, ["different", "another", "change", "other", "new", "replace", "add", "some", "with", "put"]) ? Tunes.all[((Tunes.all.firstIndex { $0.id == id } ?? -1) + 1) % Tunes.all.count] : nil)
        guard let tune else { return .other(.open(.music, say: "Music")) }
        if tune.id == id { return .other(.open(.music, say: "“\(tune.name)” is already playing. Pick another one.")) }
        g.music = Music(.tune(tune.id), volume: film.music?.volume ?? 0.6)
        return .did(g, title: "Play “\(tune.name)”", button: "Change the music", all)
    }

    func captions(_ t: String, film: Film) -> Part? {
        guard has(t, ["captions", "caption", "subtitles", "subtitle"]) else { return nil }
        var g = film, title = ""
        let ids = Set(film.scenes.filter { $0.hasWords }.map(\.id))
        if has(t, ["no", "remove", "without", "turn off", "off", "hide", "delete", "take out"]) { g.captions.on = false; title = "Turn the captions off" }
        else {
            if ids.isEmpty { return .other(.cannot("Captions show what the voice says, and nobody speaks in this film yet.")) }
            g.captions.on = true; title = "Turn the captions on"
            if has(t, ["bigger", "larger", "large", "big"]) { g.captions.size = film.captions.size == .small ? .medium : .large; title = "Make the captions bigger" }
            if has(t, ["smaller", "small"]) { g.captions.size = film.captions.size == .large ? .medium : .small; title = "Make the captions smaller" }
            if has(t, ["top", "up"]) { g.captions.place = .top; title = "Put the captions at the top" }
            if has(t, ["bottom", "down", "lower"]) { g.captions.place = .bottom; title = "Put the captions at the bottom" }
            if has(t, ["middle", "center", "centre"]) { g.captions.place = .middle; title = "Put the captions in the middle" }
            if has(t, ["word by word", "highlight", "karaoke", "one word", "each word"]) { g.captions.style = .words; title = "Light up each word" }
            if has(t, ["box", "background", "easier to read"]) { g.captions.style = .box; title = "Put the captions on a box" }
            if has(t, ["plain", "simple"]) { g.captions.style = .plain; title = "Use plain captions" }
        }
        if g == film { return .other(.cannot(film.captions.on ? "The captions are already like that." : "The captions are already off.")) }
        return .did(g, title: title, button: title == "Turn the captions off" ? "Turn them off" : "Change the captions", ids)
    }

    func unknown(_ t: String, film: Film, text: String) -> Answer {
        if has(t, ["save", "download", "export", "share", "send"]) { return .open(.save, say: "Save the film") }
        if has(t, ["order", "reorder", "rearrange"]) { return .open(.order, say: "Change the order") }
        if has(t, ["earlier version", "versions", "history", "yesterday"]) { return .open(.versions, say: "Earlier versions") }
        if has(t, ["better", "nicer", "improve", "fix", "good", "professional", "interesting"]) { return .cannot("What should be different? Try “warmer”, “shorter”, “calmer voice” or “happier music”.") }
        return .cannot("I didn’t understand that. Try something like “make it 30 seconds”, “warmer” or “take out scene 3”.")
    }
}

extension PlanMaker {
    static func lowerFirst2(_ s: String) -> String { s.hasPrefix("“") ? s : s.prefix(1).lowercased() + s.dropFirst() }
}

extension Film {
    /// Cuts a scene in two at a natural place. Gives back the new second half.
    @discardableResult public mutating func split(_ id: Scene.ID, at time: Double? = nil) -> Scene.ID? {
        guard let i = index(id) else { return nil }
        let s = scenes[i], total = Timing.length(of: s, pace: narrator.pace)
        guard total >= Timing.shortest * 2 else { return nil }
        var a = s, b = s
        b.id = UUID(); b.name = s.name + ", part 2"; b.text = nil; b.join = .cut; b.ask = nil
        if s.hasWords {
            let words = CaptionMaker.timings(of: s, pace: narrator.pace)
            guard words.count >= 2 else { return nil }
            let goal = time.map { $0 - Timing.lead } ?? (words.last!.end / 2)
            // The gap nearest the wanted moment, with ends of sentences first.
            let cut = (1..<words.count).min { x, y in
                func cost(_ k: Int) -> Double { abs(words[k].at - goal) - (".!?".contains(words[k - 1].text.last ?? " ") ? 1.5 : words[k - 1].text.hasSuffix(",") ? 0.5 : 0) }
                return cost(x) < cost(y)
            }!
            a.words = words[..<cut].map(\.text).joined(separator: " "); b.words = words[cut...].map(\.text).joined(separator: " ")
            if let sp = s.spoken, sp.timings.count == words.count {
                let at = (words[cut - 1].end + words[cut].at) / 2
                let (p, q) = sp.pieces.cut(at: at)
                a.spoken?.pieces = p; a.spoken?.timings = Array(sp.timings[..<cut])
                b.spoken?.pieces = q; b.spoken?.timings = sp.timings[cut...].map { TimedWord($0.text, at: $0.at - at, length: $0.length) }
            } else { a.spoken = nil; b.spoken = nil }
            a.length = nil; b.length = nil
            if s.picture?.kind == .clip { b.clipStart = s.clipStart + Timing.length(of: a, pace: narrator.pace) * s.speed }
        } else {
            let at = min(max(time ?? total / 2, Timing.shortest), total - Timing.shortest)
            a.length = at; b.length = total - at
            if s.picture?.kind == .clip { b.clipStart = s.clipStart + at * s.speed }
            if let sp = s.spoken { let (p, q) = sp.pieces.cut(at: min(at, sp.length)); a.spoken?.pieces = p; b.spoken?.pieces = q; if q.isEmpty { b.spoken = nil } }
        }
        if s.picture?.kind == .photo { b.move = Move(s.move.kind == .closer ? .away : .closer, amount: s.move.amount) }
        scenes[i] = a; scenes.insert(b, at: i + 1)
        return b.id
    }

    /// Joins a scene with the one after it. The first picture stays.
    public mutating func merge(_ id: Scene.ID) {
        guard let i = index(id), i + 1 < scenes.count else { return }
        let b = scenes.remove(at: i + 1)
        let la = Timing.length(of: scenes[i], pace: narrator.pace), lb = Timing.length(of: b, pace: narrator.pace)
        let both = [scenes[i].words, b.words].filter { !$0.trimmed.isEmpty }.joined(separator: " ")
        if let x = scenes[i].spoken, let y = b.spoken, x.file == y.file {
            scenes[i].spoken?.pieces += y.pieces
            scenes[i].spoken?.timings += y.timings.map { TimedWord($0.text, at: $0.at + x.length, length: $0.length) }
        } else if b.hasWords { scenes[i].spoken = nil }
        scenes[i].words = both
        scenes[i].length = both.isEmpty ? la + lb : nil
        for p in b.pictures where !scenes[i].pictures.contains(where: { $0.id == p.id }) { scenes[i].pictures.insert(p, at: 0) }
        if scenes[i].chosen == nil { scenes[i].chosen = b.chosen }
    }
}

extension [Spoken.Piece] {
    func cut(at t: Double) -> ([Spoken.Piece], [Spoken.Piece]) {
        var a: [Spoken.Piece] = [], b: [Spoken.Piece] = [], from = 0.0
        for p in self {
            if from + p.length <= t + 0.001 { a.append(p) } else if from >= t - 0.001 { b.append(p) }
            else { let k = t - from; a.append(.init(p.start, k)); b.append(.init(p.start + k, p.length - k)) }
            from += p.length
        }
        return (a, b)
    }
}
