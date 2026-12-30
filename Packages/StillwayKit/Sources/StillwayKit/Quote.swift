import Foundation

/// What still has to be bought for a film, line by line. Shown before anything is made.
public struct Quote: Equatable, Sendable {
    public struct Line: Equatable, Sendable, Identifiable {
        public var id: String { "\(scene)-\(good.rawValue)" }
        public var scene: Scene.ID, name: String, good: Good, service: ServiceID, price: Double
    }
    public var lines: [Line]
    public var total: Double { (lines.reduce(0) { $0 + $1.price } * 1000).rounded() / 1000 }
    public var isFree: Bool { lines.isEmpty }
    public func price(of scene: Scene.ID) -> Double { lines.filter { $0.scene == scene }.reduce(0) { $0 + $1.price } }
    public func sum(_ good: Good) -> Double { lines.filter { $0.good == good }.reduce(0) { $0 + $1.price } }
    public var services: [ServiceID] { ServiceID.allCases.filter { s in lines.contains { $0.service == s } } }

    /// `like` says whether a scene has photos the new picture should resemble.
    public init(_ film: Film, book: PriceBook = .current, like: (Scene) -> Bool = { _ in false }) {
        lines = []
        for s in film.scenes {
            if let w = s.wanted {
                if w.picture, let p = book.price(.picture, from: w.from, like: like(s)) { lines.append(.init(scene: s.id, name: s.name, good: .picture, service: w.from, price: p)) }
                if w.moving, w.picture || s.picture != nil, let p = book.price(.moving, from: .fal, amount: Double(Self.seconds(s, film))) { lines.append(.init(scene: s.id, name: s.name, good: .moving, service: .fal, price: p)) }
            }
            if case .service(let id, let voice, _) = film.narrator.kind, s.hasWords, s.spoken?.made != Self.voiceKey(s.words, id, voice), let p = book.price(.voice, from: id, amount: Double(s.words.count)) { lines.append(.init(scene: s.id, name: s.name, good: .voice, service: id, price: p)) }
        }
    }
    /// Moving pictures come in whole seconds, 3 to 15.
    public static func seconds(_ s: Scene, _ film: Film) -> Int { min(15, max(3, Int(Timing.length(of: s, pace: film.narrator.pace).rounded(.up)))) }
    public static func voiceKey(_ words: String, _ s: ServiceID, _ voice: String) -> String { "\(s.rawValue)|\(voice)|\(words)" }
}

/// Turns a scene into a clear description for a picture service.
public enum Describer {
    public static let styles: [(name: String, words: String)] = [
        ("Like a photo", ""), ("Documentary", "documentary photograph, available light"), ("Old snapshot", "faded family snapshot from the 1990s, soft flash"), ("Black and white", "black and white photograph, fine grain"),
        ("Watercolor", "watercolor painting on rough paper"), ("Oil painting", "oil painting with visible brush strokes"), ("Pencil", "pencil drawing on paper"), ("Ink", "ink drawing, few lines"), ("Picture book", "children's picture book illustration, gouache"),
        ("Comic", "comic book panel, clean ink lines, flat color"), ("Drawn by hand", "hand-drawn 2D animation still"), ("Japanese animation", "Japanese animated film still, painted background"), ("3D animation", "3D animated film still, soft light"),
        ("Clay", "stop-motion clay figures on a small set"), ("Paper", "cut paper collage, layered, soft shadows"), ("Pixels", "pixel art scene"), ("Shadows", "black silhouettes against a glowing sky"),
    ]
    public static func picture(_ s: Scene, _ film: Film, people: [Person] = [], places: [Place] = []) -> String {
        let ask = s.wanted?.ask.trimmed ?? ""
        var parts = [ask.isEmpty ? (s.see.trimmed.isEmpty ? s.name : s.see.trimmed) : ask]
        let who = people.filter { s.people.contains($0.id) }
        for p in who { parts.append("\(p.name): \(p.about.trimmed.isEmpty ? "as in the reference photos" : p.about.trimmed)") }
        if let p = places.first(where: { $0.id == s.place }), !p.about.trimmed.isEmpty { parts.append("Place: \(p.name), \(p.about.trimmed)") }
        if !film.story.trimmed.isEmpty { parts.append("It is one moment in this story: \(film.story.trimmed)") }
        if let l = [Look.warm: "warm light", .cool: "cool light", .bright: "bright and airy", .dim: "low, dark light", .soft: "soft light", .blackWhite: "black and white"][s.look ?? film.look] { parts.append(l) }
        let style = styles.first { $0.name == film.style }?.words ?? ""
        parts.append(style.isEmpty ? "natural photograph, real light, real skin and fabric" : style)
        parts.append("No text, no logos, no borders")
        return parts.map { $0.hasSuffix(".") ? String($0.dropLast()) : $0 }.joined(separator: ". ") + "."
    }
    public static func moving(_ s: Scene) -> String {
        let ask = s.wanted?.ask.trimmed ?? ""
        let camera = switch s.move.kind { case .still: "The camera stays still"; case .closer: "The camera moves slowly closer"; case .away: "The camera moves slowly back"; case .left: "The camera drifts slowly left"; case .right: "The camera drifts slowly right"; case .up: "The camera drifts slowly up"; case .down: "The camera drifts slowly down" }
        return [ask.isEmpty ? (s.see.trimmed.isEmpty ? s.name : s.see.trimmed) : ask, "Small, natural movement", camera, "Nothing new appears"].joined(separator: ". ") + "."
    }
}
