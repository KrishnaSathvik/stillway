import AVFoundation
import StillwayKit
import SwiftUI
import UniformTypeIdentifiers

/// Who tells the story.
struct VoiceScreen: View {
    @Environment(Studio.self) private var studio
    let film: Film
    @State private var voices: [Asker.Voice] = []
    @State private var talk = AVSpeechSynthesizer()
    @State private var pace = 1.0
    @State private var pitch = 1.0
    @State private var mine: [ServiceVoice] = []
    @State private var sample: AVPlayer?
    @State private var saying = false
    @State private var send: Film?
    @State private var trouble: String?

    static func name(_ f: Film) -> String { switch f.narrator.kind { case .phone(let id): PhoneVoices.name(id); case .own: "Your own"; case .service(_, _, let n): n; case .silent: "None" } }
    func pick(_ k: Narrator.Kind, _ what: String) { studio.change(film.id, what) { $0.narrator.kind = k } }
    var phone: String? { if case .phone(let id) = film.narrator.kind { return id }; return nil }

    var body: some View {
        Page("Voice") {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: "Who tells it?", two: "Tap to hear them.", size: .big).padding(.top, 8).padding(.bottom, 12)
                people
                if voices.allSatisfy({ $0.quality < 2 }) { Aside("More natural voices are free. In the iPhone’s Settings, open Accessibility, then Read & Speak, then Voices.").padding(.top, 14) }
                if speaks { how }
                if studio.keys[.elevenLabs] != nil { service }
                Row("Say a word differently", film.sayings.isEmpty ? nil : Say.number(film.sayings.count, "word")) { saying = true }.padding(.top, 26).accessibilityIdentifier("sayings")
            }.sides()
        }
        .onAppear { voices = PhoneVoices.all(); pace = film.narrator.pace; pitch = film.narrator.pitch }
        .onDisappear { talk.stopSpeaking(at: .immediate); sample?.pause() }
        .task { await load() }
        .sheet(isPresented: $saying) { SayingSheet(film: film) }
        .sheet(item: $send) { f in SendSheet(film: f, quote: studio.quote(f)) { use(f.narrator) } }
    }
    var speaks: Bool { switch film.narrator.kind { case .own, .silent: false; default: true } }
    func use(_ n: Narrator) { studio.change(film.id, "Change the voice") { $0.narrator = n } }
    func load() async {
        guard let k = studio.keys[.elevenLabs], mine.isEmpty else { return }
        do { mine = try await studio.services.voices(key: k) } catch { trouble = error.localizedDescription }
    }
    var people: some View {
        let kind = film.narrator.kind
        return VStack(spacing: 0) {
                Pick("You", kind == .own ? nil : "Read it yourself, scene by scene", on: kind == .own) { studio.go(.record(film.id, nil)) }.accessibilityIdentifier("voice-own")
                Pick("The iPhone’s best voice", "Stillway picks it to match the language", on: kind == .phone(id: nil)) { pick(.phone(id: nil), "Use the iPhone’s best voice"); hear(nil) }
                ForEach(voices.prefix(14)) { (v: Asker.Voice) in Pick(v.name, v.quality > 1 ? "\(v.accent), natural" : v.accent, on: kind == .phone(id: v.id)) { pick(.phone(id: v.id), "Let \(v.name) read it"); hear(v.id) } }
                Pick("No voice", "Pictures, words on screen and music", on: kind == .silent) { pick(.silent, "Take the voice out") }.accessibilityIdentifier("voice-none")
        }
    }
    var how: some View {
        VStack(alignment: .leading, spacing: 0) {
            Section2("Speed"); Ruler(value: $pace, range: 0.7...1.35, step: 0.01, ends: ("Slow", "Fast"), name: "Speed", say: { "\(Int($0 * 100)) percent" }) { let p = pace; studio.change(film.id, "Change how fast the voice speaks") { $0.narrator.pace = p; for i in $0.scenes.indices where $0.scenes[i].spoken?.made != "own" { $0.scenes[i].spoken = nil } }; hear(phone) }
            Section2("Depth"); Ruler(value: $pitch, range: 0.7...1.3, step: 0.01, ends: ("Deep", "High"), name: "Depth", say: { "\(Int($0 * 100)) percent" }) { let p = pitch; studio.change(film.id, "Change how deep the voice is") { $0.narrator.pitch = p; for i in $0.scenes.indices where $0.scenes[i].spoken?.made != "own" { $0.scenes[i].spoken = nil } }; hear(phone) }
        }
    }
    @ViewBuilder var service: some View {
        Section2("From ElevenLabs, about \(Say.money(Double(film.scenes.reduce(0) { $0 + $1.words.count }) * (studio.book.price(.voice, from: .elevenLabs) ?? 0.0001))) for this film")
        if let trouble { Aside(trouble) } else if mine.isEmpty { ProgressView().frame(maxWidth: .infinity, minHeight: 60) }
        ForEach(mine.prefix(20)) { v in
            Pick(v.name, v.id == studio.prefs.copiedVoice ? "A copy of your voice" : v.about, on: { if case .service(_, v.id, _) = film.narrator.kind { true } else { false } }()) {
                if let u = v.sample.flatMap(URL.init) { sample = AVPlayer(url: u); sample?.play() }
                var f = film; f.narrator.kind = .service(.elevenLabs, voice: v.id, name: v.name)
                if studio.quote(f).isFree { pick(f.narrator.kind, "Let \(v.name) read it") } else { send = f }
            }
        }
        Row("Copy your own voice") { studio.go(.copyVoice) }
    }
    func hear(_ id: String?) {
        guard !Demo.still else { return }
        talk.stopSpeaking(at: .immediate)
        let line = film.scenes.first(where: \.hasWords)?.words ?? "This is how I sound."
        let u = AVSpeechUtterance(string: String(line.prefix(120))); u.voice = id.flatMap { AVSpeechSynthesisVoice(identifier: $0) } ?? PhoneVoices.best(for: line)
        u.rate = AVSpeechUtteranceDefaultSpeechRate * Float(0.94 + (pace - 1) * 0.55); u.pitchMultiplier = Float(pitch); talk.speak(u)
    }
}

struct SayingSheet: View {
    @Environment(Studio.self) private var studio
    let film: Film
    @State private var word = ""
    @State private var sound = ""
    var now: Film { studio[film.id] ?? film }
    var body: some View {
        Sheet("Say it like this", "For names the voice gets wrong.") {
            ForEach(now.sayings) { s in HStack { Text(s.word).font(.body2); Icon("arrow.right", 12).foregroundStyle(Color.quiet); Text(s.sound).font(.body2).foregroundStyle(Color.quiet); Spacer(); Button { studio.change(film.id, "Change how a word is said") { $0.sayings.removeAll { $0.id == s.id } } } label: { Icon("xmark", 13).frame(width: 44, height: 44) }.buttonStyle(Bare()).foregroundStyle(Color.quiet).accessibilityLabel("Remove \(s.word)") }.frame(minHeight: 50).hair() }
            WriteBox(text: $word, hint: "The word: Siobhan", lines: 1...1).padding(.top, 14).accessibilityIdentifier("saying-word")
            WriteBox(text: $sound, hint: "How it sounds: Shivawn", lines: 1...1).padding(.top, 10).accessibilityIdentifier("saying-sound")
            Button("Add") { let s = Saying(word: word.trimmed, sound: sound.trimmed); studio.change(film.id, "Change how a word is said") { $0.sayings.append(s) }; word = ""; sound = "" }.buttonStyle(Lamp(wide: true)).disabled(word.trimmed.isEmpty || sound.trimmed.isEmpty).padding(.top, 18)
        }
    }
}

/// The person reads the scenes, one after another. Each one can be done again.
struct RecordScreen: View {
    @Environment(Studio.self) private var studio
    let film: Film, only: Scene.ID?
    @State private var at = 0
    @State private var rec = Recorder()
    @State private var saving = false
    var list: [Scene] { only.map { o in film.scenes.filter { $0.id == o } } ?? film.scenes.filter(\.hasWords) }
    var body: some View {
        Page("Your voice", back: { rec.forget(); studio.path.removeLast() }) {
            if list.isEmpty {
                Nothing(one: "There’s nothing to read yet.", two: "Write the words first.", button: "Write the words") { studio.path.removeLast(); studio.go(.words(film.id)) }.sides()
            } else {
                let s = list[min(at, list.count - 1)]
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 5) { ForEach(list.indices, id: \.self) { i in Capsule().fill(i == at ? Color.here : list[i].spoken?.made == "own" ? Color.done : Color.line).frame(height: 3) } }.padding(.top, 10).accessibilityElement().accessibilityLabel("Scene \(at + 1) of \(list.count)")
                    Text(s.name).font(.small).foregroundStyle(Color.quiet).padding(.top, 24)
                    Text(s.words).titled().lineSpacing(5).foregroundStyle(Color.ink).padding(.top, 6).fixedSize(horizontal: false, vertical: true)
                    RecordFace(rec: rec).padding(.top, 30)
                    if rec.state == .denied { Denied(what: "the microphone", why: "Without it Stillway can’t hear you. The iPhone’s voices still work.").padding(.top, 16) }
                    if s.spoken?.made == "own", rec.state == .ready { HStack { Dot(.done); Text("You’ve read this one. Record again to replace it.").font(.small).foregroundStyle(Color.quiet) }.padding(.top, 16) }
                }.sides()
            }
        } foot: {
            if !list.isEmpty { VStack(spacing: 2) {
                RecordFoot(rec: rec, use: at + 1 < list.count ? "Use, next" : "Use, done") { use() }.disabled(saving)
                if rec.state == .ready || rec.state == .denied { HStack(spacing: 30) { if at > 0 { Button("Scene before") { at -= 1 }.buttonStyle(Words(color: .quiet)) }; if at + 1 < list.count { Button("Skip") { at += 1 }.buttonStyle(Words(color: .quiet)) } } }
            } }
        }
    }
    func use() {
        guard let u = rec.url else { return }
        saving = true; let s = list[at], n = "own-\(UUID().uuidString.prefix(8)).m4a", to = studio.shelf.file(n, in: film.id)
        Task {
            defer { saving = false }
            try? FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard (try? FileManager.default.copyItem(at: u, to: to)) != nil, let l = try? await AVURLAsset(url: to).load(.duration).seconds else { return }
            // Silence before and after goes; the breath in between stays.
            let whole = Spoken(file: n, length: l, made: "own"), q = await Task.detached { Hearing.quiet(whole, url: to) }.value
            var v = whole; v = whole.tightened(quiet: q.filter { $0.start < 0.05 || $0.end > l - 0.05 }, keep: 0.24)
            studio.change(film.id, "Record your voice") { $0.narrator.kind = .own; $0[s.id]?.spoken = v; $0[s.id]?.length = nil }
            rec.forget()
            if at + 1 < list.count { at += 1 } else { studio.path.removeLast() }
        }
    }
}

/// All the words in one place, as one text you can change anywhere.
struct WordsScreen: View {
    @Environment(Studio.self) private var studio
    let film: Film
    @State private var words: [Scene.ID: String] = [:]
    @State private var asking = false
    @State private var ask = ""
    @State private var working = false
    @State private var trouble: String?
    @FocusState private var on: Scene.ID?
    var body: some View {
        Page("Words", back: { save(); studio.path.removeLast() }) {
            VStack(alignment: .leading, spacing: 0) {
                let n = film.scenes.reduce(0) { $0 + Timing.voiceLength(of: $1, pace: film.narrator.pace) }
                Headline(one: "What the voice says.", two: n > 0 ? "\(Say.length(n)) of talking." : "Nothing yet.", size: .big).padding(.top, 8)
                if film.keepsWords { Aside("These are your own words. Stillway never changes them by itself.").padding(.top, 10) }
                if working { HStack(spacing: 10) { ProgressView(); Text("Writing").font(.body2).foregroundStyle(Color.quiet) }.padding(.top, 20) }
                ForEach(film.scenes) { s in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack { Text(s.name).font(.small).foregroundStyle(on == s.id ? Color.here : Color.quiet); if s.locked { Icon("lock.fill", 10).foregroundStyle(Color.quiet) }; Spacer(); if s.hasWords { Text(Say.clock(Timing.voiceLength(of: s, pace: film.narrator.pace))).font(.tiny).monospacedDigit().foregroundStyle(Color.quiet) } }
                        TextField("", text: Binding(get: { words[s.id] ?? s.words }, set: { words[s.id] = $0 }), prompt: Text(s.ask ?? "Nothing is said here").foregroundStyle(Color.faint), axis: .vertical).font(.lead).tracking(-0.3).lineSpacing(4).lineLimit(1...12).focused($on, equals: s.id).tint(.change).disabled(s.locked || working).accessibilityLabel("Words for \(s.name)")
                    }.padding(.vertical, 15).hair()
                }
            }.sides()
        } trail: {
            if Author.isHere { Button("Rewrite") { save(); asking = true }.buttonStyle(Words()).disabled(working) }
        }
        .onChange(of: on) { save() }.onDisappear { save() }
        .sheet(isPresented: $asking) {
            Sheet("How should it change?", "It’s written on your iPhone and stays there.") {
                ForEach(["Shorter", "Simpler words", "Warmer and more personal", "A stronger beginning", "A hopeful ending", "Fix spelling and grammar only"], id: \.self) { a in Row(a, go: false) { rewrite(a) } }
                WriteBox(text: $ask, hint: "Or say it yourself: in Spanish", lines: 1...3, font: .body2).padding(.top, 14)
                Button("Rewrite") { rewrite(ask) }.buttonStyle(Lamp(wide: true)).disabled(ask.trimmed.isEmpty).padding(.top, 14)
            }
        }
        .alert(trouble ?? "", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) { Button("OK") {} }
    }
    func rewrite(_ how: String) {
        asking = false; working = true
        Task { defer { working = false }; do { let f = try await Author.rewrite(film, film.scenes.filter(\.hasWords).map(\.id), ask: how); words = [:]; studio.change(film.id, "Rewrite the words: \(how.lowercasedFirst)") { let id = $0.id; $0 = f; $0.id = id }; studio.note = .init(text: "Rewritten.", action: "Undo", film: film.id) } catch { trouble = "That didn’t work this time. Your words are unchanged." } }
    }
    func save() {
        let new = words.filter { k, v in v.trimmed != film[k]?.words }; words = [:]
        guard !new.isEmpty else { return }
        studio.change(film.id, "Change the words") { f in for (k, v) in new { f[k]?.words = v.trimmed; if f[k]?.spoken?.made != "own" { f[k]?.spoken = nil } } }
    }
}

struct MusicScreen: View {
    @Environment(Studio.self) private var studio
    let film: Film
    @State private var player: AVAudioPlayer?
    @State private var files = false
    @State private var trouble = false
    static func name(_ f: Film) -> String { switch f.music?.source { case .tune(let id)?: Tunes.named(id)?.name ?? "Music"; case .file(_, let n)?: n; case nil: "None" } }
    var body: some View {
        Page("Music") {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: "How should it feel?", two: "Tap to listen.", size: .big).padding(.top, 8).padding(.bottom, 12)
                ForEach(Tunes.all) { t in Pick(t.name, t.feels, on: film.music?.source == .tune(t.id)) { put(.tune(t.id), "Play “\(t.name)”"); if let u = Files.music(t.id) { hear(u) } }.accessibilityIdentifier("tune-\(t.id)") }
                if case .file(let n, let name)? = film.music?.source { Pick(name, "Your own music", on: true) { if let u = Files(shelf: studio.shelf, film: film.id).url(n) { hear(u) } } }
                Pick("No music", on: film.music == nil) { player?.stop(); studio.change(film.id, "Take the music out") { $0.music = nil } }
                Row("Use your own music") { files = true }.accessibilityIdentifier("own-music")
                if let m = film.music {
                    Section2("How loud"); Ruler(value: Binding(get: { m.volume }, set: { v in player?.volume = Float(v); studio.change(film.id, "Change how loud the music is") { $0.music?.volume = v } }), range: 0.05...1, step: 0.05, ends: ("Soft", "Loud"), name: "Loudness", say: { "\(Int($0 * 100)) percent" })
                    Switch("Softer while someone speaks", on: Binding(get: { m.stepsBack }, set: { v in studio.change(film.id, "Change how the music makes room for the voice") { $0.music?.stepsBack = v } })).padding(.top, 10)
                }
                Aside("The six pieces were made for Stillway. You can use them in any film, anywhere. For your own music, make sure you’re allowed to use it before you post.").padding(.top, 20)
            }.sides()
        }.onDisappear { player?.stop() }
        .fileImporter(isPresented: $files, allowedContentTypes: [.audio]) { r in if case .success(let u) = r { if let n = AudioIn.copy(u, film.id, studio.shelf) { put(.file(n, name: u.deletingPathExtension().lastPathComponent), "Use your own music"); if let f = Files(shelf: studio.shelf, film: film.id).url(n) { hear(f) } } else { trouble = true } } }
        .alert("That file couldn’t be played.", isPresented: $trouble) { Button("OK") {} } message: { Text("Songs bought or streamed in the Music app are protected. MP3, M4A and WAV files work.") }
    }
    func put(_ s: Music.Source, _ what: String) { studio.change(film.id, what) { $0.music = Music(s, volume: $0.music?.volume ?? 0.6, stepsBack: $0.music?.stepsBack ?? true) } }
    func hear(_ u: URL) { guard !Demo.still else { return }; player = try? AVAudioPlayer(contentsOf: u); player?.volume = Float(film.music?.volume ?? 0.6); player?.play() }
}

struct CaptionsScreen: View {
    @Environment(Studio.self) private var studio
    let film: Film
    @State private var still: UIImage?
    var c: Captions { film.captions }
    func put(_ f: @escaping (inout Captions) -> Void) { studio.change(film.id, "Change the captions") { f(&$0.captions) } }
    /// The scene with the most to read, at the middle of its first line.
    var moment: Double { CaptionMaker.lines(for: film).max { $0.text.count < $1.text.count }.map { ($0.start + $0.end) / 2 } ?? 1 }
    var body: some View {
        Page("Captions") {
            VStack(alignment: .leading, spacing: 0) {
                Still(film: film, at: moment).padding(.top, 6)
                if !film.scenes.contains(where: \.hasWords) || film.narrator.kind == .silent { Aside("Captions show what the voice says. This film has no voice yet.").padding(.top, 14) }
                Switch("Show captions", "Many people watch without sound", on: Binding(get: { c.on }, set: { v in put { $0.on = v } })).padding(.top, 8).accessibilityIdentifier("captions-on")
                if c.on {
                    Section2("Style"); ForEach(Captions.Style.allCases) { s in Pick(s.name, on: c.style == s) { put { $0.style = s } }.accessibilityIdentifier("captions-\(s.rawValue)") }
                    Section2("Where"); Three(ScreenText.Place.allCases, name: \.name, on: Binding(get: { c.place }, set: { v in put { $0.place = v } }))
                    Section2("Size"); Three(ScreenText.Size.allCases, name: \.name, on: Binding(get: { c.size }, set: { v in put { $0.size = v } }))
                }
                Row("Change the words") { studio.go(.words(film.id)) }.padding(.top, 18)
            }.sides()
        }
    }
}
/// One moment of the film, drawn by the film maker itself.
struct Still: View {
    @Environment(Studio.self) private var studio
    let film: Film, at: Double; var most: CGFloat = 320
    @State private var image: UIImage?
    var body: some View {
        ZStack { Color.wash; if let image { Image(uiImage: image).resizable().scaledToFit() } else { ProgressView() } }
            .aspectRatio(film.shape.ratio, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 8)).frame(maxHeight: most).frame(maxWidth: .infinity)
            .task(id: "\(film.hashValue)\(at)") { try? await Task.sleep(for: .milliseconds(60)); if let i = try? await FilmMaker.still(film, shelf: studio.shelf, at: at, short: 600) { image = i } }
            .accessibilityElement().accessibilityLabel("A moment from the film")
    }
}

struct ColorsScreen: View {
    @Environment(Studio.self) private var studio
    let film: Film
    var body: some View {
        Page("Colors") {
            VStack(alignment: .leading, spacing: 0) {
                Still(film: film, at: Timing(film).length * 0.62).padding(.top, 6)
                LookGrid(picture: Cover(film: film).best?.picture, film: film.id, on: film.look) { l in studio.change(film.id, "Make it \(l.name.lowercasedFirst)") { $0.look = l } }.padding(.top, 22)
                if film.look != .natural { Section2("How much"); Ruler(value: Binding(get: { film.lookAmount }, set: { v in studio.change(film.id, "Change how strong the colors are") { $0.lookAmount = v } }), range: 0.1...1, step: 0.05, ends: ("A little", "All of it"), name: "How much", say: { "\(Int($0 * 100)) percent" }) }
                let own = film.scenes.filter { $0.look != nil }
                if !own.isEmpty { Row("\(Say.count(own.count, "scene")) \(own.count == 1 ? "has its" : "have their") own colors", "Clear", go: false) { studio.change(film.id, "Use the same colors everywhere") { f in for i in f.scenes.indices { f.scenes[i].look = nil } } }.padding(.top, 16) }
            }.sides()
        }
    }
}

struct TitlesScreen: View {
    @Environment(Studio.self) private var studio
    let film: Film
    @State private var open = ""
    @State private var open2 = ""
    @State private var end = ""
    @State private var end2 = ""
    @FocusState private var on: Int?
    var body: some View {
        Page("Titles", back: { save(); studio.path.removeLast() }) {
            VStack(alignment: .leading, spacing: 0) {
                Still(film: film, at: on == 2 || on == 3 || (film.opening == nil && film.closing != nil) ? Timing(film).length - 1.4 : 1.4).padding(.top, 6)
                Section2("At the beginning")
                WriteBox(text: $open, hint: "No title", lines: 1...3).focused($on, equals: 0).accessibilityIdentifier("title-open")
                WriteBox(text: $open2, hint: "A second line, if you like", lines: 1...2, font: .body2).focused($on, equals: 1).padding(.top, 8)
                if film.opening != nil { Switch("Over the first picture", "Otherwise it stands alone, before it", on: Binding(get: { film.opening?.overPicture ?? true }, set: { v in studio.change(film.id, "Change the title") { $0.opening?.overPicture = v } })) }
                Section2("At the end")
                WriteBox(text: $end, hint: "No closing title", lines: 1...3).focused($on, equals: 2).accessibilityIdentifier("title-end")
                WriteBox(text: $end2, hint: "Names, a date, a thank you", lines: 1...4, font: .body2).focused($on, equals: 3).padding(.top, 8)
                if film.closing != nil { Switch("Over the last picture", on: Binding(get: { film.closing?.overPicture ?? true }, set: { v in studio.change(film.id, "Change the closing title") { $0.closing?.overPicture = v } })) }
            }.sides()
        }.onAppear { open = film.opening?.text ?? ""; open2 = film.opening?.second ?? ""; end = film.closing?.text ?? ""; end2 = film.closing?.second ?? "" }
        .onChange(of: on) { save() }.onDisappear { save() }
    }
    func save() {
        studio.change(film.id, "Change the titles") { f in
            f.opening = open.trimmed.isEmpty && open2.trimmed.isEmpty ? nil : { var c = f.opening ?? TitleCard(""); c.text = open.trimmed; c.second = open2.trimmed; return c }()
            f.closing = end.trimmed.isEmpty && end2.trimmed.isEmpty ? nil : { var c = f.closing ?? TitleCard("", overPicture: false); c.text = end.trimmed; c.second = end2.trimmed; return c }()
        }
    }
}

/// Everything that was ever changed, with the way back.
struct VersionsScreen: View {
    @Environment(Studio.self) private var studio
    let film: Film
    @State private var watch: Film?
    var body: some View {
        let steps = studio.past(film.id).steps
        Page("Earlier versions") {
            VStack(alignment: .leading, spacing: 0) {
                if steps.isEmpty { Nothing(one: "No changes yet.", two: "Every change you make is kept here.") }
                else {
                    Headline(one: "Nothing is ever lost.", two: "Go back to any moment.", size: .big).padding(.top, 8).padding(.bottom, 14)
                    HStack(spacing: 14) { Dot(.here, 9); Text("Now").font(.strong); Spacer(); Text(Say.length(Timing(film).length)).font(.small).foregroundStyle(Color.quiet) }.frame(minHeight: 54).hair()
                    ForEach(steps.reversed()) { s in
                        HStack(spacing: 14) {
                            Dot(.line, 9)
                            VStack(alignment: .leading, spacing: 2) { Text("Before “\(s.before.lowercasedFirst.replacingOccurrences(of: "“", with: "‘").replacingOccurrences(of: "”", with: "’"))”").font(.body2).lineLimit(2); Text("\(s.date.formatted(.relative(presentation: .named))), \(Say.length(Timing(s.film).length))").font(.small).foregroundStyle(Color.quiet) }
                            Spacer(minLength: 4)
                            Menu { Button("Watch it") { watch = s.film }; Button("Go back to this") { studio.change(film.id, "Go back to an earlier version") { let id = $0.id; $0 = s.film; $0.id = id }; studio.note = .init(text: "You’re back at that version.", action: "Undo", film: film.id); studio.path.removeLast() }; Button("Keep it as its own film") { var f = s.film; f.title += ", earlier"; studio.flush(); if let c = try? studio.shelf.copy(f, title: f.title) { studio.add(c); studio.note = .init(text: "It’s in your films now.") } } } label: { Icon("ellipsis", 17).frame(width: 44, height: 44).foregroundStyle(Color.quiet) }.accessibilityLabel("What to do with this version")
                        }.padding(.vertical, 6).frame(minHeight: 60).hair()
                    }
                }
            }.sides()
        }.fullScreenCover(item: $watch) { Cinema(film: $0) }
    }
}

struct CheckScreen: View {
    @Environment(Studio.self) private var studio
    let film: Film
    var body: some View {
        let all = Checker.look(film)
        Page("Check it over") {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: all.isEmpty ? "Looks good." : "\(Say.count(all.count, "thing")) to look at.", two: all.isEmpty ? "Nothing to fix." : all.count == 1 ? "It won’t stop you." : "None of them stop you.", size: .big).padding(.top, 8).padding(.bottom, 14)
                ForEach(all) { f in
                    HStack(alignment: .top, spacing: 14) {
                        if let s = f.scene, let x = film[s] { SceneCard(scene: x, film: film, most: 260, plus: false).frame(width: 74, height: 56) } else { RoundedRectangle(cornerRadius: 6).fill(Color.wash).frame(width: 74, height: 56).overlay { Dot(.change, 8) } }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(f.title).font(.strong); Text(f.detail).font(.small).foregroundStyle(Color.quiet)
                            Button(f.action) { act(f) }.font(.smallStrong).foregroundStyle(Color.ink).underline().frame(minHeight: 40).buttonStyle(Bare())
                        }
                    }.padding(.vertical, 13).frame(maxWidth: .infinity, alignment: .leading).hair()
                }
                if all.isEmpty { Aside("Stillway looked for empty scenes, rushed words, clips that end too soon, the same photo twice, missing captions and the length you asked for.") }
            }.sides()
        }
    }
    func act(_ f: Checker.Finding) { switch f.fix { case .scene(let s): studio.go(.scene(film.id, s)); case .open: studio.go(.order(film.id)); case .change(let p): studio.change(film.id, p.title) { let id = $0.id; $0 = p.film; $0.id = id } } }
}
