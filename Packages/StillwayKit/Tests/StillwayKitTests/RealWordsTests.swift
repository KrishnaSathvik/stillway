import Foundation
import Testing
@testable import StillwayKit

/// Sentences the way people really write them.
struct RealWordsTests {
    let film = Example.film()
    var asker: Asker { Asker(voices: [], people: Example.people, places: Example.places, current: film.scenes[2].id) }

    @Test func exceptMeansEverythingElse() throws {
        guard case .change(let p) = asker.read("make it black and white except the ending", film: film) else { Issue.record(); return }
        #expect(p.scenes.count == 10); #expect(p.film.scenes[0].look == .blackWhite); #expect(p.film.scenes[11].look != .blackWhite); #expect(p.film.look == .natural)
        guard case .change(let q) = asker.read("brighter but not scene 4", film: film) else { Issue.record(); return }
        #expect(q.scenes.count == 11 && !q.scenes.contains(film.scenes[3].id))
    }
    @Test func aLengthThatCantBeReachedOffersAShorterVersion() {
        #expect(asker.read("make it 30 seconds", film: film) == .open(.cut(30), say: "Make a version of 30 seconds"))
        guard case .change(let p) = asker.read("make it 2 minutes", film: film) else { Issue.record(); return }
        #expect(abs(Timing(p.film).length - 120) < 1)
    }
    @Test func biggerText() { guard case .change(let p) = asker.read("make the text bigger", film: film) else { Issue.record(); return }; #expect(p.film.captions.size == .large) }
    @Test func aFilmIsCalledWhatItsAbout() {
        for (idea, title) in [("Create a three-minute emotional short film about an Indian man living in America who misses his childhood friends. Keep it under $15.", "Childhood Friends"), ("A film about my grandfather’s radio shop", "Grandfather’s Radio Shop"), ("How to make my mother's biryani in 30 seconds", "How to Make My Mother's Biryani"), ("The history of the zipper in 45 seconds", "History of the Zipper")] { #expect(PlanMaker.film(idea: idea).title.lowercased() == title.lowercased()) }
    }
    @Test func theStoryLeavesOutLengthAndMoney() {
        let f = PlanMaker.film(idea: "A film about my friends, 3 minutes, under $15"); #expect(f.story == "A film about my friends."); #expect(f.limit == 15); #expect(abs(Timing(f).length - 180) < 6)
        #expect(PlanMaker.film(idea: "Happy birthday Priya, she turns 30").story == "Happy birthday Priya, she turns 30.")
    }
    @Test func questionsFitTheStory() {
        #expect(!PlanMaker.film(idea: "My daughter's first year").scenes.contains { $0.name == "At work" })
        #expect(PlanMaker.film(idea: "Why the sky is blue, explained for kids").scenes.first?.name == "The question")
    }
}
