import AVFoundation
import StillwayKit
import SwiftUI

/// Makes everything a film still needs: pictures from a service, the voice, then the film itself.
@MainActor @Observable final class Making {
    enum Step: Equatable { case waiting, working, done, failed(String, again: Bool) }
    enum State: Equatable { case idle, working, done, stopped, failed(String) }
    let id: Film.ID
    unowned let studio: Studio
    private(set) var state: State = .idle
    private(set) var steps: [Scene.ID: Step] = [:]
    /// What is happening, in a few words.
    private(set) var now = ""
    private(set) var spent = 0.0
    /// What the person said yes to and hasn't been spent yet. Nothing is ever bought without it.
    @ObservationIgnored var allowed = 0.0
    @ObservationIgnored private var task: Task<Void, Never>?
    init(_ id: Film.ID, _ studio: Studio) { self.id = id; self.studio = studio }

    var doneCount: Int { steps.values.filter { $0 == .done }.count }
    var part: Double { steps.isEmpty ? 0 : (Double(doneCount) + (state == .done ? 0 : steps.values.contains(.working) ? 0.4 : 0)) / Double(steps.count) }
    var failed: [Scene.ID] { studio[id]?.scenes.map(\.id).filter { if case .failed = steps[$0] { true } else { false } } ?? [] }

    func start() {
        guard state != .working, let f = studio[id] else { return }
        state = .working; spent = 0
        steps = Dictionary(uniqueKeysWithValues: f.scenes.map { ($0.id, .waiting) })
        task = Task { await run(slow: f.stage == .plan) }
    }
    func stop() { task?.cancel(); if state == .working { state = .stopped; for (k, v) in steps where v == .working { steps[k] = .waiting } } }

    /// Only what a change needs: the voices of the scenes whose words, pace or voice are different now.
    /// What costs money waits until its price was shown and accepted.
    func touchUp() async {
        guard state != .working, let f = studio[id] else { return }
        let need = f.scenes.filter { (needsVoice($0, f) || needsPicture($0)) && (allowed > 0.0004 || !costs($0, f)) }
        guard !need.isEmpty else { return }
        state = .working; steps = Dictionary(uniqueKeysWithValues: need.map { ($0.id, .waiting) })
        let t = Task { await run(slow: false) }; task = t; await t.value
    }

    func costs(_ s: Scene, _ f: Film) -> Bool { needsPicture(s) || { if case .service = f.narrator.kind { needsVoice(s, f) } else { false } }() }
    func needsPicture(_ s: Scene) -> Bool { s.wanted.map { $0.picture || $0.moving } ?? false }
    func needsVoice(_ s: Scene, _ f: Film) -> Bool {
        guard s.hasWords else { return false }
        switch f.narrator.kind {
        case .silent, .own: return false
        case .phone: return s.spoken?.made != "own" && s.spoken?.made != Speaker.key(s.words, f.narrator, f.sayings) || s.tight && s.spoken?.pieces.count == 1 && !tightened.contains(s.spoken?.file ?? "")
        case .service(let sv, let v, _): return s.spoken?.made != Quote.voiceKey(s.words, sv, v)
        }
    }
    @ObservationIgnored private var tightened: Set<String> = []
    /// Scenes the person chose to go on without: their voice isn't asked for again this time.
    @ObservationIgnored private var without: Set<Scene.ID> = []

    /// “Reading “Early days””, or “Photo 2 of 5” when the photo has no name of its own.
    private func says(_ doing: String, _ s: Scene) -> String { studio[id]?.place(of: s.id) ?? "\(doing) “\(s.name)”" }

    private func run(slow: Bool) async {
        guard let film = studio[id] else { return }
        let order = film.scenes.map(\.id).filter { steps[$0] != nil }
        for sid in order {
            if Task.isCancelled { return }
            if let h = Demo.hold, doneCount >= h { steps[sid] = .working; if let s = studio[id]?[sid] { now = says("Reading", s) }; if let t = Demo.trouble { steps[sid] = .failed(t, again: true); state = .failed(t); return }; try? await Task.sleep(for: .seconds(600)); return }
            steps[sid] = .working
            let began = Date()
            do {
                if let s = studio[id]?[sid], needsPicture(s) { try await picture(sid) }
                if let f = studio[id], let s = f[sid], needsVoice(s, f), !without.contains(sid) { now = says("Reading", s); try await voice(sid) }
                else if let s = studio[id]?[sid] { now = says("Adding", s) }
                // Quick enough to enjoy, slow enough to see which scene it was.
                let took = Date().timeIntervalSince(began)
                if slow, took < 0.35 { try await Task.sleep(for: .seconds(0.35 - took)) }
                steps[sid] = .done
            } catch {
                if Task.isCancelled || error is CancellationError || error as? ServiceTrouble == .cancelled { return }
                let t = error as? ServiceTrouble
                steps[sid] = .failed(error.localizedDescription, again: true)
                // These would stop every other scene too.
                if case .limit? = t { state = .failed(error.localizedDescription); return }
                if t == .offline { state = .failed(error.localizedDescription); return }
                if case .key? = t { state = .failed(error.localizedDescription); return }
                if case .money? = t { state = .failed(error.localizedDescription); return }
            }
        }
        if Task.isCancelled { return }
        if !failed.isEmpty { let n = failed.count; state = .failed(n == 1 ? "One scene didn’t work." : "\(n) scenes didn’t work."); return }
        now = "Putting it together"
        guard var f = studio[id] else { return }
        do { _ = try await FilmMaker.reel(f, shelf: studio.shelf) } catch { state = .failed(error.localizedDescription); return }
        if f.stage != .made { f.stage = .made; studio.put(f, touch: true) }
        state = .done
    }

    /// Goes on without what failed: the scene keeps what it had.
    func skip() {
        guard var f = studio[id] else { return }
        without = Set(failed)
        for s in failed { f[s]?.wanted = nil; steps[s] = .waiting }
        studio.put(f); state = .idle; start()
    }
    func again() { without = []; state = .idle; start() }
    func forget() { without = []; state = .idle; steps = [:] }

    // MARK: Parts

    private func voice(_ sid: Scene.ID) async throws {
        guard let f = studio[id], let s = f[sid] else { return }
        var spoken: Spoken
        switch f.narrator.kind {
        case .silent, .own: return
        case .phone(let v):
            let key = Speaker.key(s.words, f.narrator, f.sayings)
            if let old = s.spoken, old.made == key { spoken = old } else {
                let name = "voice-\(UUID().uuidString.prefix(8)).caf"
                let r = try await Speaker.speak(s.words, voice: v, pace: f.narrator.pace, pitch: f.narrator.pitch, sayings: f.sayings, to: studio.shelf.file(name, in: id))
                spoken = Spoken(file: name, length: r.length, timings: r.timings, made: key)
            }
        case .service(let sv, let v, _):
            let price = studio.book.price(.voice, from: sv, amount: Double(s.words.count)) ?? 0
            let around = f.index(sid).map { i in (i > 0 ? f.scenes[i - 1].words : nil, i + 1 < f.scenes.count ? f.scenes[i + 1].words : nil) }
            let words = Speaker.said(s.words, f.sayings)
            let d = try await buy(.voice, "Voice, \(s.name)", from: sv, price: price, needs: .words) { try await $0.speak(words, voice: v, before: around?.0, after: around?.1, key: $1) }
            let name = "voice-\(UUID().uuidString.prefix(8)).mp3"
            try d.write(to: studio.shelf.file(name, in: id))
            let l = try await AVURLAsset(url: studio.shelf.file(name, in: id)).load(.duration).seconds
            spoken = Spoken(file: name, length: l, made: Quote.voiceKey(s.words, sv, v))
        }
        if s.tight, let u = Files(shelf: studio.shelf, film: id).url(spoken.file) {
            let base = spoken
            spoken = await Task.detached { base.tightened(quiet: Hearing.quiet(base, url: u)) }.value
            tightened.insert(spoken.file)
        }
        guard var g = studio[id] else { return }
        // The words may have changed while this was being read.
        guard g[sid]?.words == s.words else { return }
        g[sid]?.spoken = spoken; studio.put(g)
    }

    private func picture(_ sid: Scene.ID) async throws {
        guard let f = studio[id], let s = f[sid], let w = s.wanted else { return }
        if w.picture {
            now = says("Making a picture for", s)
            let like = studio.likeness(s), photos = like.compactMap { u in Images.load(u, most: 1200).flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.85) } }
            let price = studio.book.price(.picture, from: w.from, like: !photos.isEmpty) ?? 0, ask = Describer.picture(s, f, people: studio.people, places: studio.places)
            let d = try await buy(.picture, "Picture, \(s.name)", from: w.from, price: price, needs: photos.isEmpty ? .words : .photos) { try await $0.picture(ask, shape: f.shape, like: photos, from: w.from, key: $1) }
            guard let b = await PhotosIn.photo(d, id, studio.shelf, source: .made(by: w.from, cost: price)), var g = studio[id] else { throw ServiceTrouble.broken(w.from) }
            let move = s.move; g[sid]?.use(b.picture); g[sid]?.move = move; g[sid]?.wanted?.picture = false; studio.put(g)
        }
        if w.moving, let g = studio[id], let t = g[sid], let p = t.picture, p.kind == .photo, let u = Files(shelf: studio.shelf, film: id).url(p.file), let img = Images.load(u, most: 1600), let photo = UIImage(cgImage: img).jpegData(compressionQuality: 0.88) {
            now = "Making “\(s.name)” move"
            let sec = Quote.seconds(t, g), price = studio.book.price(.moving, from: .fal, amount: Double(sec)) ?? 0, ask = Describer.moving(t)
            let d = try await buy(.moving, "Moving picture, \(s.name)", from: .fal, price: price, needs: .photos) { try await $0.moving(photo, ask, seconds: Double(sec), key: $1) }
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("made-\(UUID().uuidString).mp4"); try d.write(to: tmp); defer { try? FileManager.default.removeItem(at: tmp) }
            guard let b = await PhotosIn.clip(tmp, id, studio.shelf, source: .made(by: .fal, cost: price)), var h = studio[id] else { throw ServiceTrouble.broken(.fal) }
            h[sid]?.use(b.picture); h[sid]?.wanted = nil; studio.put(h)
        } else if var g = studio[id] { g[sid]?.wanted = nil; studio.put(g) }
    }

    enum Need { case words, photos }
    /// Permission, limit, money set aside, the work itself, then the bill. In that order, always.
    private func buy(_ good: Good, _ what: String, from s: ServiceID, price: Double, needs: Need, _ work: @escaping @Sendable (Services, String) async throws -> Data) async throws -> Data {
        guard let key = studio.keys[s] else { throw ServiceTrouble.key(s) }
        guard studio.prefs.words[s.rawValue] != nil, needs == .words || studio.prefs.photos[s.rawValue] != nil else { throw ServiceTrouble.notAllowed(s) }
        guard price <= allowed + 0.0005 else { throw ServiceTrouble.notAllowed(s) }
        let f = studio[id]
        let hold = try studio.wallet.hold(price, good, what, from: s, film: id, title: f?.title ?? "", filmLimit: f?.limit)
        do {
            let services = studio.services
            let d = try await StillwayKit.again(studio.wallet.limits.tries, wait: services.wait) { try await work(services, key) }
            studio.wallet.paid(hold); spent += price; allowed = max(0, allowed - price)
            return d
        } catch { studio.wallet.release(hold); throw error }
    }
}
