import Testing
@testable import StillwayKit
@Suite struct QuoteTests {
    @Test func freeUntilAsked() { #expect(Quote(Example.film()).isFree); #expect(Quote(PlanMaker.film(idea: "my dog")).total == 0) }
    @Test func addsUp() {
        var f = PlanMaker.film(idea: "my dog", wish: .init(length: 40)); let n = f.scenes.count
        for i in f.scenes.indices { f.scenes[i].wanted = Wanted(moving: i == 0) }
        f.scenes[1].words = String(repeating: "a", count: 1000); f.narrator.kind = .service(.elevenLabs, voice: "v", name: "V")
        let q = Quote(f), s = Double(Quote.seconds(f.scenes[0], f))
        #expect(abs(q.total - (Double(n) * 0.04 + s * 0.084 + 0.08)) < 0.003); #expect(q.services == [.fal, .elevenLabs]); #expect(q.price(of: f.scenes[2].id) == 0.04)
        f.scenes[1].spoken = Spoken(file: "x", length: 1, made: Quote.voiceKey(f.scenes[1].words, .elevenLabs, "v")); #expect(Quote(f).sum(.voice) == 0)
    }
    @Test func describing() {
        var f = Example.film(); f.scenes[1].wanted = Wanted(ask: "A man drinking tea by a window"); f.style = "Watercolor"
        let t = Describer.picture(f.scenes[1], f, people: Example.people, places: Example.places); #expect(t.hasPrefix("A man drinking tea by a window. Arjun: ") && t.contains("watercolor") && !t.contains(".."))
    }
}
