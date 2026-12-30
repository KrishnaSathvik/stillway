import Foundation
import Testing
@testable import StillwayKit

@Suite struct IdeaTests {
    @Test(arguments: [
        ("Create a three-minute emotional short film about an Indian man living in America who misses his childhood friends. Include nostalgic college memories. Keep the production budget under $15.", 180.0, "an Indian man living in America who misses his childhood friends", "Childhood Friends", 15.0),
        ("A film about my grandfather’s radio repair shop. He tells the story himself, in his own voice", -1, "my grandfather’s radio repair shop", "Grandfather’s Radio Repair Shop", -1),
        ("make a 30 second vertical video about our trip to Yosemite", 30, "our trip to Yosemite", "Trip to Yosemite", -1),
        ("My sister's wedding day", -1, "My sister's wedding day", "Sister's Wedding Day", -1),
        ("How to make my mother's rasam, step by step", -1, "How to make my mother's rasam, step by step", "How to Make My Mother's Rasam", -1),
        ("a minute and a half about coffee", 90, "a minute and a half about coffee", "Minute and a Half About Coffee", -1),
        ("The story of a little fox who is afraid of the dark", -1, "a little fox who is afraid of the dark", "Little Fox", -1),
        ("A short film about the candles I make and sell", -1, "the candles I make and sell", "Candles I Make and Sell", -1),
    ]) func read(text: String, length: Double, subject: String, title: String, limit: Double) {
        let i = Idea(text)
        #expect(i.length == (length < 0 ? nil : length))
        #expect(i.subject == subject)
        #expect(i.title == title)
        #expect(i.limit == (limit < 0 ? nil : limit))
    }
    @Test func kinds() {
        #expect(Idea("a film about my grandfather's shop").kind == .person || Idea("a film about my grandfather's shop").kind == .thing)
        #expect(Idea("our weekend trip to the lake").kind == .trip)
        #expect(Idea("The story of a little fox who is afraid of the dark").kind == .story)
        #expect(Idea("my dog and his favorite spot").kind == .pet)
        #expect(Idea("How to make rasam").kind == .howTo)
        #expect(Idea("a man who misses his childhood friends").kind == .memory)
        #expect(Idea("make a vertical reel about tea").shape == .tall)
        #expect(Idea("second hand books").length == nil)
        #expect(Idea("my first day at 5:30 pm").length == nil)
    }
}

@Suite struct PlanTests {
    @Test(arguments: [15.0, 30, 45, 60, 90, 120, 180, 300]) func lengthHolds(_ l: Double) {
        for s in Starters.all {
            let f = PlanMaker.film(idea: s.line, wish: .init(length: l))
            #expect(abs(Timing(f).length - l) < 0.2, "\(s.name) \(l) \(Timing(f).length)")
            #expect(f.scenes.count >= 3)
            #expect(Set(f.scenes.map(\.name)).count == f.scenes.count)
            #expect(f.scenes.allSatisfy { $0.ask != nil && !$0.see.isEmpty })
        }
    }
    @Test func script() {
        let text = """
        Scene 1: The shop
        [A dusty shop window]
        My grandfather opened the shop at six every morning. He never owned an alarm clock.

        GRANDFATHER: A radio is just a box that listens.

        People brought him things that had stopped. He took the back off, looked for a long time, and said nothing. Then he would smile. Dr. Rao once waited three hours and left without his radio, but with a story.
        """
        let f = PlanMaker.film(script: text)
        #expect(f.scenes[0].name == "The shop")
        #expect(f.scenes[0].see == "A dusty shop window")
        #expect(f.keepsWords)
        let all = f.scenes.map(\.words).joined(separator: " ")
        #expect(all.contains("Dr. Rao once waited three hours"))
        #expect(!all.contains("GRANDFATHER"))
        #expect(all.contains("A radio is just a box that listens."))
        for w in ["opened", "alarm", "stopped", "smile", "story."] { #expect(all.contains(w)) }
    }
    @Test func scriptKeepsEveryWord() {
        let text = "One. Two! Three? \"Four,\" she said. Five… and six (really). Seven\nEight nine ten."
        let f = PlanMaker.film(script: text)
        #expect(f.scenes.map(\.words).joined(separator: " ") == text.replacingOccurrences(of: "\n", with: " "))
    }
    @Test func recording() {
        let words = "I was born in a small town. We had one bus. It came at nine and it left at ten and nobody ever knew where it went. My father drove it.".split(separator: " ").map(String.init)
        var t = 0.4, timed: [TimedWord] = []
        for w in words { timed.append(TimedWord(w, at: t, length: 0.3)); t += w.hasSuffix(".") ? 1.5 : 0.38 }
        let f = PlanMaker.film(voice: "v.m4a", length: t + 1, words: timed)
        #expect(f.scenes.count > 1)
        #expect(abs(f.scenes.compactMap(\.spoken).reduce(0) { $0 + $1.length } - (t + 1)) < 0.001)
        #expect(f.scenes.map(\.words).joined(separator: " ") == words.joined(separator: " "))
        let silent = PlanMaker.film(voice: "v.m4a", length: 20, words: [])
        #expect(silent.scenes.count == 3 || silent.scenes.count == 2)
    }
    @Test func filling() {
        var f = PlanMaker.film(idea: Starters.all[0].line)
        let n = f.scenes.count
        PlanMaker.fill(&f, with: (0..<n + 2).map { .init(picture: Picture(kind: .photo, file: "\($0).jpg"), label: nil) }, extras: true)
        #expect(f.scenes.count == n + 2 && f.emptyScenes.isEmpty)
    }
    @Test func photosByDate() {
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        let f = PlanMaker.film(pictures: [2, 0, 1].map { .init(picture: Picture(kind: .photo, file: "\($0)", taken: day.addingTimeInterval(Double($0) * 60)), label: "Beach") })
        #expect(f.scenes.map { $0.picture!.file } == ["0", "1", "2"])
        #expect(f.scenes.map(\.name) == ["Beach", "Beach 2", "Beach 3"])
    }
    @Test func names() {
        #expect(PlanMaker.name(from: "Every morning my grandfather opened the shop.") == "Every morning")
        #expect(PlanMaker.name(from: "And then it rained.") == "Then it rained" || PlanMaker.name(from: "And then it rained.") == "It rained")
        #expect(PlanMaker.name(from: "Nobody asked who was holding the camera.") == "Nobody asked")
    }
}

@Suite struct VoiceTests {
    @Test func tighten() {
        let s = Spoken(file: "a", start: 10, length: 10, timings: [.init("a", at: 1, length: 1), .init("b", at: 5, length: 1), .init("c", at: 8, length: 1)])
        let q: [Spoken.Piece] = [.init(0, 1), .init(2, 3), .init(6, 2), .init(9, 1)]
        let t = s.tightened(quiet: q)
        #expect(t.length < 4 && t.length > 3)
        #expect(t.pieces.count == 3)
        #expect(t.pieces.allSatisfy { $0.start >= 10 && $0.end <= 20 })
        #expect(abs(t.timings[1].at - (t.timings[0].at + 1.18)) < 0.01, "\(t.timings)")
        #expect(t.tightened(quiet: []) == t)
    }
    @Test func captions() {
        var f = PlanMaker.film(script: "Nobody asked who was holding the camera. I have four hundred photos from those years, and I'm in none of them.")
        f.scenes[0].spoken = nil
        let l = CaptionMaker.lines(for: f)
        #expect(l.count >= 3)
        #expect(l.allSatisfy { $0.text.count <= 42 && $0.end > $0.start })
        for (a, b) in zip(l, l.dropFirst()) { #expect(a.end <= b.start + 0.001) }
        #expect(l.map(\.text).joined(separator: " ") == f.scenes.map(\.words).joined(separator: " "))
        #expect(CaptionMaker.file(for: f).hasPrefix("1\n00:00:00,"))
    }
    @Test func speech() {
        #expect(Say.length(90) == "a minute and a half" && Say.length(60) == "1 minute" && Say.length(180) == "3 minutes" && Say.length(45) == "45 seconds" && Say.length(100) == "1 min 40 sec")
        #expect(Say.clock(125) == "2:05"); #expect(Say.count(12, "scene") == "Twelve scenes"); #expect(Say.count(1, "scene") == "One scene")
        #expect(Say.money(7.9) == "$7.90" && Say.money(15) == "$15" && Say.money(0) == "$0.00")
    }
}

/// The way from nothing to a film: one thing at a time, and never a silent film by accident.
@Suite struct WayTests {
    @Test func aFilmFromPhotosIsNamedAfterItsFirstWords() {
        var f = PlanMaker.film(pictures: [.init(picture: Picture(kind: .photo, file: "a.jpg", source: .own, ratio: 1.5), label: nil)], wish: .init(shape: .wide), origin: .photos)
        #expect(f.title == "New film")
        f.say("We were four friends and one old camera.", in: f.scenes[0].id); #expect(f.title == "We were four friends")
        f.say("Something else.", in: f.scenes[0].id); #expect(f.title == "We were four friends")
    }

    func photo(_ r: Double = 1.5) -> PlanMaker.Brought { .init(picture: Picture(kind: .photo, file: "a.jpg", ratio: r)) }
    @Test func anIdeaGoesStoryPhotosFilm() {
        var f = PlanMaker.film(idea: "A film about my grandfather’s radio shop")
        #expect(f.steps == [.story, .photos, .film] && f.next == .story)
        f.say("He could fix anything.", in: f.scenes[0].id)
        #expect(f.next == .story, "one answer isn't the whole story yet")
        f.told = true; #expect(f.next == .photos && f.speaks)
        PlanMaker.fill(&f, with: f.scenes.map { _ in photo() }); #expect(f.next == .film)
        f.stage = .made; #expect(Step.allCases.allSatisfy(f.isDone))
    }
    @Test func photosFirstAsksForTheStoryAndBringsAVoice() {
        var f = PlanMaker.film(pictures: [photo(), photo(), photo()])
        #expect(f.steps == [.photos, .story, .film] && f.next == .story && !f.speaks)
        f.say("We left at five.", in: f.scenes[1].id)
        #expect(f.narrator.kind == .phone(id: nil) && f.speaks, "words that nobody reads would be a trap")
        f.told = true; #expect(f.next == .film)
    }
    @Test func aVoiceTakenOutOnPurposeStaysOut() {
        var f = PlanMaker.film(script: "He left at six.\n\nShe stayed at home.")
        #expect(f.next == .photos)
        f.narrator.kind = .silent; f.say("He left at seven.", in: f.scenes[0].id); #expect(f.narrator.kind == .silent)
    }
    @Test func wordsOnlyLeavesNoBlackGaps() {
        var f = PlanMaker.film(idea: "A film about my grandfather’s radio shop"); let n = f.scenes.count
        #expect(f.useWordsOnly() == 0 && f.scenes.count == n, "without words there would be nothing left")
        f.told = true; f.say("He could fix anything.", in: f.scenes[0].id); f.say("Thank you.", in: f.scenes[2].id)
        #expect(f.useWordsOnly() == n - 2 && f.scenes.map(\.words) == ["He could fix anything.", "Thank you."] && f.next == .film)
    }
    @Test func fewPhotosTakeTurns() {
        for n in 1...5 {
            var f = PlanMaker.film(idea: "A film about my grandfather’s radio shop"); f.told = true
            PlanMaker.fill(&f, with: (0..<n).map { .init(picture: Picture(kind: .photo, file: "\($0).jpg")) }); f.reusePhotos()
            #expect(f.unfilled.isEmpty && f.next == .film)
            let files = f.scenes.compactMap { $0.picture?.file }; #expect(Set(files).count == n)
            if n > 2 { #expect(zip(files, files.dropFirst()).allSatisfy { $0 != $1 }, "\(files)") }
        }
    }
    @Test func lengthBeforeAndAfterWriting() {
        var f = PlanMaker.film(idea: "A one minute film about my dog"); let one = f.scenes.count
        PlanMaker.change(length: 15, of: &f); #expect(abs(Timing(f).length - 15) < 0.3 && f.scenes.count < one)
        f.say("This is Bruno, and this is his favorite spot by the window.", in: f.scenes[0].id); let n = f.scenes.count
        PlanMaker.change(length: 30, of: &f); #expect(f.scenes.count == n && f.scenes[0].hasWords && abs(Timing(f).length - 30) < 0.3)
    }
    @Test func uprightPhotosMakeATallFilm() {
        #expect(PlanMaker.shape(for: [photo(0.75), photo(0.75), photo()]) == .tall); #expect(PlanMaker.shape(for: [photo(0.75), photo()]) == .wide)
    }
    /// While a film is made, a photo nobody named is told by its place.
    @Test func placeOfAPhoto() {
        var clip = photo().picture; clip.kind = .clip
        var f = PlanMaker.film(pictures: [photo(), .init(picture: photo().picture, label: "Beach"), photo()])
        #expect(f.scenes.map { f.place(of: $0.id) } == ["Photo 1 of 3", nil, "Photo 3 of 3"])
        f.scenes.swapAt(0, 2); #expect(f.place(of: f.scenes[0].id) == "Photo 1 of 3")
        let both = PlanMaker.film(pictures: [photo(), .init(picture: clip)]), clips = PlanMaker.film(pictures: [.init(picture: clip)], origin: .clips)
        #expect(both.place(of: both.scenes[1].id) == "Scene 2 of 2"); #expect(clips.place(of: clips.scenes[0].id) == "Video 1 of 1")
        let idea = PlanMaker.film(idea: "My grandfather's radio shop"); #expect(idea.scenes.allSatisfy { idea.place(of: $0.id) == nil })
    }
    /// Every example under a film does something to it.
    @Test func examplesWork() {
        var made = Example.film(); made.stage = .made
        let silent = PlanMaker.film(pictures: (0..<12).map { _ in photo() }), tiny = PlanMaker.film(pictures: [photo(0.7), photo(0.7)], wish: .init(shape: .tall))
        for f in [made, silent, tiny] {
            let l = Asker.examples(for: f); #expect(l.count >= 4, "\(l)")
            for t in l { if case .change(let p) = Asker().read(t, film: f) { #expect(p.film != f) } else { Issue.record("“\(t)” does nothing") } }
        }
        print("EXAMPLES", Asker.examples(for: made), Asker.examples(for: silent), Asker.examples(for: tiny))
        #expect(!Asker.examples(for: silent).contains { $0.contains("voice") })
    }
}
