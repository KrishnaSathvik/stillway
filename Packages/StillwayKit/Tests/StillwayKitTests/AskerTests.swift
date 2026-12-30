import Foundation
import Testing
@testable import StillwayKit

@Suite struct AskerTests {
    let film = Example.film()
    let voices: [Asker.Voice] = [
        .init(id: "sam", name: "Samantha", accent: "American", woman: true, quality: 1), .init(id: "ava", name: "Ava", accent: "American", woman: true, quality: 3),
        .init(id: "dan", name: "Daniel", accent: "British", woman: false, quality: 1), .init(id: "ris", name: "Rishi", accent: "Indian", woman: false, quality: 2),
    ]
    var asker: Asker { Asker(voices: voices, people: Example.people, places: Example.places, current: film.scenes[2].id) }
    func ask(_ t: String, _ f: Film? = nil) -> Asker.Answer { asker.read(t, film: f ?? film) }
    func change(_ t: String, _ f: Film? = nil, line: Int = #line) -> Asker.Proposal? {
        guard case .change(let p) = ask(t, f) else { Issue.record("“\(t)” gave \(ask(t, f))"); return nil }
        return p
    }
    func numbers(_ p: Asker.Proposal?) -> [Int] { p?.scenes.compactMap { id in film.scenes.firstIndex { $0.id == id }.map { $0 + 1 } } ?? [] }

    @Test func theOneFromTheDesign() {
        let p = change("Make the college memories warmer")
        #expect(numbers(p) == [5, 6, 7, 8, 9]); #expect(p?.button == "Change 5 scenes")
        #expect(p?.film.scenes[5].look == .warm && p?.film.scenes[0].look == nil && p?.film.look == .natural)
    }
    @Test func whichScenes() {
        #expect(numbers(change("make scene 3 warmer")) == [3])
        #expect(numbers(change("make the third scene darker")) == [3])
        #expect(numbers(change("make the second scene darker")) == [2])
        #expect(numbers(change("scenes 2 to 5 black and white")) == [2, 3, 4, 5])
        #expect(numbers(change("make scenes 2, 3 and 5 brighter")) == [2, 3, 5])
        #expect(numbers(change("first three scenes cooler")) == [1, 2, 3])
        #expect(numbers(change("make the last two scenes softer")) == [11, 12])
        #expect(numbers(change("the tea stall should be brighter")) == [6])
        #expect(numbers(change("make this scene warmer")) == [3])
        #expect(numbers(change("make the ending brighter")) == [11, 12])
        #expect(numbers(change("make the scenes with Arjun cooler")) == [2, 4, 10, 11])
        #expect(numbers(change("make it black and white")).count == 12)
        #expect(numbers(change("everything warmer please")).count == 12)
        guard case .cannot(let w) = ask("make scene 40 warmer") else { Issue.record("40"); return }
        #expect(w == "There is no scene 40. This film has 12 scenes.")
    }
    @Test func twoThings() {
        let p = change("make scene 2 warmer and scene 3 darker")
        #expect(p?.film.scenes[1].look == .warm && p?.film.scenes[2].look == .dim)
        let q = change("make it warmer and turn the music down")
        #expect(q?.film.look == .warm && (q?.film.music?.volume ?? 1) < 0.5)
        let r = change("warmer and add a unicorn")
        #expect(r?.film.look == .warm && r?.notes.isEmpty == false)
    }
    @Test func lengths() {
        var f = PlanMaker.film(idea: "A film about my dog")
        #expect(abs(Timing(change("make it 30 seconds", f)!.film).length - 30) < 0.3)
        #expect(abs(Timing(change("make it a minute and a half", f)!.film).length - 90) < 0.3)
        #expect(abs(Timing(change("make it 10 seconds longer", f)!.film).length - 70) < 0.3)
        #expect(abs(Timing(change("cut 10 seconds", f)!.film).length - 50) < 0.3)
        #expect(Timing(change("shorter", f)!.film).length < 50); #expect(Timing(change("slower", f)!.film).length > 65)
        let p = change("make scene 2 five seconds", f); #expect(p?.film.scenes[1].length == 5)
        // The words set a floor.
        let q = change("make it 60 seconds")!
        #expect(Timing(q.film).length > 61); #expect(q.notes.contains { $0.contains("words need") })
        f.scenes = []; if case .cannot = ask("shorter", f) {} else { Issue.record("empty") }
        #expect(ask("create a 30-second trailer from this film") == .open(.cut(30), say: "Make a version of 30 seconds"))
    }
    @Test func voice() {
        let p = change("use a calmer voice"); #expect(p!.film.narrator.pace < 1 && p!.film.narrator.pitch < 1); #expect(p?.button == "Change the voice")
        #expect(change("use the calmer voice") != nil); #expect(change("replace the narrator with a calmer voice") != nil)
        #expect(change("use a woman's voice")?.film.narrator.kind == .phone(id: "ava"))
        #expect(change("an Indian accent for the voice")?.film.narrator.kind == .phone(id: "ris"))
        if case .cannot = ask("use an Irish voice") {} else { Issue.record("irish") }
        #expect(change("speak faster")!.film.narrator.pace > 1)
        #expect(change("remove the voice")?.film.narrator.kind == .silent)
        #expect(ask("I want to record my own voice") == .open(.record, say: "Record your voice"))
        #expect(change("in scene 2 say \"I make one cup now\"")?.film.scenes[1].words == "I make one cup now")
    }
    @Test func pauses() {
        let p = change("Remove the pauses between sentences"); #expect(p?.film.scenes.allSatisfy { $0.tight && $0.breath < 0.2 } == true)
        #expect(Timing(p!.film).length < Timing(film).length)
    }
    @Test func music() {
        #expect(change("no music")?.film.music == nil); #expect(change("happier music")?.film.music?.source == .tune("saturday"))
        #expect(change("change the music")?.film.music?.source != film.music?.source); #expect(change("turn the music up")!.film.music!.volume > 0.7)
        #expect(change("the music is too loud")!.film.music!.volume < 0.5)
    }
    @Test func captionsAndShape() {
        #expect(change("turn off the captions")?.film.captions.on == false); #expect(change("bigger captions")?.film.captions.size == .large)
        #expect(change("captions at the top")?.film.captions.place == .top)
        #expect(change("make it vertical")?.film.shape == .tall); #expect(change("I need this for instagram reels")?.film.shape == .tall); #expect(change("square")?.film.shape == .square)
        #expect(change("light up each word in the captions")?.film.captions.style == .words || change("highlight the captions word by word")?.film.captions.style == .words)
    }
    @Test func scenes() {
        #expect(change("take out scene 3")?.film.scenes.count == 11); #expect(change("remove the last scene")?.film.scenes.last?.name == "He calls")
        #expect(change("swap scenes 2 and 3")?.film.scenes[1].name == "Train to work"); #expect(change("swap scene 2 and scene 3")?.film.scenes[1].name == "Train to work")
        #expect(change("move scene 12 to the start")?.film.scenes[0].name == "Flight home"); #expect(change("move scene 4 before scene 2")?.film.scenes[1].name == "Rohit’s message")
        #expect(change("split scene 9")?.film.scenes.count == 13); #expect(change("duplicate the tea stall")?.film.scenes.count == 13)
        var one = film; one.scenes = [film.scenes[0]]; if case .cannot = ask("remove scene 1", one) {} else { Issue.record("last one") }
    }
    @Test func namesAndText() {
        #expect(change("call it \"Four Hundred Photos\"")?.film.title == "Four Hundred Photos"); #expect(change("end with the title \"For Rohit\"")?.film.closing?.text == "For Rohit")
        #expect(change("write \"2014\" on scene 5")?.film.scenes[4].text?.text == "2014"); #expect(change("remove the title")?.film.opening == nil)
    }
    @Test func movement() {
        #expect(change("keep the pictures still")?.film.scenes[0].move.kind == .still); #expect(change("zoom out in scene 2")?.film.scenes[1].move.kind == .away)
        #expect(change("fade to black between scenes")?.film.join == .dark); #expect(change("no transitions")?.film.join == .cut)
        #expect(change("hold the tea stall longer")!.film.scenes[5].length! > 5)
    }
    @Test func lockedStays() {
        var f = film; f.scenes[5].locked = true
        let p = change("make the college memories warmer", f); #expect(p?.film.scenes[5].look == nil); #expect(p?.scenes.count == 4); #expect(p?.notes.first == "The tea stall is locked and stays the same.")
    }
    @Test func honest() {
        for t in ["make it better", "asdf qwer", "", "add a unicorn"] { if case .cannot = ask(t) {} else { Issue.record("\(t) \(ask(t))") } }
        if case .write = ask("make the words funnier") {} else { Issue.record("funnier \(ask("make the words funnier"))") }
        if case .picture(_, let s) = ask("Replace the third scene with a rainy evening") { #expect(s == [film.scenes[2].id]) } else { Issue.record("rain \(ask("Replace the third scene with a rainy evening"))") }
        if case .picture = ask("Convert this into a watercolor animation") {} else { Issue.record("watercolor") }
        #expect(ask("undo that") == .undo); #expect(ask("change the photo in scene 4") == .open(.scene(film.scenes[3].id), say: "Pick the new picture"))
        #expect(change("make it cool")?.film.look == .cool)
        if case .cannot(let w) = ask("make it warmer", change("make it warmer")!.film) { #expect(w.contains("already")) } else { Issue.record("twice") }
    }
    @Test func splittingKeepsEverything() {
        var f = film; f.scenes[8].spoken = Spoken(file: "x", start: 2, length: 8, timings: CaptionMaker.timings(of: f.scenes[8]))
        let words = f.scenes[8].words, id = f.scenes[8].id
        let new = f.split(id)!; #expect(f[id]!.words + " " + f[new]!.words == words); #expect(abs(f[id]!.spoken!.length + f[new]!.spoken!.length - 8) < 0.001); #expect(f[id]!.words.hasSuffix("."))
        f.merge(id); #expect(f[id]!.words == words && abs(f[id]!.spoken!.length - 8) < 0.001 && f.scenes.count == 12)
    }
    /// Everyday words go small in the middle of a sentence. Names of real places stay as they were written.
    @Test func placesReadNaturally() {
        for (name, n, says) in [("College", 5, "the 5 college scenes"), ("College", 1, "the college scene"), ("Paris", 2, "the 2 Paris scenes"), ("Kadapa", 1, "the Kadapa scene"), ("MIT", 3, "the 3 MIT scenes"), ("Boston College", 2, "the 2 scenes in Boston College"), ("College Station", 1, "the scene in College Station"), ("The apartment", 4, "the 4 scenes in the apartment"), ("Amma’s kitchen", 2, "the 2 scenes in Amma’s kitchen")] { #expect(Asker.place(name, n) == says) }
        let f = Example.film(); if case .change(let p) = Asker(people: Example.people, places: Example.places).read("make the college memories warmer", film: f) { #expect(p.sentence == "Makes the 5 college scenes warmer.") } else { Issue.record("no change") }
    }
}
