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
