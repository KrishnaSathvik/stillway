import Foundation
import FoundationModels
import StillwayKit

/// Apple's language model, on iPhones that have it. Everything it writes stays on the phone.
enum Author {
    static var isHere: Bool { if pretendHere { return true }; if pretendMissing { return false }; return SystemLanguageModel.default.isAvailable && SystemLanguageModel.default.supportsLocale() }
    static var pretendMissing = false
    /// Only while testing on a Mac that has no writer: plays one, with words written beforehand.
    static var pretendHere = false
    /// Why it can't write, in a sentence. Nil when it can.
    static var whyNot: String? {
        switch SystemLanguageModel.default.availability {
        case .available: nil
        case .unavailable(.appleIntelligenceNotEnabled): "Stillway can write your film’s words for you when Apple Intelligence is on. Turn it on in the iPhone’s Settings. Without it you write them yourself, and everything else works."
        case .unavailable(.modelNotReady): "Stillway will be able to write your film’s words for you once Apple Intelligence is ready on this iPhone. It may still be downloading. Until then you write them yourself, and everything else works."
        default: "This iPhone can’t write your film’s words for you. You write them yourself, and everything else works."
        }
    }

    @Generable struct Draft {
        @Guide(description: "A title of two to five words. No quotation marks.") var title: String
        @Guide(description: "What the film is about, in two short sentences.") var story: String
        @Guide(description: "The scenes, in order.") var scenes: [Part]
    }
    @Generable struct Part {
        @Guide(description: "A plain name for the scene, one to three words.") var name: String
        @Guide(description: "What the picture shows, one short sentence. Something a person could photograph.") var see: String
        @Guide(description: "What the narrator says here: one or two short spoken sentences.") var words: String
    }
    @Generable struct Lines { @Guide(description: "The new words for each scene, in the same order. Keep the same number of scenes.") var words: [String] }
    @Generable struct Plain { @Guide(description: "The request said again with only the commands given. Empty if none fits.") var request: String }

    static let voice = """
    You write short films for ordinary people. Write the way people talk: short sentences, plain words, concrete details. \
    Never use clichés, questions to the audience, hashtags or grand statements. Use only facts the person gave; where a detail is missing, stay general instead of inventing names, dates or places. \
    Begin in the middle of things. End on a small, true moment.
    """

    static func film(idea text: String, wish: PlanMaker.Wish) async throws -> Film {
        // The built-in plan sets the length, shape and number of scenes; the words come from here.
        var film = PlanMaker.film(idea: text, wish: wish)
        #if DEBUG
        if pretendHere {
            try await Task.sleep(for: .seconds(1.2))
            let lines = ["My grandfather had a small radio shop.", "It was one room, with the door always open.", "People brought him what others had given up on.", "He listened first. Then he opened it.", "There was tea, and there was always a song.", "He never threw a part away.", "I sat next to him and held the screws.", "Some days nobody came. He opened anyway.", "He taught me to be patient with broken things.", "I still have his smallest screwdriver.", "Thank you, for all of it."]
            for i in film.scenes.indices { film.scenes[i].words = lines[i == film.scenes.count - 1 ? lines.count - 1 : min(i, lines.count - 2)]; film.scenes[i].length = nil; film.scenes[i].ask = nil }
            return film
        }
        #endif
        let length = film.wantedLength ?? 60, n = film.scenes.count, each = max(6, Int(length * 2.1 / Double(n)))
        let s = LanguageModelSession(instructions: voice)
        let d = try await s.respond(to: "Write a film of exactly \(n) scenes, about \(each) spoken words in each scene. The person’s idea: \(text.prefix(1500))", generating: Draft.self, options: GenerationOptions(temperature: 0.8)).content
        guard d.scenes.count >= 2 else { throw CocoaError(.coderInvalidValue) }
        let moves = film.scenes.map(\.move)
        film.scenes = d.scenes.prefix(n + 2).enumerated().map { i, p in var s = Scene(name: p.name.trimmed.isEmpty ? "Scene \(i + 1)" : p.name.trimmed, words: p.words.trimmed, see: p.see.trimmed); s.move = moves[i % moves.count]; return s }
        PlanMaker.unique(&film.scenes)
        film.story = d.story.trimmed
        if !d.title.trimmed.isEmpty { film.title = d.title.trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”")); film.opening = TitleCard(film.title) }
        PlanMaker.fit(&film, to: length)
        return film
    }

    /// New words for some scenes. Names and facts stay.
    static func rewrite(_ film: Film, _ ids: [Scene.ID], ask: String) async throws -> Film {
        let list = film.scenes.filter { ids.contains($0.id) }
        let s = LanguageModelSession(instructions: voice)
        let a = try await s.respond(to: "The film is about: \(film.story)\nChange the narration like this: \(ask)\nThe scenes now:\n" + list.enumerated().map { "\($0 + 1). \($1.name): \($1.words.isEmpty ? "(no words yet; the picture shows \($1.see))" : $1.words)" }.joined(separator: "\n"), generating: Lines.self).content
        guard a.words.count == list.count else { throw CocoaError(.coderInvalidValue) }
        var f = film
        for (s, w) in zip(list, a.words) where !w.trimmed.isEmpty && !s.locked { f[s.id]?.words = w.trimmed; f[s.id]?.spoken = nil; f[s.id]?.length = nil }
        return f
    }

    /// Unusual wording said again in words the change box knows.
    static func plainly(_ ask: String, film: Film) async -> String? {
        let s = LanguageModelSession(instructions: """
        You turn a request about a film into one of these commands, or leave it empty when none fits. Commands: make it N seconds; shorter; longer; warmer; cooler; brighter; darker; softer; more colorful; faded; old film; black and white; \
        calmer voice; faster voice; deeper voice; different voice; no voice; happier music; sadder music; louder music; quieter music; no music; captions on; captions off; bigger captions; make it tall; make it wide; make it square; \
        remove the pauses; hold the pictures still; move more; take out scene N; make scene N longer. A command may end with a scene, like: warmer in scene 3. The scenes: \(film.scenes.enumerated().map { "\($0 + 1) \($1.name)" }.joined(separator: ", ")).
        """)
        guard let r = try? await s.respond(to: String(ask.prefix(300)), generating: Plain.self).content.request.trimmed, !r.isEmpty else { return nil }
        return r
    }

    /// A title, a description and tags for posting.
    @Generable struct Post { @Guide(description: "A title under 60 letters") var title: String; @Guide(description: "Two or three plain sentences") var text: String }
    static func post(_ film: Film) async throws -> (String, String) {
        let s = LanguageModelSession(instructions: voice)
        let p = try await s.respond(to: "Write a title and a short description to post this film with. Story: \(film.story) Narration: \(film.scenes.map(\.words).joined(separator: " ").prefix(2500))", generating: Post.self).content
        return (p.title.trimmed, p.text.trimmed)
    }
}
