import StillwayKit
import SwiftUI

/// States for tests and for taking pictures of the app. In the app people get, all of this is empty.
@MainActor enum Demo {
    static var still = false, saved = false, denied = false
    /// Stops the making after this many scenes, so it can be looked at.
    static var hold: Int?
    /// A question or an error to show at once.
    static var sheet: String?, trouble: String?
    static var typed = "", asked = "", searched = ""

    #if DEBUG
    static func prepare(_ studio: Studio, _ name: String, open: String?) {
        let d = UserDefaults.standard, does = Set(name.split(separator: ",").map(String.init))
        still = d.bool(forKey: "swStill"); saved = does.contains("saved"); denied = does.contains("denied"); hold = does.contains("hold") || does.contains("broken") ? 5 : nil; sheet = d.string(forKey: "swSheet"); trouble = does.contains("broken") ? ServiceTrouble.busy(.fal).errorDescription : nil; if does.contains("offline") { studio.online = false; Setup.offline = true }; if does.contains("limit") { studio.wallet.limits.film = 0.1 }; if does.contains("none") { studio.trash(Example.id); studio.note = nil }; if does.contains("wanted") { studio.keys[.fal] = "not-a-real-key" }
        typed = d.string(forKey: "swTyped") ?? ""; asked = d.string(forKey: "swAsk") ?? ""; searched = d.string(forKey: "swSearch") ?? ""
        if d.bool(forKey: "swQuick") { studio.prefs.quality = .small; FilmMaker.rate = 6 }
        Recorder.pretend = d.bool(forKey: "swPretend")
        if does.contains("films") { films(studio, from: d.string(forKey: "swFiles")) }
        if does.contains("keys") { studio.keys[.fal] = "not-a-real-key"; studio.keys[.elevenLabs] = "not-a-real-key" }
        if does.contains("yes") { studio.prefs.words = ["fal": Date(), "elevenLabs": Date()]; studio.prefs.photos = ["fal": Date()] }
        if does.contains("spent") {
            for (i, x) in [("Picture, Before sunrise", Good.picture, ServiceID.fal, 0.04), ("Moving picture, The first burst", .moving, .fal, 0.42), ("Voice, Everyone looks up", .voice, .elevenLabs, 0.011), ("Picture, The ranger", .picture, .fal, 0.04)].enumerated() {
                if let id = try? studio.wallet.hold(x.3, x.1, x.0, from: x.2, film: nil, title: "Old Faithful", filmLimit: nil, now: Date().addingTimeInterval(-Double(i) * 3000)) { studio.wallet.paid(id) }
            }
        }
        if does.contains("changed") {
            studio.change(Example.id, "Make the memories warmer") { for i in 4..<9 { $0.scenes[i].look = .warm } }
            studio.change(Example.id, "Change the music to “Kitchen”") { $0.music?.source = .tune("kitchen") }
            studio.change(Example.id, "Turn the captions off") { $0.captions.on = false }
        }
        if does.contains("trash"), let f = studio.films.first(where: { $0.title == "Old Faithful" }) { studio.trash(f.id); studio.note = nil }
        guard let open else { return }
        studio.prefs.welcomed = open != "welcome"
        let part = open.split(separator: ":").map(String.init), id = does.contains("films") && part.contains("draft") ? (studio.films.first { $0.stage == .plan }?.id ?? Example.id) : part.contains("new") ? draft(studio) : Example.id
        let n = part.compactMap(Int.init).first ?? 0
        func s() -> Scene.ID { let l = studio[id]!.scenes; return l[min(max(0, n - 1), l.count - 1)].id }
        switch part[0] {
        case "people": studio.path = [.settings, .people]
        case "search": studio.path = [.films, .search]
        case "plan": studio.path = [.plan(id)]; if does.contains("wanted") { studio.change(id, "Have them made") { $0.told = true; for i in $0.scenes.indices { $0.scenes[i].wanted = Wanted(from: .fal) } } }
        case "answer": studio.path = [.plan(id), .answer(id, max(0, n - 1))]
        case "order": studio.path = [.plan(id), .order(id)]
        case "making": studio.path = [.plan(id), .making(id)]
        case "film": studio.path = [.film(id)]
        case "scene": studio.path = [.film(id), .scene(id, s())]
        case "voice": studio.path = [.film(id), .narrator(id)]
        case "record": studio.path = [.film(id), .record(id, nil)]
        case "words": studio.path = [.film(id), .words(id)]
        case "music": studio.path = [.film(id), .music(id)]
        case "captions": studio.path = [.film(id), .captions(id)]
        case "colors": studio.path = [.film(id), .colors(id)]
        case "titles": studio.path = [.film(id), .titles(id)]
        case "versions": studio.path = [.film(id), .versions(id)]
        case "check": studio.path = [.film(id), .check(id)]
        case "save": studio.path = [.film(id), .save(id)]
        case "cut": studio.path = [.film(id), .cut(id, 30)]
        case "post": studio.path = [.film(id), .post(id)]
        case "script": studio.path = [.script]
        case "photos": studio.path = [.photos]
        case "clips": studio.path = [.clips]
        case "say": studio.path = [.voice]
        case "idea": studio.path = [.idea]
        case "films": studio.path = [.films]
        case "series": studio.path = [.films] + (studio.series.first.map { [.series($0.id)] } ?? [])
        case "person": studio.path = studio.people.first.map { [.person($0.id)] } ?? []
        case "place": studio.path = studio.places.first.map { [.place($0.id)] } ?? []
        case "trash": studio.path = [.films, .trash]
        case "settings": studio.path = [.settings]
        case "spending": studio.path = [.settings, .spending]
        case "services": studio.path = [.settings, .services]
        case "service": studio.path = [.settings, .services, .service(ServiceID(rawValue: part.last ?? "") ?? .fal)]
        case "privacy": studio.path = [.settings, .privacy]
        case "about": studio.path = [.settings, .about]
        case "copyvoice": studio.path = [.settings, .services, .service(.elevenLabs), .copyVoice]
        default: break
        }
    }
    static func draft(_ studio: Studio) -> Film.ID {
        var f = PlanMaker.film(idea: UserDefaults.standard.string(forKey: "swIdea") ?? "A film about my grandfather’s radio shop. He could fix anything.", wish: .init(length: 60, shape: .wide))
        // How far along it is: a few answers, the whole story, or the story and every photo.
        let does = UserDefaults.standard.string(forKey: "swDemo") ?? ""
        let said = ["He was my grandfather, and everyone brought him their radios.", "One room on the corner, with the door always open.", "He opened at six and closed when the last person left.", "He could fix anything with a piece of wire.", "We drank tea and he let me hold the screws.", "Listen first. Then fix it.", "I still have his smallest screwdriver.", "Thank you, for all of it."]
        if does.contains("some") { for i in 0..<3 { f.say(said[i], in: f.scenes[i].id) } }
        if does.contains("told") { for i in f.scenes.indices { f.say(said[min(i, said.count - 1)], in: f.scenes[i].id) }; f.told = true }
        if does.contains("wordless") { f.told = true }
        if does.contains("written") { for i in f.scenes.indices { f.say(said[min(i, said.count - 1)], in: f.scenes[i].id); f.scenes[i].ask = nil } }
        if does.contains("few") { var got: [PlanMaker.Brought] = []; if let folder = UserDefaults.standard.string(forKey: "swFiles") { for n in ["lake", "geyser"] { let to = studio.shelf.file(n + ".jpg", in: f.id); try? FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true); try? FileManager.default.copyItem(at: URL(fileURLWithPath: folder).appendingPathComponent(n + ".jpg"), to: to); got.append(.init(picture: Picture(kind: .photo, file: n + ".jpg"))) } }; PlanMaker.fill(&f, with: got) }
        if does.contains("filled"), let folder = UserDefaults.standard.string(forKey: "swFiles") {
            let from = URL(fileURLWithPath: folder).deletingLastPathComponent().appendingPathComponent("Stillway/Resources/Example")
            for i in f.scenes.indices {
                let n = String(format: "scene-%02d.jpg", i + 5), to = studio.shelf.file(n, in: f.id)
                try? FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true); try? FileManager.default.copyItem(at: from.appendingPathComponent(n), to: to)
                let size = UIImage(contentsOfFile: to.path)?.size ?? CGSize(width: 3, height: 2); f.scenes[i].use(Picture(kind: .photo, file: n, ratio: size.width / max(1, size.height)))
            }
        }
        studio.add(f); return f.id
    }
    /// Three more films, as someone who has used Stillway for a while would have them.
    static func films(_ studio: Studio, from folder: String?) {
        guard let folder else { return }
        let amma = Person(name: "Amma", about: "She cooks without measuring anything"), kitchen = Place(name: "Amma’s kitchen", about: "Yellow walls, morning light"), recipes = Series(name: "Amma’s recipes", about: "One dish each time, in her own words")
        studio.people.append(amma); studio.places.append(kitchen); studio.series.append(recipes)
        func make(_ idea: String, _ title: String, _ story: String, _ pic: String, shape: Shape, length: Double, made: Bool, days: Double, _ also: (inout Film) -> Void = { _ in }) {
            var f = PlanMaker.film(idea: idea, wish: .init(length: length, shape: shape)); f.title = title; f.story = story; f.stage = made ? .made : .plan
            let from = URL(fileURLWithPath: folder).appendingPathComponent(pic + ".jpg"), to = studio.shelf.file(pic + ".jpg", in: f.id)
            try? FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true); try? FileManager.default.copyItem(at: from, to: to)
            let size = UIImage(contentsOfFile: to.path)?.size ?? CGSize(width: 3, height: 2)
            let spots = pic == "amma" ? Array(repeating: Point(0.6, 0.42), count: 4) : [Point(0.35, 0.5), Point(0.6, 0.45), Point(0.5, 0.6), Point(0.7, 0.5)]
            if !made { f.told = true; for i in f.scenes.indices { f.say("She never measured anything.", in: f.scenes[i].id) } }
            for i in f.scenes.indices where made || i < 2 { var p = Picture(kind: .photo, file: pic + ".jpg", ratio: size.width / max(1, size.height)); p.focus = spots[i % 4]; f.scenes[i].use(p); f.scenes[i].frame.zoom = i == f.scenes.count * 2 / 3 ? 1 : [1.0, 1.6, 2.1, 1.3][i % 4] }
            f.changed = Date().addingTimeInterval(-86400 * days); also(&f); studio.put(f); try? studio.shelf.save(f)
        }
        make("How my mother makes rasam, one minute", "Amma’s rasam", "She never measured anything. This is how it’s done.", "amma", shape: .wide, length: 60, made: false, days: 1) { f in f.series = recipes.id; f.episode = 1; for i in f.scenes.indices { f.scenes[i].people = [amma.id]; f.scenes[i].place = kitchen.id } }
        make("A short film about Old Faithful going off at sunrise", "Old Faithful", "Forty people, one hot spring, and a long wait.", "geyser", shape: .tall, length: 30, made: true, days: 3) { $0.starred = true }
        make("Our trip to Pangong lake in October", "Pangong in October", "Two days of road for one blue lake.", "lake", shape: .wide, length: 60, made: true, days: 5)
        if var e = studio[Example.id] { e.changed = Date(); studio.put(e) }
    }
    #endif
}
