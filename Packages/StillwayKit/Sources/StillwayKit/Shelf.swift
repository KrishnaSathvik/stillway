import Foundation

/// Keeps films on the phone. Each film has its own folder: the film itself, its earlier versions, its photos, clips and sounds.
public struct Shelf: Sendable {
    public var root: URL
    public init(root: URL) { self.root = root }

    public func folder(_ film: Film.ID) -> URL { root.appendingPathComponent("Films/\(film.uuidString)", isDirectory: true) }
    public func file(_ name: String, in film: Film.ID) -> URL { folder(film).appendingPathComponent(name) }

    static var coder: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .millisecondsSince1970; return e }
    static var decoder: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .millisecondsSince1970; return d }

    public func save(_ film: Film) throws { try write(film, to: file("film.json", in: film.id)) }
    public func films() -> [Film] {
        let all = (try? FileManager.default.contentsOfDirectory(at: root.appendingPathComponent("Films"), includingPropertiesForKeys: nil)) ?? []
        return all.compactMap { read(Film.self, from: $0.appendingPathComponent("film.json")) }.sorted { $0.changed > $1.changed }
    }
    public func delete(_ film: Film.ID) throws { let f = folder(film); if FileManager.default.fileExists(atPath: f.path) { try FileManager.default.removeItem(at: f) } }

    public func write<T: Encodable>(_ value: T, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.coder.encode(value).write(to: url, options: .atomic)
    }
    public func read<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let d = try? Data(contentsOf: url) else { return nil }
        return try? Self.decoder.decode(T.self, from: d)
    }
    public func save<T: Encodable>(_ value: T, as name: String) throws { try write(value, to: root.appendingPathComponent(name + ".json")) }
    public func load<T: Decodable>(_ type: T.Type, _ name: String) -> T? { read(type, from: root.appendingPathComponent(name + ".json")) }

    /// A copy with its own photos, clips and sounds.
    public func copy(_ film: Film, title: String) throws -> Film {
        var c = film
        c.id = UUID(); c.title = title; c.created = Date(); c.changed = Date(); c.trashed = nil; c.starred = false
        if c.origin == .example { c.origin = .idea }
        let from = folder(film.id), to = folder(c.id)
        try FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: from.path) { try FileManager.default.copyItem(at: from, to: to) }
        try? FileManager.default.removeItem(at: to.appendingPathComponent("versions.json"))
        try save(c)
        return c
    }

    /// Files in a film's folder that no version uses any more.
    public func sweep(_ film: Film, _ past: History) {
        var used: Set<String> = ["film.json", "versions.json"]
        for f in [film] + past.steps.map(\.film) + past.undone.map(\.film) {
            for s in f.scenes { used.formUnion(s.pictures.map(\.file)); if let v = s.spoken { used.insert(v.file) }; if case .file(let n, _)? = s.sound?.kind { used.insert(n) } }
            if case .file(let n, _)? = f.music?.source { used.insert(n) }
        }
        for u in (try? FileManager.default.contentsOfDirectory(at: folder(film.id), includingPropertiesForKeys: nil)) ?? [] where !used.contains(u.lastPathComponent) { try? FileManager.default.removeItem(at: u) }
    }

    public func size(_ url: URL) -> Int64 {
        let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey])
        var n: Int64 = 0
        while let u = e?.nextObject() as? URL { n += Int64((try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
        return n
    }
    public func deleteEverything() throws { for u in try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) { try FileManager.default.removeItem(at: u) } }
}

/// Every version of a film. Undo steps back, and any earlier one can be brought back whole.
public struct History: Codable, Equatable, Sendable {
    public struct Step: Codable, Equatable, Identifiable, Sendable {
        public var id = UUID()
        public var film: Film
        /// What was about to happen when this version was put away.
        public var before: String
        public var date: Date
    }
    public var steps: [Step] = []
    public var undone: [Step] = []
    public init() {}
    public static let most = 60

    public mutating func keep(_ film: Film, before what: String, now: Date = Date()) {
        // Dragging a slider makes one step, not a hundred.
        if let l = steps.last, l.before == what, now.timeIntervalSince(l.date) < 4, undone.isEmpty { steps[steps.count - 1].date = now; return }
        steps.append(Step(film: film, before: what, date: now)); undone = []
        if steps.count > Self.most { steps.removeFirst(steps.count - Self.most) }
    }
    public mutating func undo(_ now: Film) -> (Film, String)? {
        guard let s = steps.popLast() else { return nil }
        undone.append(Step(film: now, before: s.before, date: Date()))
        return (s.film, s.before)
    }
    public mutating func redo(_ now: Film) -> (Film, String)? {
        guard let s = undone.popLast() else { return nil }
        steps.append(Step(film: now, before: s.before, date: Date()))
        return (s.film, s.before)
    }
}

public enum Finder {
    public struct Hit: Equatable, Sendable, Identifiable {
        public var id: String { "\(film.id)-\(scene?.id.uuidString ?? "")" }
        public var film: Film, scene: Scene?
        /// The words around the match.
        public var line: String
    }
    static func plain(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).replacingOccurrences(of: "’", with: "'") }

    /// Films first, then scenes in which every word appears.
    public static func search(_ text: String, films: [Film]) -> [Hit] {
        let keys = plain(text).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !keys.isEmpty else { return [] }
        func fits(_ s: String) -> Bool { let p = plain(s); return keys.allSatisfy { p.contains($0) } }
        let live = films.filter { $0.trashed == nil }
        let names = live.filter { fits($0.title) || fits($0.idea) || fits($0.story) }.map { Hit(film: $0, scene: nil, line: fits($0.title) ? $0.story : $0.idea.trimmed) }
        let scenes = live.flatMap { f in f.scenes.filter { fits($0.name + " " + $0.words + " " + $0.see + " " + ($0.text?.text ?? "")) }.map { Hit(film: f, scene: $0, line: $0.words.isEmpty ? $0.see : $0.words) } }
        return names + scenes
    }
}

/// Things a careful friend would point out before you share it.
public enum Checker {
    public enum Fix: Equatable, Sendable { case scene(Scene.ID), open(Asker.Page), change(Asker.Proposal) }
    public struct Finding: Equatable, Sendable, Identifiable {
        public var id: String { title + (scene?.uuidString ?? "") }
        public var title: String, detail: String, action: String, scene: Scene.ID?, fix: Fix
    }

    public static func look(_ film: Film) -> [Finding] {
        var out: [Finding] = []
        let t = Timing(film)
        for s in film.scenes {
            guard let slot = t[s.id] else { continue }
            if s.picture == nil { out.append(.init(title: "\(s.name) has no picture", detail: "It shows its words on a plain background.", action: "Add a picture", scene: s.id, fix: .scene(s.id))) }
            if s.hasWords, slot.length > 5, Double(s.words.count) / slot.length > 21 { out.append(.init(title: "The voice rushes in \(s.name)", detail: "There are a lot of words for \(Say.length(slot.length)).", action: "Open the scene", scene: s.id, fix: .scene(s.id))) }
            if !s.hasWords, s.picture?.kind == .photo, slot.length > 14 { out.append(.init(title: "\(s.name) is long for one photo", detail: "It stays for \(Say.length(slot.length)) and nobody speaks.", action: "Open the scene", scene: s.id, fix: .scene(s.id))) }
            if let p = s.picture, p.kind == .clip, let c = p.clipLength, (c - s.clipStart) / max(s.speed, 0.1) < slot.length - 0.3 { out.append(.init(title: "The clip in \(s.name) is too short", detail: "It ends \(Say.length(max(1, slot.length - (c - s.clipStart) / max(s.speed, 0.1)))) early and then stands still.", action: "Open the scene", scene: s.id, fix: .scene(s.id))) }
        }
        for (a, b) in zip(film.scenes, film.scenes.dropFirst()) where a.picture != nil && a.picture?.file == b.picture?.file && a.picture?.kind == .photo && !b.name.hasPrefix(a.name) {
            out.append(.init(title: "The same photo twice in a row", detail: "\(a.name) and \(b.name) use one photo.", action: "Change one", scene: b.id, fix: .scene(b.id)))
        }
        if let w = film.wantedLength, abs(t.length - w) > max(5, w * 0.12) { out.append(.init(title: "It’s \(t.length > w ? "longer" : "shorter") than you wanted", detail: "You asked for \(Say.length(w)). It’s \(Say.length(t.length)).", action: "See the scenes", scene: nil, fix: .open(.order))) }
        if film.captions.on == false, film.scenes.contains(where: \.hasWords) {
            var g = film; g.captions.on = true
            out.append(.init(title: "Captions are off", detail: "Many people watch without sound.", action: "Turn them on", scene: nil, fix: .change(.init(title: "Turn the captions on", button: "Turn them on", film: g, scenes: [], notes: []))))
        }
        return out
    }
}

/// A shorter film from a longer one: the parts that carry the story, in their own order.
public enum Shortener {
    public static func cut(_ film: Film, to goal: Double, shape: Shape? = nil) -> Film {
        let t = Timing(film), n = film.scenes.count
        func worth(_ i: Int) -> Double {
            let s = film.scenes[i]; var w = 1.0
            if i == 0 { w += 1.4 }; if i == n - 1 { w += 1.6 }
            // Turning points sit about two thirds in.
            w += 0.8 * max(0, 1 - abs(Double(i) / Double(max(n - 1, 1)) - 0.68) * 3)
            if s.hasWords { w += 0.5 }; if s.picture != nil { w += 0.6 }; if s.locked { w += 2 }; if s.picture?.kind == .clip { w += 0.3 }
            return w / max(2, t.slots[i].length).squareRoot()
        }
        var keep: Set<Int> = [], used = 0.0
        for i in (0..<n).sorted(by: { worth($0) > worth($1) }) {
            let l = film.scenes[i].hasWords ? t.slots[i].length : min(t.slots[i].length, max(2, goal / 6))
            if used + l <= goal + 0.5 || keep.isEmpty { keep.insert(i); used += l }
        }
        var f = film
        f.id = UUID(); f.created = Date(); f.changed = Date(); f.origin = .short; f.cutFrom = film.id; f.starred = false
        f.title = film.title + (goal < 58 ? ", short" : ", shorter")
        f.scenes = keep.sorted().map { film.scenes[$0] }
        for i in f.scenes.indices where !f.scenes[i].hasWords { f.scenes[i].length = min(Timing.length(of: f.scenes[i]), max(2, goal / 6)) }
        if var o = f.opening { o.overPicture = true; f.opening = o }
        if f.closing?.overPicture == false { f.closing = nil }
        if let shape { f.shape = shape }
        f.wantedLength = goal
        PlanMaker.fit(&f, to: goal)
        return f
    }
}
