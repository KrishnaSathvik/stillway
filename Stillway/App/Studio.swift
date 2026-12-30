import Security
import StillwayKit
import SwiftUI

enum Route: Hashable {
    case idea, script, photos, voice, clips
    case plan(Film.ID), answer(Film.ID, Int), order(Film.ID), making(Film.ID)
    case film(Film.ID), scene(Film.ID, Scene.ID), versions(Film.ID), check(Film.ID), narrator(Film.ID), record(Film.ID, Scene.ID?), words(Film.ID), music(Film.ID), captions(Film.ID), colors(Film.ID), titles(Film.ID)
    case save(Film.ID), cut(Film.ID, Double?), post(Film.ID)
    case films, search, series(UUID), people, person(UUID), place(UUID), trash
    case settings, spending, services, service(ServiceID), privacy, about, copyVoice
}

struct Prefs: Codable, Equatable {
    var welcomed = false
    var hints: Set<String> = []
    var quality: FilmMaker.Quality = .good
    /// Which services may get words or photos, and since when.
    var words: [String: Date] = [:]
    var photos: [String: Date] = [:]
    /// Ask again before each purchase over this many dollars.
    var askOver: Double = 0
    var copiedVoice: String?
    var dark: Int = 0 // 0 like the phone, 1 light, 2 dark
    var examplePut = false
}

/// The whole app's memory: films, people, places, money and where you are.
@MainActor @Observable final class Studio {
    let shelf: Shelf
    let keys: Keys
    private(set) var films: [Film] = []
    var series: [Series] = [] { didSet { keep(series, "series") } }
    var people: [Person] = [] { didSet { keep(people, "people") } }
    var places: [Place] = [] { didSet { keep(places, "places") } }
    var wallet = Wallet() { didSet { keep(wallet, "wallet") } }
    var book = PriceBook.current { didSet { keep(book, "prices") } }
    var prefs = Prefs() { didSet { keep(prefs, "prefs") } }
    var path: [Route] = []
    var note: Note?
    var online = true
    /// "Choose photos" on Home opens the picker right away. The page behind it explains.
    @ObservationIgnored var pickAtOnce = false
    private(set) var pasts: [Film.ID: History] = [:]
    private(set) var makings: [Film.ID: Making] = [:]
    @ObservationIgnored var services: Services
    @ObservationIgnored private var loading = true
    @ObservationIgnored private var saves: [Film.ID: Task<Void, Never>] = [:]

    struct Note: Equatable, Identifiable { var id = UUID(); var text: String; var action: String?; var film: Film.ID?; static func == (a: Note, b: Note) -> Bool { a.id == b.id } }

    init(root: URL, keys: Keys? = nil, services: Services = Services()) {
        shelf = Shelf(root: root); self.keys = keys ?? Keys(); self.services = services
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        prefs = shelf.load(Prefs.self, "prefs") ?? Prefs()
        films = shelf.films()
        series = shelf.load([Series].self, "series") ?? []; people = shelf.load([Person].self, "people") ?? []; places = shelf.load([Place].self, "places") ?? []
        wallet = shelf.load(Wallet.self, "wallet") ?? Wallet(); book = shelf.load(PriceBook.self, "prices") ?? .current
        loading = false
        // Money set aside for something that never finished goes back.
        for s in wallet.spends where s.state == .held { wallet.release(s.id) }
        if !prefs.examplePut { putExample() }
        let old = Date().addingTimeInterval(-30 * 86400)
        for f in films where (f.trashed ?? .distantFuture) < old { erase(f.id) }
    }
    static var home: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Stillway", isDirectory: true) }
    private func keep<T: Encodable>(_ v: T, _ name: String) { if !loading { try? shelf.save(v, as: name) } }

    // MARK: Films

    subscript(_ id: Film.ID) -> Film? { films.first { $0.id == id } }
    var live: [Film] { films.filter { $0.trashed == nil }.sorted { $0.changed > $1.changed } }
    var trashed: [Film] { films.filter { $0.trashed != nil }.sorted { $0.trashed! > $1.trashed! } }

    /// Changes a film without a step to undo: a voice that was just made, a photo that was just found.
    func put(_ film: Film, touch: Bool = false) {
        var f = film; if touch { f.changed = Date() }
        if let i = films.firstIndex(where: { $0.id == f.id }) { if films[i] == f { return }; films[i] = f } else { films.append(f) }
        saves[f.id]?.cancel()
        saves[f.id] = Task { [shelf] in try? await Task.sleep(for: .milliseconds(250)); if !Task.isCancelled { try? shelf.save(f) } }
    }
    func flush() { for t in saves.values { t.cancel() }; saves = [:]; for f in films { try? shelf.save(f) }; for (id, h) in pasts { try? shelf.write(h, to: shelf.file("versions.json", in: id)) } }

    /// Changes a film and remembers how it was. "Make it warmer" is what Undo will name.
    func change(_ id: Film.ID, _ what: String, _ f: (inout Film) -> Void) {
        guard let old = self[id] else { return }
        var new = old; f(&new)
        guard new != old else { return }
        var h = past(id); h.keep(old, before: what); pasts[id] = h
        try? shelf.write(h, to: shelf.file("versions.json", in: id))
        put(new, touch: true)
    }
    func past(_ id: Film.ID) -> History { pasts[id] ?? shelf.read(History.self, from: shelf.file("versions.json", in: id)) ?? History() }
    @discardableResult func undo(_ id: Film.ID) -> String? { step(id) { $0.undo($1) } }
    @discardableResult func redo(_ id: Film.ID) -> String? { step(id) { $0.redo($1) } }
    private func step(_ id: Film.ID, _ go: (inout History, Film) -> (Film, String)?) -> String? {
        guard let now = self[id] else { return nil }
        var h = past(id); guard let (f, what) = go(&h, now) else { return nil }
        pasts[id] = h; try? shelf.write(h, to: shelf.file("versions.json", in: id)); put(f, touch: true)
        return what
    }

    func putExample() {
        var f = Example.film()
        if let u = Bundle.main.url(forResource: "voice", withExtension: "json"), let d = try? Data(contentsOf: u), let v = try? JSONDecoder().decode([String: ExampleVoice].self, from: d) {
            for i in f.scenes.indices { let n = String(format: "voice-%02d.m4a", i + 1); if let x = v[n] { f.scenes[i].spoken = Spoken(file: n, length: x.length, timings: x.words, made: Speaker.key(f.scenes[i].words, f.narrator, [])) } }
        }
        films.removeAll { $0.id == f.id }; put(f); try? shelf.save(f); pasts[f.id] = nil; try? FileManager.default.removeItem(at: shelf.file("versions.json", in: f.id))
        for p in Example.people where !people.contains(where: { $0.id == p.id }) { people.append(p) }
        for p in Example.places where !places.contains(where: { $0.id == p.id }) { places.append(p) }
        prefs.examplePut = true
    }
    struct ExampleVoice: Codable { var length: Double; var words: [TimedWord] }

    func add(_ film: Film) { put(film, touch: true); try? shelf.save(film) }
    func trash(_ id: Film.ID) {
        guard var f = self[id] else { return }
        makings[id]?.stop(); f.trashed = Date(); put(f)
        note = Note(text: "“\(f.title)” is in the trash.", action: "Put back", film: id)
    }
    func putBack(_ id: Film.ID) { guard var f = self[id] else { return }; f.trashed = nil; put(f) }
    func erase(_ id: Film.ID) { saves[id]?.cancel(); saves[id] = nil; films.removeAll { $0.id == id }; pasts[id] = nil; makings[id] = nil; try? shelf.delete(id) }
    func copy(_ id: Film.ID) -> Film.ID? {
        flush(); guard let f = self[id], let c = try? shelf.copy(f, title: f.title + ", copy") else { return nil }
        films.append(c); return c.id
    }
    func eraseEverything() {
        for m in makings.values { m.stop() }; makings = [:]; for t in saves.values { t.cancel() }; saves = [:]
        for s in ServiceID.allCases { keys[s] = nil }
        loading = true; films = []; pasts = [:]; series = []; people = []; places = []; wallet = Wallet(); book = .current; prefs = Prefs(); path = []; note = nil; loading = false
        try? shelf.deleteEverything(); Task { await Thumbs.shared.forget() }
        putExample()
    }

    // MARK: Making

    func making(_ id: Film.ID) -> Making { if let m = makings[id] { return m }; let m = Making(id, self); makings[id] = m; return m }
    var connected: [ServiceID] { ServiceID.allCases.filter { keys[$0] != nil } }
    /// The service that makes pictures, when there is one.
    var painter: ServiceID? { keys[.fal] != nil ? .fal : keys[.openAI] != nil ? .openAI : nil }
    func quote(_ f: Film) -> Quote { Quote(f, book: book) { s in !self.likeness(s).isEmpty } }
    func likeness(_ s: Scene) -> [URL] {
        (people.filter { s.people.contains($0.id) }.flatMap { $0.photos.prefix(2) } + places.filter { $0.id == s.place }.flatMap { $0.photos.prefix(1) }).map { shelf.root.appendingPathComponent("Cards/\($0)") }
    }
    func asker(_ current: Scene.ID?) -> Asker { Asker(voices: PhoneVoices.all(), people: people, places: places, current: current) }

    // MARK: Going places

    func go(_ r: Route) { path.append(r) }
    /// A finished film opens as a film, an unfinished one where it was left.
    func open(_ f: Film) { go(f.stage == .made ? .film(f.id) : .plan(f.id)) }
    /// Leaves everything behind that led here: the way back is Home.
    func only(_ r: Route) { path = [r] }
    func hint(_ h: String) -> Bool { !prefs.hints.contains(h) }
}

/// Keys live in the iPhone's Keychain and never leave it, except to the service they belong to.
@MainActor @Observable final class Keys {
    private var cache: [ServiceID: String] = [:]
    let group: String
    init(group: String = "com.krishnasathvik.stillway.keys") { self.group = group; for s in ServiceID.allCases { cache[s] = read(s) } }
    subscript(_ s: ServiceID) -> String? {
        get { cache[s] }
        set { cache[s] = newValue; write(s, newValue) }
    }
    private func ask(_ s: ServiceID) -> [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: group, kSecAttrAccount: s.rawValue] }
    private func read(_ s: ServiceID) -> String? {
        var q = ask(s); q[kSecReturnData] = true; var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    private func write(_ s: ServiceID, _ v: String?) {
        SecItemDelete(ask(s) as CFDictionary)
        guard let v else { return }
        var q = ask(s); q[kSecValueData] = Data(v.utf8); q[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
}
