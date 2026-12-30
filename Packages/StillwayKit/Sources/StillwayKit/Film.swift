import Foundation

/// A film: what it's about, its scenes, its voice, music and look. Everything needed to play it or save it again.
public struct Film: Codable, Identifiable, Equatable, Sendable, Hashable {
    public var id = UUID()
    public var title: String
    /// What the person typed, said or brought. Never changed by Stillway.
    public var idea: String
    /// The story in a few sentences.
    public var story: String
    public var origin: Origin
    public var created = Date()
    public var changed = Date()
    public var shape: Shape = .wide
    /// The length the person asked for, in seconds. Nil means as long as it needs to be.
    public var wantedLength: Double?
    public var scenes: [Scene]
    public var narrator = Narrator()
    public var music: Music?
    public var captions = Captions()
    public var look: Look = .natural
    public var lookAmount: Double = 1
    public var opening: TitleCard?
    public var closing: TitleCard?
    public var join: Join = .blend
    /// The words are the person's own and must stay exactly as written.
    public var keepsWords = false
    /// The most this film may cost, in dollars. Nil means the limits in Settings decide.
    public var limit: Double?
    public var stage: Stage = .plan
    public var series: UUID?
    public var episode: Int?
    public var starred = false
    public var trashed: Date?
    /// How to say a word: "Priya" → "Pree-ya".
    public var sayings: [Saying] = []
    /// The moment used as the cover, in seconds.
    public var coverAt: Double?
    /// How made pictures look: "Watercolor". Nil means like real photos.
    public var style: String?
    /// The film this one was cut from.
    public var cutFrom: UUID?
    /// The person has told or read the story, or chose to go on without words.
    public var told: Bool?
    /// The person chose to show words where there's no photo.
    public var wordsOnly: Bool?

    public init(title: String, idea: String = "", story: String = "", origin: Origin, scenes: [Scene] = []) {
        self.title = title; self.idea = idea; self.story = story; self.origin = origin; self.scenes = scenes
    }

    public enum Origin: String, Codable, Sendable { case idea, script, photos, voice, clips, example, short }
    public enum Stage: String, Codable, Sendable { case plan, made }

    public var isExample: Bool { origin == .example }
    /// Scenes that still have no picture.
    public var emptyScenes: [Scene] { scenes.filter { $0.picture == nil } }
    public func index(_ id: Scene.ID) -> Int? { scenes.firstIndex { $0.id == id } }
    public subscript(_ id: Scene.ID) -> Scene? {
        get { scenes.first { $0.id == id } }
        set { if let i = index(id) { if let newValue { scenes[i] = newValue } else { scenes.remove(at: i) } } }
    }
}

/// What there is to do for a film, in the order that suits how it began.
public enum Step: String, CaseIterable, Sendable, Identifiable {
    case story, photos, film
    public var id: Self { self }
    public var name: String { switch self { case .story: "Story"; case .photos: "Photos"; case .film: "Film" } }
}
extension Film {
    public var steps: [Step] { origin == .photos || origin == .clips ? [.photos, .story, .film] : [.story, .photos, .film] }
    public func isDone(_ s: Step) -> Bool {
        switch s {
        case .story: keepsWords || told == true || stage == .made
        case .photos: unfilled.isEmpty || wordsOnly == true && speaks || stage == .made
        case .film: stage == .made
        }
    }
    /// The one thing to do now.
    public var next: Step { steps.first { !isDone($0) } ?? .film }
    /// Scenes without a photo that nobody was asked to make either.
    public var unfilled: [Scene] { scenes.filter { $0.picture == nil && $0.wanted?.picture != true } }
    public var hasWords: Bool { scenes.contains(where: \.hasWords) }
    /// Somebody can be heard: a voice reads the words, or it's a recording.
    public var speaks: Bool { narrator.kind != .silent && scenes.contains { $0.hasWords || $0.spoken != nil } }

    /// Puts words in a scene. The first words in a film without a voice bring one along, so they're heard.
    public mutating func say(_ words: String, in id: Scene.ID) {
        guard let i = index(id), scenes[i].words != words else { return }
        if narrator.kind == .silent, !hasWords, !words.trimmed.isEmpty { narrator.kind = .phone(id: nil) }
        // A film without a name is called after the first thing said in it.
        if title == "New film", !words.trimmed.isEmpty { title = PlanMaker.name(from: words, most: 5) }
        scenes[i].words = words
        if scenes[i].spoken?.made != "own" || words.isEmpty { scenes[i].spoken = nil }
    }
    /// Too few photos for every scene: they take turns, never the same one twice in a row, and closer the second time.
    public mutating func reusePhotos() {
        let have = scenes.compactMap(\.picture); guard !have.isEmpty else { return }
        var k = 0
        for i in scenes.indices where scenes[i].picture == nil && scenes[i].wanted?.picture != true {
            let near = [i > 0 ? scenes[i - 1].picture?.file : nil, i + 1 < scenes.count ? scenes[i + 1].picture?.file : nil]
            let next = (0..<have.count).map { have[(k + $0) % have.count] }
            let p = next.first { !near.contains($0.file) } ?? next.first { $0.file != near[0] } ?? next[0]
            k = (have.firstIndex(of: p) ?? k) + 1
            let move = scenes[i].move; scenes[i].use(p)
            if p.kind == .photo { scenes[i].move = move; scenes[i].frame.zoom = 1.35 }
        }
    }
    /// "Photo 2 of 5", for a photo or video nobody named. Scenes with a name of their own have none.
    public func place(of id: Scene.ID) -> String? {
        guard let i = index(id) else { return nil }
        let parts = scenes[i].name.split(separator: " ")
        guard parts.count == 2, parts[0] == "Photo" || parts[0] == "Video", Int(parts[1]) != nil else { return nil }
        let kinds = Set(scenes.compactMap(\.picture?.kind)), what = kinds == [.photo] ? "Photo" : kinds == [.clip] ? "Video" : "Scene"
        return "\(what) \(i + 1) of \(scenes.count)"
    }
    /// Goes on with words alone. A scene with neither words nor a photo would be a black gap, so it goes. Says how many went.
    public mutating func useWordsOnly() -> Int {
        guard speaks else { return 0 }
        let n = scenes.count; wordsOnly = true
        scenes.removeAll { $0.picture == nil && $0.wanted?.picture != true && !$0.hasWords && $0.spoken == nil && $0.text == nil }
        return n - scenes.count
    }
}

public struct Saying: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id = UUID()
    public var word: String
    public var sound: String
    public init(word: String, sound: String) { self.word = word; self.sound = sound }
}

/// One scene: what we see, what we hear, how long.
public struct Scene: Codable, Identifiable, Equatable, Sendable, Hashable {
    public var id = UUID()
    public var name: String
    /// What the voice says.
    public var words: String
    /// What the picture should show, in plain words.
    public var see: String
    /// A question that helps the person find their own words.
    public var ask: String?
    public var pictures: [Picture] = []
    public var chosen: Picture.ID?
    /// Set by hand. Nil means the voice decides.
    public var length: Double?
    /// Extra time after the voice stops.
    public var breath: Double = 0.7
    public var move: Move = .init()
    public var frame = Frame()
    public var look: Look?
    public var join: Join?
    public var text: ScreenText?
    public var sound: Sound?
    public var locked = false
    public var keepsClipSound = false
    /// The voice without its long pauses.
    public var tight = false
    public var speed: Double = 1
    public var clipStart: Double = 0
    public var spoken: Spoken?
    public var people: [UUID] = []
    public var place: UUID?
    /// Something a connected service should make for this scene. Nil means the person brings the picture.
    public var wanted: Wanted?

    public init(name: String, words: String = "", see: String = "", ask: String? = nil, length: Double? = nil) {
        self.name = name; self.words = words; self.see = see; self.ask = ask; self.length = length
    }

    public var picture: Picture? { pictures.first { $0.id == chosen } ?? pictures.last }
    public var hasWords: Bool { !words.trimmed.isEmpty }

    /// Puts a picture in and shows it. Earlier ones stay, so you can go back.
    public mutating func use(_ picture: Picture) {
        if !pictures.contains(where: { $0.id == picture.id }) { pictures.append(picture) }
        chosen = picture.id
        clipStart = 0; speed = 1; frame = Frame()
        keepsClipSound = picture.kind == .clip && !hasWords
        if picture.kind == .clip { move = Move(.still) }
    }
}

/// What a service should make for a scene.
public struct Wanted: Codable, Equatable, Sendable, Hashable {
    /// A new picture. Without it, the scene's own photo is used.
    public var picture: Bool
    /// Moving for a few seconds instead of standing still.
    public var moving: Bool
    /// In the person's words. Empty means the scene's own description.
    public var ask: String
    /// The picture is made and only needs to move, or nothing is left to do.
    public var from: ServiceID
    public init(picture: Bool = true, moving: Bool = false, ask: String = "", from: ServiceID = .fal) { self.picture = picture; self.moving = moving; self.ask = ask; self.from = from }
}

/// A photo or a clip in a scene.
public struct Picture: Codable, Identifiable, Equatable, Sendable, Hashable {
    public enum Kind: String, Codable, Sendable { case photo, clip }
    public enum Source: Codable, Equatable, Sendable, Hashable { case own, example, made(by: ServiceID, cost: Double) }
    public var id = UUID()
    public var kind: Kind
    /// File name in the film's own folder.
    public var file: String
    public var source: Source
    /// Width divided by height.
    public var ratio: Double
    /// How long the clip is.
    public var clipLength: Double?
    public var taken: Date?
    /// Where the important part is, from 0 to 1. Faces, mostly.
    public var focus: Point?

    public init(kind: Kind, file: String, source: Source = .own, ratio: Double = 1.5, clipLength: Double? = nil, taken: Date? = nil, focus: Point? = nil) {
        self.kind = kind; self.file = file; self.source = source; self.ratio = ratio; self.clipLength = clipLength; self.taken = taken; self.focus = focus
    }
}

public struct Point: Codable, Equatable, Sendable, Hashable {
    public var x: Double, y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    public static let middle = Point(0.5, 0.5)
}

/// The words as sound: the voice for one scene.
public struct Spoken: Codable, Equatable, Sendable, Hashable {
    /// A stretch of the sound file. Cutting a pause out leaves two.
    public struct Piece: Codable, Equatable, Sendable, Hashable {
        public var start: Double, length: Double
        public init(_ start: Double, _ length: Double) { self.start = start; self.length = length }
        public var end: Double { start + length }
    }
    public var file: String
    /// Which parts of the file are heard, in order. A long recording is shared by several scenes.
    public var pieces: [Piece]
    public var length: Double { pieces.reduce(0) { $0 + $1.length } }
    /// When each word is said, from the start of the scene's own voice.
    public var timings: [TimedWord]
    /// What was said and by whom, so that it is only made again when that changes.
    public var made: String
    public init(file: String, start: Double = 0, length: Double, timings: [TimedWord] = [], made: String = "") {
        self.file = file; pieces = [Piece(start, length)]; self.timings = timings; self.made = made
    }

    /// The same voice without its long silences. `quiet` lists silent stretches, counted from the start of this voice.
    public func tightened(quiet: [Piece], keep: Double = 0.18) -> Spoken {
        var cuts: [Piece] = quiet.filter { $0.length > keep + 0.12 }.map { q in
            let first = q.start <= 0.02, last = q.end >= length - 0.02
            return first ? Piece(0, q.length - keep / 2) : last ? Piece(q.start + keep / 2, q.length - keep / 2) : Piece(q.start + keep / 2, q.length - keep)
        }.sorted { $0.start < $1.start }
        guard !cuts.isEmpty else { return self }
        var out = self
        out.pieces = []
        var t = 0.0
        for p in pieces {
            var from = t
            while let c = cuts.first, c.start < t + p.length {
                if c.start > from { out.pieces.append(Piece(p.start + from - t, c.start - from)) }
                from = max(from, min(c.end, t + p.length))
                if c.end > t + p.length { cuts[0] = Piece(t + p.length, c.end - t - p.length); break }
                cuts.removeFirst()
            }
            if from < t + p.length { out.pieces.append(Piece(p.start + from - t, t + p.length - from)) }
            t += p.length
        }
        let gone = quiet.filter { $0.length > keep + 0.12 }
        out.timings = timings.map { w in
            var w = w
            w.at -= gone.filter { $0.start < w.at + 0.01 }.reduce(0) { $0 + $1.length - ($1.start <= 0.02 ? keep / 2 : keep) }
            w.at = max(0, w.at)
            return w
        }
        return out
    }
}

public struct TimedWord: Codable, Equatable, Sendable, Hashable {
    public var text: String, at: Double, length: Double
    public init(_ text: String, at: Double, length: Double) { self.text = text; self.at = at; self.length = length }
    public var end: Double { at + length }
}

public enum Shape: String, Codable, CaseIterable, Sendable, Identifiable {
    case wide, tall, square, portrait
    public var id: String { rawValue }
    public var name: String { switch self { case .wide: "Wide"; case .tall: "Tall"; case .square: "Square"; case .portrait: "Portrait" } }
    public var good: String { switch self { case .wide: "TV, YouTube"; case .tall: "Phones, Reels, TikTok"; case .square: "Feeds"; case .portrait: "Instagram posts" } }
    public var ratio: Double { switch self { case .wide: 16 / 9; case .tall: 9 / 16; case .square: 1; case .portrait: 4 / 5 } }
}

/// How the picture moves.
public struct Move: Codable, Equatable, Sendable, Hashable {
    public enum Kind: String, Codable, CaseIterable, Sendable, Identifiable {
        case still, closer, away, left, right, up, down
        public var id: String { rawValue }
        public var name: String {
            switch self {
            case .still: "Stay still"; case .closer: "Move closer"; case .away: "Move away"
            case .left: "Drift left"; case .right: "Drift right"; case .up: "Drift up"; case .down: "Drift down"
            }
        }
    }
    public var kind: Kind
    /// 0 is barely there, 1 is a lot.
    public var amount: Double
    public init(_ kind: Kind = .closer, amount: Double = 0.4) { self.kind = kind; self.amount = amount }
}

/// Which part of the picture shows.
public struct Frame: Codable, Equatable, Sendable, Hashable {
    public var zoom: Double
    /// Nil means Stillway keeps faces in view.
    public var at: Point?
    /// The whole picture with soft edges around it, for photos that don't fit the film's shape.
    public var whole: Bool
    public var flipped: Bool
    public init(zoom: Double = 1, at: Point? = nil, whole: Bool = false, flipped: Bool = false) { self.zoom = zoom; self.at = at; self.whole = whole; self.flipped = flipped }
}

public enum Look: String, Codable, CaseIterable, Sendable, Identifiable {
    case natural, warm, cool, bright, dim, soft, rich, faded, old, blackWhite
    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .natural: "Natural"; case .warm: "Warm"; case .cool: "Cool"; case .bright: "Bright"; case .dim: "Dim"
        case .soft: "Soft"; case .rich: "Rich"; case .faded: "Faded"; case .old: "Old film"; case .blackWhite: "Black and white"
        }
    }
}

/// How one scene becomes the next.
public enum Join: String, Codable, CaseIterable, Sendable, Identifiable {
    case cut, blend, dark, light, slide
    public var id: String { rawValue }
    public var name: String { switch self { case .cut: "Switch at once"; case .blend: "Melt together"; case .dark: "Through black"; case .light: "Through white"; case .slide: "Slide" } }
    public var length: Double { switch self { case .cut: 0; case .blend: 0.7; case .dark, .light: 0.8; case .slide: 0.5 } }
}

public struct ScreenText: Codable, Equatable, Sendable, Hashable {
    public enum Place: String, Codable, CaseIterable, Sendable, Identifiable { case top, middle, bottom; public var id: String { rawValue }; public var name: String { rawValue.capitalized } }
    public enum Size: String, Codable, CaseIterable, Sendable, Identifiable { case small, medium, large; public var id: String { rawValue }; public var name: String { rawValue.capitalized } }
    public var text: String
    public var place: Place
    public var size: Size
    public init(_ text: String, place: Place = .middle, size: Size = .medium) { self.text = text; self.place = place; self.size = size }
}

public struct TitleCard: Codable, Equatable, Sendable, Hashable {
    public var text: String
    public var second: String
    /// On its own, or over the first or last scene.
    public var overPicture: Bool
    public var length: Double
    public init(_ text: String, second: String = "", overPicture: Bool = true, length: Double = 3) { self.text = text; self.second = second; self.overPicture = overPicture; self.length = length }
}

public struct Captions: Codable, Equatable, Sendable, Hashable {
    public enum Style: String, Codable, CaseIterable, Sendable, Identifiable {
        case plain, box, words
        public var id: String { rawValue }
        public var name: String { switch self { case .plain: "Plain"; case .box: "On a box"; case .words: "Word by word" } }
    }
    public var on: Bool
    public var style: Style
    public var place: ScreenText.Place
    public var size: ScreenText.Size
    public init(on: Bool = true, style: Style = .plain, place: ScreenText.Place = .bottom, size: ScreenText.Size = .medium) { self.on = on; self.style = style; self.place = place; self.size = size }
}

public struct Narrator: Codable, Equatable, Sendable, Hashable {
    public enum Kind: Codable, Equatable, Sendable, Hashable {
        /// One of the iPhone's voices. Nil picks the best one there is.
        case phone(id: String?)
        /// The person reads it.
        case own
        case service(ServiceID, voice: String, name: String)
        case silent
    }
    public var kind: Kind
    /// 1 is normal.
    public var pace: Double
    /// 1 is normal.
    public var pitch: Double
    public init(_ kind: Kind = .phone(id: nil), pace: Double = 1, pitch: Double = 1) { self.kind = kind; self.pace = pace; self.pitch = pitch }
}

public struct Music: Codable, Equatable, Sendable, Hashable {
    public enum Source: Codable, Equatable, Sendable, Hashable { case tune(String), file(String, name: String) }
    public var source: Source
    /// 0 to 1.
    public var volume: Double
    /// Steps back while someone speaks.
    public var stepsBack: Bool
    /// Where in the piece it starts.
    public var from: Double
    public init(_ source: Source, volume: Double = 0.6, stepsBack: Bool = true, from: Double = 0) { self.source = source; self.volume = volume; self.stepsBack = stepsBack; self.from = from }
}

/// The sound of a place, under one scene.
public struct Sound: Codable, Equatable, Sendable, Hashable {
    public enum Kind: Codable, Equatable, Sendable, Hashable { case place(String), file(String, name: String) }
    public var kind: Kind
    public var volume: Double
    public init(_ kind: Kind, volume: Double = 0.5) { self.kind = kind; self.volume = volume }
}

public struct Series: Codable, Identifiable, Equatable, Sendable, Hashable {
    public var id = UUID()
    public var name: String
    /// What stays the same from one episode to the next.
    public var about: String
    public var created = Date()
    public init(name: String, about: String = "") { self.name = name; self.about = about }
}

public struct Person: Codable, Identifiable, Equatable, Sendable, Hashable {
    public var id = UUID()
    public var name: String
    public var about: String
    public var photos: [String] = []
    /// The voice that speaks for them.
    public var voice: Narrator?
    public var created = Date()
    public init(name: String, about: String = "") { self.name = name; self.about = about }
}

public struct Place: Codable, Identifiable, Equatable, Sendable, Hashable {
    public var id = UUID()
    public var name: String
    public var about: String
    public var photos: [String] = []
    public var created = Date()
    public init(name: String, about: String = "") { self.name = name; self.about = about }
}

public enum ServiceID: String, Codable, CaseIterable, Sendable, Identifiable {
    case fal, openAI, elevenLabs
    public var id: String { rawValue }
    public var name: String { switch self { case .fal: "fal.ai"; case .openAI: "OpenAI"; case .elevenLabs: "ElevenLabs" } }
}

extension String {
    public var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
