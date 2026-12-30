import PhotosUI
import StillwayKit
import SwiftUI

/// All scenes at once, what they need, and the one next step.
struct PlanScreen: View {
    @Environment(Studio.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var still
    let film: Film
    @State private var picking = false
    @State private var items: [PhotosPickerItem] = []
    @State private var bringing: (Int, Int)?
    @State private var missed: Int?
    @State private var offset: CGFloat = 0
    @State private var width: CGFloat = UIScreen.main.bounds.width
    @State private var lampWidth: CGFloat = 150
    @State private var lit: CGFloat = 0
    @State private var sheet: Ask?
    @State private var open = false
    enum Ask: Identifiable { case story, shape, length, limit, pictures, send; var id: Self { self } }

    var quote: Quote { studio.quote(film) }
    var empty: [Scene] { film.unfilled }
    var step: Step { film.next }
    /// Scenes nobody has said anything about yet.
    var unsaid: [Scene] { film.scenes.filter { !$0.hasWords && $0.spoken == nil } }
    var length: Double { Timing(film).length }

    var body: some View {
        Page(film.title, back: { studio.path.removeLast(studio.path.count) }) {
            VStack(alignment: .leading, spacing: 0) {
                Steps(all: film.steps, now: step, done: film.isDone)
                Headline(one: head.0, two: head.1, size: .big).padding(.top, 18).accessibilityIdentifier("plan-headline")
                if step == .film, !film.speaks { HStack(alignment: .firstTextBaseline, spacing: 9) { Dot(.change); Text(film.scenes.contains(where: \.keepsClipSound) ? "No voice is added. You hear your videos and the music." : "Nobody speaks in this film. It’s only pictures and music.").font(.body2).foregroundStyle(Color.ink).fixedSize(horizontal: false, vertical: true) }.padding(.top, 12).accessibilityElement(children: .combine).accessibilityIdentifier("no-words-yet") }
                else if let note { Text(note).font(.body2).foregroundStyle(Color.quiet).lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(.top, 12) }
            }.sides()
            fan.padding(.top, Self.small ? 14 : 20)
            rows.sides().padding(.top, Self.small ? 6 : 14)
        } trail: {
            Menu { Button("Order of scenes") { studio.go(.order(film.id)) }; Button("Add a scene") { addScene() }; Button("Name and description") { sheet = .story }; Divider(); Button("Move to trash", role: .destructive) { studio.path = []; studio.trash(film.id) } } label: { Icon("ellipsis", 18).frame(width: 44, height: 44) }.accessibilityLabel("More").accessibilityIdentifier("more").padding(.trailing, -12)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .photosPicker(isPresented: $picking, selection: $items, maxSelectionCount: max(empty.count, 1) + 20, selectionBehavior: .ordered, matching: .any(of: [.images, .videos]))
        .onChange(of: items) { if !$1.isEmpty { bring($1) } }
        .sheet(item: $sheet) { w in
            switch w {
            case .story: StorySheet(film: film)
            case .shape: ShapeSheet(shape: Binding(get: { film.shape }, set: { v in studio.change(film.id, "Change the shape") { $0.shape = v } }))
            case .length: LengthSheet(length: Binding(get: { film.wantedLength }, set: { v in studio.change(film.id, "Change the length") { PlanMaker.change(length: v, of: &$0) }; tooLong(v) }))
            case .limit: LimitSheet(limit: Binding(get: { film.limit }, set: { v in studio.change(film.id, "Change the most it may cost") { $0.limit = v } }))
            case .pictures: PicturesSheet(film: film) { words() }
            case .send: SendSheet(film: film, quote: quote) { studio.go(.making(film.id)) }
            }
        }
        .alert(missed == 1 ? "One photo couldn’t be read." : "\(missed ?? 0) photos couldn’t be read.", isPresented: Binding(get: { missed != nil }, set: { if !$0 { missed = nil } })) { Button("OK") {} } message: { Text("They may still be in iCloud. Open them in Photos first, then add them again.") }
        .onAppear { if let d = Demo.sheet { let all: [String: Ask] = ["story": .story, "shape": .shape, "length": .length, "limit": .limit, "pictures": .pictures, "send": .send]; sheet = all[d]; if d == "more" { open = true } }; withAnimation(still ? nil : .smooth(duration: 0.8).delay(0.15)) { lit = 1 } }
    }

    // MARK: What to do now, in words

    var count: String { Say.count(film.scenes.count, film.origin == .photos ? (film.scenes.contains { $0.picture?.kind == .clip } ? "scene" : "photo") : film.origin == .clips ? "video" : "scene") }
    var head: (String, String) {
        switch step {
        case .story:
            if unsaid.isEmpty { return ("Your story is written.", "Read it, then continue.") }
            if film.hasWords { return ("\(count).", "\(Say.count(unsaid.count, "question")) left.") }
            return ("\(count).", film.origin == .idea ? "First, tell the story." : "Now tell the story.")
        case .photos: return ("\(count).", film.scenes.count == empty.count ? "Now a photo for each." : "\(Say.count(empty.count, "photo")) to go.")
        case .film: return ("\(count), \(Say.spelled(length)).", quote.isFree ? "Ready to make, and free." : "\(Say.money(quote.total)) to make.")
        }
    }
    var note: String? {
        switch step {
        case .story:
            if unsaid.isEmpty { return film.scenes.allSatisfy { $0.ask == nil } ? "Written on your iPhone from your idea. Change anything that isn’t true." : "Every question has an answer." }
            if film.hasWords { return "Continue where you stopped, or finish it as it is." }
            return film.origin == .idea ? "\(Say.count(unsaid.count, "short question")). A voice reads your answers in the film." : "Say a line about any of them. A voice reads it in the film."
        case .photos: return "Videos work too. The first one you tap goes in the first scene."
        case .film: return film.wordsOnly == true && !film.emptyScenes.isEmpty ? "Your words show in white on black, with a voice and music." : film.narrator.kind == .own ? "You tell it, in your own voice." : film.speaks ? "The iPhone’s voice reads your story. You can change everything afterwards." : nil
        }
    }

    // MARK: The lamp and its rays

    var widths: [CGFloat] { let t = Timing(film); return t.slots.map { min(176, max(92, CGFloat($0.length) * 9.5 + 40)) } }
    var targets: Set<Scene.ID> { Set((step == .film ? film.scenes : step == .photos ? empty : unsaid.isEmpty ? film.scenes : unsaid).map(\.id)) }
    /// On the smallest iPhones the cards are lower, so the rows under them can be seen without scrolling.
    static var small: Bool { UIScreen.main.bounds.height < 740 }
    var fan: some View {
        let ws = widths, gap: CGFloat = 7, cardTop: CGFloat = Self.small ? 106 : 152, tall: CGFloat = Self.small ? 126 : 196
        var xs: [CGFloat] = [], x: CGFloat = 20
        for w in ws { xs.append(x + w / 2); x += w + gap }
        let to = zip(film.scenes, xs).filter { targets.contains($0.0.id) }.map { CGPoint(x: $0.1 - offset, y: cardTop - 13) }.filter { $0.x > -260 && $0.x < width + 260 }
        return ZStack(alignment: .top) {
            Rays(from: CGPoint(x: width / 2, y: 52), to: to, grown: lit, spread: min(90, lampWidth - 66)).frame(height: cardTop)
            lamp.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { lampWidth = max(80, $0) }
            ScrollViewReader { reader in ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: gap) {
                    ForEach(Array(film.scenes.enumerated()), id: \.element.id) { i, s in
                        Button { studio.go(.scene(film.id, s.id)) } label: {
                            VStack(alignment: .leading, spacing: 9) {
                                SceneCard(scene: s, film: film, tells: true).frame(width: ws[i], height: tall)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(s.name).font(.small).foregroundStyle(Color.ink).lineLimit(1)
                                    Text(price(s)).font(.tiny).monospacedDigit().foregroundStyle(Color.quiet)
                                }
                            }.frame(width: ws[i], alignment: .leading)
                        }.buttonStyle(Bare()).accessibilityLabel("Scene \(i + 1), \(s.name). \(s.picture == nil ? "Needs a picture." : "") \(price(s))").accessibilityIdentifier("scene-\(i + 1)")
                    }
                    Button { addScene() } label: { VStack(alignment: .leading, spacing: 9) { RoundedRectangle(cornerRadius: 6).fill(Color.wash).frame(width: 74, height: tall).overlay { Icon("plus", 17, .light).foregroundStyle(Color.quiet) }; Text("Add").font(.small).foregroundStyle(Color.quiet) } }.buttonStyle(Bare()).accessibilityLabel("Add a scene")
                }.padding(.horizontal, 20)
            }.scrollIndicators(.hidden).padding(.top, cardTop).onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x + $0.contentInsets.leading } action: { offset = $1 }
                // The first scene that needs something is in view.
                .onAppear { show(reader, 0.25) }.onChange(of: targets) { show(reader, 0) }
            }
        }
    }
    func show(_ r: ScrollViewProxy, _ wait: Double) {
        guard let first = film.scenes.firstIndex(where: { targets.contains($0.id) }) else { return }
        Task { try? await Task.sleep(for: .seconds(wait)); withAnimation(still || wait > 0 ? nil : .smooth(duration: 0.4)) { r.scrollTo(film.scenes[max(0, first - 1)].id, anchor: first < 2 ? .trailing : .leading) } }
    }
    func price(_ s: Scene) -> String {
        if step == .photos, empty.contains(where: { $0.id == s.id }) { return "Needs a photo" }
        if step == .story, !s.hasWords, s.spoken == nil { return "No words yet" }
        let p = quote.price(of: s.id); return p > 0 ? Say.money(p) : Say.clock(Timing(film)[s.id]?.length ?? 0)
    }

    @ViewBuilder var lamp: some View {
        if let b = bringing { Button {} label: { HStack(spacing: 10) { ProgressView().tint(.quiet); Text("\(b.0) of \(b.1) photos") } }.buttonStyle(Lamp()).disabled(true) }
        else if step == .story { Button(unsaid.isEmpty ? "Read the story" : film.hasWords ? "Next question" : "Tell the story") { tell() }.buttonStyle(Lamp()).accessibilityIdentifier("tell") }
        else if step == .photos { Button("Add \(Say.number(empty.count, "photo"))") { picking = true }.buttonStyle(Lamp()).accessibilityIdentifier("add-photos") }
        else { Button(quote.isFree ? "Make the film" : "Make the film for \(Say.money(quote.total))") { make() }.buttonStyle(Lamp()).accessibilityIdentifier("make") }
    }

    /// To the first question without an answer, or to the whole story when it's already written.
    func tell() { if let i = film.scenes.firstIndex(where: { !$0.hasWords && $0.spoken == nil }) { studio.go(.answer(film.id, i)) } else { studio.go(.words(film.id)) } }
    func told() { withAnimation(.smooth(duration: 0.3)) { studio.change(film.id, film.hasWords ? "Finish the story" : "Continue without words") { $0.told = true } } }
    /// A film of words needs some. Without any, the questions come first.
    func words() {
        let wrote = film.speaks; var gone = 0
        withAnimation(.smooth(duration: 0.3)) { studio.change(film.id, "Use words only") { $0.wordsOnly = true; gone = $0.useWordsOnly() } }
        if !wrote { if film.hasWords { studio.go(.narrator(film.id)) } else { studio.go(.answer(film.id, 0)) } }
        else if gone > 0 { studio.note = .init(text: "\(Say.count(gone, "scene")) without words or a photo \(gone == 1 ? "is" : "are") left out.", action: "Undo", film: film.id) }
    }
    /// The voice can't be cut short. Says so when a length can't be reached.
    func tooLong(_ v: Double?) { guard let v, let f = studio[film.id] else { return }; let l = Timing(f).length; if l > v + 1 { studio.note = .init(text: "The words need \(Say.length(l)). Shorten them to go lower.") } }
    func make() {
        if film.wordsOnly == true { studio.change(film.id, "Use words only") { _ = $0.useWordsOnly() } }
        if !quote.isFree { sheet = .send; return }
        studio.making(film.id).forget(); studio.go(.making(film.id))
    }
    func bring(_ list: [PhotosPickerItem]) {
        items = []; bringing = (0, list.count)
        Task {
            let r = await PhotosIn.bring(list, into: film.id, shelf: studio.shelf) { bringing = ($0, list.count) }
            // A longer video starts at its liveliest moment.
            var from: [String: Double] = [:]
            for p in r.got.map(\.picture) where p.kind == .clip { if let l = p.clipLength, let u = Files(shelf: studio.shelf, film: film.id).url(p.file) { from[p.file] = await PhotosIn.bestMoment(u, length: l, want: min(l, 6)) } }
            studio.change(film.id, "Add photos") { f in
                PlanMaker.fill(&f, with: r.got, extras: true)
                for i in f.scenes.indices { if let n = f.scenes[i].picture?.file, let t = from[n] { f.scenes[i].clipStart = t } }
            }
            bringing = nil; if r.failed > 0 { missed = r.failed }
        }
    }
    func addScene() {
        let s = Scene(name: "New scene", ask: "What happens here?", length: 5)
        studio.change(film.id, "Add a scene") { $0.scenes.append(s) }; studio.go(.scene(film.id, s.id))
    }

    // MARK: Everything else about the film

    var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch step {
            case .story:
                if !unsaid.isEmpty { Row(film.hasWords ? "Skip the rest" : "No words, just pictures and music") { told() }.accessibilityIdentifier("skip-story") }
            case .photos: Row(empty.count == film.scenes.count ? "No photos?" : "Not enough photos?", "Other ways") { sheet = .pictures }.accessibilityIdentifier("no-photos")
            case .film: EmptyView()
            }
            if step != .story || film.hasWords { Row("Story", film.hasWords ? "Read or change it" : film.speaks ? "Your recording" : "Add words") { studio.go(film.hasWords || film.speaks ? .words(film.id) : .answer(film.id, 0)) }.accessibilityIdentifier("story-row") }
            More(title: "More choices", detail: "Voice, music, length", open: $open) {
            Row("Voice", VoiceScreen.name(film)) { studio.go(.narrator(film.id)) }
            Row("Music", MusicScreen.name(film)) { studio.go(.music(film.id)) }
            Row("Length", Say.length(length)) { sheet = .length }.accessibilityIdentifier("choose-length")
            Row("Shape", film.shape.name) { sheet = .shape }.accessibilityIdentifier("choose-shape")
            if studio.painter != nil, empty.isEmpty { Row("How AI pictures look", film.style ?? "Like a photo") { sheet = .pictures }.accessibilityIdentifier("made-pictures") }
            if studio.painter != nil { Row("Spend at most", film.limit.map(Say.money) ?? "No limit") { sheet = .limit } }
            }
            if !quote.isFree { VStack(alignment: .leading, spacing: 6) { ForEach(Good.allCases.filter { quote.sum($0) > 0 }, id: \.self) { g in HStack { Text(g.name + (quote.lines.filter { $0.good == g }.count > 1 && g != .voice ? "s" : "")); Spacer(); Text(Say.money(quote.sum(g))).monospacedDigit() } } }.font(.small).foregroundStyle(Color.quiet).padding(.top, 16) }
        }
    }
}

struct StorySheet: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let film: Film
    @State private var title = ""
    @State private var story = ""
    var body: some View {
        Sheet("Name and description") {
            WriteBox(text: $title, hint: "Name", lines: 1...2).accessibilityIdentifier("film-name")
            WriteBox(text: $story, hint: "What is it about?", lines: 3...8, font: .body2).padding(.top, 10)
            if !film.idea.isEmpty, film.idea != story, film.origin == .idea { Aside("You wrote: “\(film.idea)”").padding(.top, 14) }
            Button("Done") { studio.change(film.id, "Change the name and story") { f in if !title.trimmed.isEmpty { if f.opening?.text == f.title { f.opening?.text = title.trimmed }; f.title = title.trimmed }; f.story = story.trimmed }; dismiss() }.buttonStyle(Lamp(wide: true)).padding(.top, 20)
        }.onAppear { title = film.title; story = film.story }
    }
}

/// How scenes without a photo get one. Honest about what the phone can't do alone.
struct PicturesSheet: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let film: Film
    let words: () -> Void
    var body: some View {
        let missing = film.scenes.filter { $0.picture == nil }, wanted = film.scenes.filter { $0.wanted?.picture == true }
        if let p = studio.painter {
            Sheet(missing.isEmpty ? "How AI pictures look" : "No photos for this?", "You pay \(p.name) directly for each one.") {
                if !missing.isEmpty {
                    Way(wanted.isEmpty ? "Let AI make \(missing.count == 1 ? "it" : "all \(missing.count)")" : "No AI pictures after all", wanted.isEmpty ? "About \(Say.money(Double(missing.count) * (studio.book.price(.picture, from: p) ?? 0))). You see the exact price before you say yes." : "Go back to your own pictures.", "sparkle") {
                        studio.change(film.id, wanted.isEmpty ? "Make the missing pictures" : "Use my own pictures") { f in for i in f.scenes.indices where f.scenes[i].picture == nil { f.scenes[i].wanted = wanted.isEmpty ? Wanted(from: p) : nil } }; dismiss()
                    }.accessibilityIdentifier("make-missing")
                    again
                    useWords
                }
                Section2("How they look")
                ForEach(Describer.styles, id: \.name) { s in Pick(s.name, on: (film.style ?? "Like a photo") == s.name) { studio.change(film.id, "Change how AI pictures look") { $0.style = s.name == "Like a photo" ? nil : s.name } } }
            }
        } else {
            Sheet(missing.count == film.scenes.count ? "No photos for this?" : "Not enough photos?", "You can still make it.") {
                again
                useWords
                Way("Take new ones", "Each scene says what to photograph. Take it with your Camera, then add it here.", "camera") { dismiss(); if let s = missing.first { studio.go(.scene(film.id, s.id)) } }.accessibilityIdentifier("take-new")
                Way("Let AI make them", "This one costs money: about 4 cents a picture, paid to another company.", "sparkle") { dismiss(); studio.go(.services) }.accessibilityIdentifier("connect-service")
            }
        }
    }
    /// With a few photos in, they can take turns.
    @ViewBuilder var again: some View {
        let have = film.scenes.filter { $0.picture != nil }.count
        if have > 0 { Way("Use the \(have == 1 ? "one" : "\(have)") you have", have == 1 ? "It shows in every scene." : "They take turns until every scene has one.", "photo.on.rectangle") { studio.change(film.id, "Use the photos again") { $0.reusePhotos() }; dismiss() }.accessibilityIdentifier("reuse-photos") }
    }
    var useWords: some View { Way("Use words only", film.hasWords ? "Your story in white letters on black, with the voice and music." : "Write a few lines. They show in white letters on black, with a voice and music.", "text.alignleft") { dismiss(); words() }.accessibilityIdentifier("words-only") }
}

/// The question before anything leaves the phone or costs money: what goes where, and for how much.
struct SendSheet: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let film: Film, quote: Quote
    var words = "Make the film"
    let go: () -> Void
    var verdict: Wallet.Verdict { studio.wallet.check(quote.total, film: film.id, filmLimit: film.limit) }
    var photos: Bool { quote.lines.contains { $0.good == .moving } || film.scenes.contains { s in s.wanted?.picture == true && !studio.likeness(s).isEmpty } }
    var body: some View {
        if case .over(let l, let by, let left) = verdict {
            Sheet("That’s \(Say.money(by)) too much.", "It costs \(Say.money(quote.total)) and \(left > 0 ? "\(Say.money(left)) is" : "nothing is") left of \(l.name).") {
                Aside("Make fewer pictures, use your own photos for some scenes, or change the limit.")
                Button("Change the limits") { dismiss(); studio.go(.spending) }.buttonStyle(Lamp(wide: true)).padding(.top, 22)
            }
        } else if !studio.online {
            Sheet("You’re offline.", "AI pictures and voices need the internet.") { Button("OK") { dismiss() }.buttonStyle(Lamp(wide: true)).padding(.top, 8) }
        } else {
            Sheet("\(Say.money(quote.total)) with \(Say.list(quote.services.map(\.name))).", "Is that OK?") {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(quote.services) { s in
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(s.name) gets").font(.small).foregroundStyle(Color.quiet)
                            Text(gets(s)).font(.body2).lineSpacing(3)
                        }
                    }
                    Aside("Stillway sends nothing else, and nothing to anyone else. What \(quote.services.count == 1 ? "that company does" : "those companies do") with it is in \(quote.services.count == 1 ? "its" : "their") own privacy policy. You can take this back in Settings, under Privacy.")
                    if case .fine(let left?) = verdict { Aside("Leaves \(Say.money(left)) of your limit.") }
                }.padding(.top, 2)
                Button("Send and make it for \(Say.money(quote.total))") {
                    for s in quote.services { studio.prefs.words[s.rawValue] = studio.prefs.words[s.rawValue] ?? Date(); if photos, s != .elevenLabs { studio.prefs.photos[s.rawValue] = studio.prefs.photos[s.rawValue] ?? Date() } }
                    let m = studio.making(film.id); m.forget(); m.allowed = quote.total; dismiss(); go()
                }.buttonStyle(Lamp(wide: true)).padding(.top, 22).accessibilityIdentifier("send")
                Button("Not now") { dismiss() }.buttonStyle(Words(color: .quiet)).frame(maxWidth: .infinity)
            }
        }
    }
    func gets(_ s: ServiceID) -> String {
        let n = quote.lines.filter { $0.service == s }
        var out: [String] = []
        if n.contains(where: { $0.good == .picture }) { out.append("the descriptions of \(Say.number(n.filter { $0.good == .picture }.count, "scene"))") }
        if n.contains(where: { $0.good == .moving }) { out.append("\(Say.number(n.filter { $0.good == .moving }.count, "picture")) to set in motion") }
        let faces = film.scenes.filter { $0.wanted?.picture == true && $0.wanted?.from == s }.flatMap(\.people)
        if !faces.isEmpty { out.append("your photos of \(Say.list(studio.people.filter { faces.contains($0.id) }.map(\.name)))") }
        if n.contains(where: { $0.good == .voice }) { out.append("the words the voice reads") }
        return Say.list(out).capitalizedFirst + "."
    }
}

// MARK: Your own words

/// One question at a time. Talking is as good as typing: the keyboard's microphone is right there.
struct AnswerScreen: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let film: Film
    @State var start: Int
    @State private var text = ""
    @FocusState private var typing: Bool
    var scenes: [Scene] { film.scenes }
    var s: Scene { scenes[min(start, scenes.count - 1)] }
    var body: some View {
        Page("Your story", back: { save(); dismiss() }) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) { ForEach(scenes.indices, id: \.self) { i in Capsule().fill(i == start ? Color.here : scenes[i].hasWords ? Color.ink : Color.line).frame(height: 3) } }.padding(.top, 10).accessibilityElement().accessibilityLabel("Question \(start + 1) of \(scenes.count)")
                HStack(spacing: 14) {
                    if s.picture != nil { SceneCard(scene: s, film: film, most: 400, plus: false).frame(width: 104, height: 74) }
                    Text("\(s.name), \(start + 1) of \(scenes.count)").font(.small).foregroundStyle(Color.quiet)
                }.padding(.top, 18)
                Headline(one: s.ask ?? "What do you want to say here?", size: .big).padding(.top, 6).id(s.id)
                WriteBox(text: $text, hint: "Say it the way you’d tell a friend", lines: (PlanScreen.small ? 2 : 3)...9).focused($typing).padding(.top, 18).accessibilityIdentifier("answer")
                let n = Timing.voiceLength(of: Scene(name: "", words: text))
                // With a photo above it, there's no room for this line on the smallest iPhones.
                if !PlanScreen.small || s.picture == nil { Aside(n > 0.5 ? "About \(Say.length(n)) when the voice reads it." : "One or two sentences. A voice reads them out.").padding(.top, 10).padding(.leading, 4) }
            }.sides()
        } trail: {
            if start + 1 < scenes.count { Button("Finish") { finish() }.buttonStyle(Words()).accessibilityIdentifier("finish-story") }
        } foot: {
            HStack(spacing: 10) {
                if start > 0 { Button { move(-1) } label: { Icon("arrow.left", 17) }.buttonStyle(Soft()).accessibilityLabel("Question before") }
                // Black once there's an answer. Skipping is possible, not suggested.
                let label = start + 1 < scenes.count ? (text.trimmed.isEmpty ? "Skip this one" : "Next") : "Done"
                if text.trimmed.isEmpty, start + 1 < scenes.count { Button(label) { move(1) }.buttonStyle(Ring(wide: true)).accessibilityIdentifier("next") }
                else { Button(label) { move(1) }.buttonStyle(Lamp(wide: true)).accessibilityIdentifier("next") }
            }
        }.onAppear { text = s.words; if !Demo.still { typing = true } }
    }
    func save() { let t = text.trimmed, id = s.id; if t != s.words { studio.change(film.id, "Write your own words") { $0.say(t, in: id) } } }
    /// Goes on to the next step. Without a single word it says so there, before anything is made.
    func finish() { save(); studio.change(film.id, "Finish the story") { $0.told = true }; dismiss() }
    func move(_ d: Int) { save(); if start + d >= scenes.count { finish(); return }; start += d; text = scenes[start].words }
}

/// Hold and drag. The number on the left is the scene's place.
struct OrderScreen: View {
    @Environment(Studio.self) private var studio
    let film: Film
    @State private var going: Scene?
    var body: some View {
        let t = Timing(film)
        VStack(spacing: 0) {
            Top(title: "Order of scenes", back: { studio.path.removeLast() }) { EmptyView() }
            List {
                Aside("Hold a scene and drag it. Swipe left to take one out.").listRowSeparator(.hidden).listRowBackground(Color.paper).listRowInsets(.init(top: 4, leading: 20, bottom: 12, trailing: 20))
                ForEach(Array(film.scenes.enumerated()), id: \.element.id) { i, s in
                    Button { studio.go(.scene(film.id, s.id)) } label: {
                        HStack(spacing: 14) {
                            Text("\(i + 1)").font(.small).monospacedDigit().foregroundStyle(Color.quiet).frame(width: 20, alignment: .leading)
                            SceneCard(scene: s, film: film, most: 220, corner: 4).frame(width: 66, height: 46)
                            VStack(alignment: .leading, spacing: 1) { Text(s.name).font(.body2).foregroundStyle(Color.ink).lineLimit(1); Text(s.words.isEmpty ? s.see : s.words).font(.tiny).foregroundStyle(Color.quiet).lineLimit(1) }
                            Spacer(minLength: 4)
                            Text(Say.clock(t.slots[i].length)).font(.tiny).monospacedDigit().foregroundStyle(Color.quiet)
                            Icon("line.3.horizontal", 14).foregroundStyle(Color.faint)
                        }.contentShape(Rectangle())
                    }.buttonStyle(Bare()).listRowInsets(.init(top: 9, leading: 20, bottom: 9, trailing: 20)).listRowSeparatorTint(.line).listRowBackground(Color.paper)
                        .swipeActions { Button("Take out", role: .destructive) { out(s) }.tint(.change) }.accessibilityIdentifier("order-\(i + 1)")
                }.onMove { from, to in studio.change(film.id, "Change the order") { $0.scenes.move(fromOffsets: from, toOffset: to) } }
            }.listStyle(.plain).scrollContentBackground(.hidden)
        }.background(Color.paper).toolbar(.hidden, for: .navigationBar)
    }
    func out(_ s: Scene) { guard film.scenes.count > 1 else { return }; studio.change(film.id, "Take out \(s.name)") { $0[s.id] = nil }; studio.note = .init(text: "\(s.name) is out.", action: "Undo", film: film.id) }
}

// MARK: Making

/// The light goes from scene to scene. Green means done.
struct MakingScreen: View {
    @Environment(Studio.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var still
    let film: Film
    let making: Making
    @State private var width: CGFloat = UIScreen.main.bounds.width
    var cols: Int { film.scenes.count > 24 ? 5 : film.scenes.count > 12 ? 4 : 3 }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Top(title: film.title, back: { making.stop(); studio.path.removeLast() }) { EmptyView() }
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: head.0, two: head.1, size: .big).padding(.top, 8)
                if case .failed(let why) = making.state { Text(why).font(.body2).foregroundStyle(Color.quiet).padding(.top, 12).fixedSize(horizontal: false, vertical: true) }
            }.sides()
            board.padding(.top, 26)
            Spacer(minLength: 0)
            foot.sides().padding(.bottom, 12)
        }.background(Color.paper).toolbar(.hidden, for: .navigationBar).navigationBarBackButtonHidden()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onAppear { if making.state == .idle || making.state == .stopped { making.start() }; UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: making.state) { if $1 == .done { UINotificationFeedbackGenerator().notificationOccurred(.success); Task { try? await Task.sleep(for: .seconds(0.9)); if studio.path.last == .making(film.id) { studio.path = [.film(film.id)] } } } }
    }
    var head: (String, String) {
        switch making.state {
        case .idle, .working: ("Making your film.", making.now.isEmpty ? "One moment." : making.now + ".")
        case .done: ("It’s ready.", "Here it comes.")
        case .stopped: ("Stopped.", "Nothing is lost.")
        case .failed: ("Almost.", "\(Say.count(making.doneCount, "scene")) \(making.doneCount == 1 ? "is" : "are") done.")
        }
    }
    /// A small lamp at the top, a grid of scenes, and a ray to the one being made.
    var board: some View {
        let gap: CGFloat = 8, w = (width - 40 - gap * CGFloat(cols - 1)) / CGFloat(cols), h = w * (film.shape == .tall ? 1.3 : 0.8), row = h + 24, top: CGFloat = 64
        func mid(_ i: Int) -> CGPoint { CGPoint(x: 20 + CGFloat(i % cols) * (w + gap) + w / 2, y: top + CGFloat(i / cols) * row) }
        let now = film.scenes.firstIndex { making.steps[$0.id] == .working }
        return ScrollView {
            ZStack(alignment: .topLeading) {
                // Behind the pictures, so nothing finished is painted over.
                if let now { Beamlet(from: CGPoint(x: width / 2, y: 20), to: CGPoint(x: mid(now).x, y: mid(now).y), half: w / 2).animation(still ? nil : .smooth(duration: 0.35), value: now) }
                ForEach(Array(film.scenes.enumerated()), id: \.element.id) { i, s in
                    let step = making.steps[s.id] ?? .waiting
                    VStack(alignment: .leading, spacing: 0) {
                        SceneCard(scene: s, film: film, most: 360, plus: false).frame(width: w, height: h).opacity(step == .done || step == .working ? 1 : 0.32).background(Color.paper, in: RoundedRectangle(cornerRadius: 6)).overlay { if s.picture == nil, !(s.hasWords && film.wordsOnly == true) { Text(s.name).font(.tiny).foregroundStyle(Color.quiet).padding(8).multilineTextAlignment(.center) } }
                        Dot(step == .done ? .done : step == .working ? .change : isBad(step) ? .change : .line, 6).padding(.top, 7).frame(maxWidth: .infinity)
                    }.frame(width: w).offset(x: mid(i).x - w / 2, y: mid(i).y).animation(still ? nil : .easeOut(duration: 0.3), value: step)
                        .accessibilityElement().accessibilityLabel("\(s.name), \(step == .done ? "done" : step == .working ? "being made" : isBad(step) ? "didn’t work" : "waiting")")
                }
                Capsule().fill(Color.ink).frame(width: 92, height: 40).overlay { Text(making.state == .done ? "Done" : "\(Int(making.part * 100))%").font(.smallStrong).monospacedDigit().foregroundStyle(Color.paper).contentTransition(.numericText()) }.position(x: width / 2, y: 20)
            }.frame(width: width, height: top + CGFloat((film.scenes.count + cols - 1) / cols) * row + 10, alignment: .topLeading)
        }.scrollBounceBehavior(.basedOnSize).mask { VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 28) } }
    }
    func isBad(_ s: Making.Step) -> Bool { if case .failed = s { true } else { false } }
    @ViewBuilder var foot: some View {
        switch making.state {
        case .failed: VStack(spacing: 4) { Button("Try again") { making.again() }.buttonStyle(Lamp(wide: true)).accessibilityIdentifier("again"); if !making.failed.isEmpty { Button("Continue without \(making.failed.count == 1 ? "it" : "them")") { making.skip() }.buttonStyle(Words(color: .quiet)) } }
        case .stopped: Button("Continue") { making.again() }.buttonStyle(Lamp(wide: true))
        case .done: EmptyView()
        default: Button("Stop") { making.stop(); studio.path.removeLast() }.buttonStyle(Words(color: .quiet)).frame(maxWidth: .infinity)
        }
    }
}
/// A narrow cone of light onto one scene.
struct Beamlet: View, Animatable {
    let from: CGPoint; var to: CGPoint; let half: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> { get { .init(to.x, to.y) } set { to = CGPoint(x: newValue.first, y: newValue.second) } }
    var body: some View {
        Canvas { c, _ in
            var p = Path(); p.move(to: .init(x: from.x - 12, y: from.y)); p.addLine(to: .init(x: to.x - half, y: to.y)); p.addLine(to: .init(x: to.x + half, y: to.y)); p.addLine(to: .init(x: from.x + 12, y: from.y)); p.closeSubpath()
            c.fill(p, with: .linearGradient(Gradient(colors: [.change.opacity(0.34), .change.opacity(0.08)]), startPoint: from, endPoint: CGPoint(x: from.x, y: to.y)))
            for k in [-1.0, 1.0] { var l = Path(); l.move(to: .init(x: from.x + 12 * k, y: from.y)); l.addLine(to: .init(x: to.x + half * k, y: to.y)); c.stroke(l, with: .color(.change), lineWidth: 1) }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
