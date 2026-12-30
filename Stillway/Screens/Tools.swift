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
    @State private var heard: String?

    static func name(_ f: Film) -> String { switch f.narrator.kind { case .phone(let id): PhoneVoices.name(id); case .own: "Your own"; case .service(_, _, let n): n; case .silent: "None" } }
    func pick(_ k: Narrator.Kind, _ what: String) { studio.change(film.id, what) { $0.narrator.kind = k } }
    var phone: String? { if case .phone(let id) = film.narrator.kind { return id }; return nil }

    var body: some View {
        Page("Voice") {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: "Who tells it?", two: "Press play to hear one.", size: .big).padding(.top, 8).padding(.bottom, 12)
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
            SoundRow("You", "Read it yourself, scene by scene", icon: "mic", on: kind == .own, verb: "Record") { studio.go(.record(film.id, nil)) } use: { studio.go(.record(film.id, nil)) }.accessibilityIdentifier("voice-own")
            SoundRow("Best for you", "The clearest one", shape: SoundShape.voice("best"), on: kind == .phone(id: nil), playing: heard == "best") { hear(nil) } use: { pick(.phone(id: nil), "Use the iPhone’s best voice") }
            ForEach(voices.prefix(14)) { (v: Asker.Voice) in
                SoundRow(v.name, v.quality > 1 ? "\(v.accent), natural" : v.accent, shape: SoundShape.voice(v.id), on: kind == .phone(id: v.id), playing: heard == v.id) { hear(v.id) } use: { pick(.phone(id: v.id), "Let \(v.name) read it") }
            }
            SoundRow("No voice", "Only pictures and music", icon: "speaker.slash", on: kind == .silent) {} use: { pick(.silent, "Take the voice out") }.accessibilityIdentifier("voice-none")
        }
    }
    var how: some View {
        VStack(alignment: .leading, spacing: 0) {
            Section2("Speed"); Ruler(value: $pace, range: 0.7...1.35, step: 0.01, ends: ("Slow", "Fast"), name: "Speed", say: { "\(Int($0 * 100)) percent" }) { let p = pace; studio.change(film.id, "Change how fast the voice speaks") { $0.narrator.pace = p; for i in $0.scenes.indices where $0.scenes[i].spoken?.made != "own" { $0.scenes[i].spoken = nil } }; heard = nil; hear(phone) }
            Section2("High or low"); Ruler(value: $pitch, range: 0.7...1.3, step: 0.01, ends: ("Low", "High"), name: "High or low", say: { "\(Int($0 * 100)) percent" }) { let p = pitch; studio.change(film.id, "Change how deep the voice is") { $0.narrator.pitch = p; for i in $0.scenes.indices where $0.scenes[i].spoken?.made != "own" { $0.scenes[i].spoken = nil } }; heard = nil; hear(phone) }
        }
    }
    @ViewBuilder var service: some View {
        Section2("From ElevenLabs, about \(Say.money(Double(film.scenes.reduce(0) { $0 + $1.words.count }) * (studio.book.price(.voice, from: .elevenLabs) ?? 0.0001))) for this film")
        if let trouble { Aside(trouble) } else if mine.isEmpty { ProgressView().frame(maxWidth: .infinity, minHeight: 60) }
        ForEach(mine.prefix(20)) { v in
            SoundRow(v.name, v.id == studio.prefs.copiedVoice ? "A copy of your voice" : v.about, shape: SoundShape.voice(v.id), on: { if case .service(_, v.id, _) = film.narrator.kind { true } else { false } }(), playing: heard == v.id) {
                if let u = v.sample.flatMap(URL.init) { talk.stopSpeaking(at: .immediate); if heard == v.id { heard = nil; sample?.pause() } else { heard = v.id; sample = AVPlayer(url: u); sample?.play(); follow(v.id) { sample?.timeControlStatus != .paused } } }
            } use: {
                var f = film; f.narrator.kind = .service(.elevenLabs, voice: v.id, name: v.name)
                if studio.quote(f).isFree { pick(f.narrator.kind, "Let \(v.name) read it") } else { send = f }
            }
        }
        Row("Copy your own voice") { studio.go(.copyVoice) }
    }
    func hear(_ id: String?) {
        guard !Demo.still else { return }
        let me = id ?? "best", was = heard
        talk.stopSpeaking(at: .immediate); sample?.pause(); heard = nil
        if was == me { return }
        heard = me
        let line = film.scenes.first(where: \.hasWords)?.words ?? "This is how I sound."
        let u = AVSpeechUtterance(string: String(line.prefix(120))); u.voice = id.flatMap { AVSpeechSynthesisVoice(identifier: $0) } ?? PhoneVoices.best(for: line)
        u.rate = AVSpeechUtteranceDefaultSpeechRate * Float(0.94 + (pace - 1) * 0.55); u.pitchMultiplier = Float(pitch); talk.speak(u); follow(me) { talk.isSpeaking }
    }
    /// The row goes back to its play button when the voice is done.
    func follow(_ id: String, _ going: @escaping @MainActor () -> Bool) {
        Task { try? await Task.sleep(for: .seconds(1)); while heard == id, going() { try? await Task.sleep(for: .milliseconds(200)) }; if heard == id { heard = nil } }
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
                    if rec.state != .denied { RecordFace(rec: rec).padding(.top, 30) }
                    if rec.state == .denied { Denied("The microphone is off.", "Stillway can’t hear you without it. Turn it on in the iPhone’s Settings, or let one of the iPhone’s voices read it.").padding(.top, 16) }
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
    var first: Bool { !film.isDone(.story) }
    var body: some View {
        Page(first ? "Your story" : "Words", back: { save(); studio.path.removeLast() }) {
            VStack(alignment: .leading, spacing: 0) {
                let n = film.scenes.reduce(0) { $0 + Timing.voiceLength(of: $1, pace: film.narrator.pace) }
                Headline(one: first ? "Read your story." : "What the voice says.", two: n > 0 ? "\(Say.length(n)) of talking." : "Nothing yet.", size: .big).padding(.top, 8)
                if first { Aside("Tap a line to change it.").padding(.top, 10) } else if film.keepsWords { Aside("These are your own words. Stillway never changes them by itself.").padding(.top, 10) }
                if working { HStack(spacing: 10) { ProgressView(); Text("Writing").font(.body2).foregroundStyle(Color.quiet) }.padding(.top, 20) }
                ForEach(film.scenes) { s in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack { Text(s.name).font(.small).foregroundStyle(on == s.id ? Color.here : Color.quiet); if s.locked { Icon("lock.fill", 10).foregroundStyle(Color.quiet) }; Spacer(); if s.hasWords { Text(Say.clock(Timing.voiceLength(of: s, pace: film.narrator.pace))).font(.tiny).monospacedDigit().foregroundStyle(Color.quiet) } }
                        TextField("", text: Binding(get: { words[s.id] ?? s.words }, set: { words[s.id] = $0 }), prompt: Text(s.ask ?? "Nothing is said here").foregroundStyle(Color.faint), axis: .vertical).font(.lead).tracking(-0.3).lineSpacing(4).lineLimit(1...12).focused($on, equals: s.id).tint(.change).disabled(s.locked || working).accessibilityLabel("Words for \(s.name)")
                    }.padding(.vertical, 15).hair()
                }
            }.sides()
        } trail: {
            if Author.isHere { Button("Rewrite") { save(); asking = true }.buttonStyle(Words()).disabled(working).accessibilityIdentifier("rewrite") }
        } foot: {
            // The first time it's part of the way to the film: read it, then go on.
            if first { Button("The story is right") { save(); studio.change(film.id, "Finish the story") { $0.told = true }; studio.path.removeLast() }.buttonStyle(Lamp(wide: true)).disabled(working).accessibilityIdentifier("story-right") }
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
        studio.change(film.id, "Change the words") { f in for (k, v) in new { f.say(v.trimmed, in: k) } }
    }
}

/// Something to hear, and something to choose. The round button plays it, "Use" picks it.
struct SoundRow: View {
    @Environment(\.dynamicTypeSize) private var letters
    let title: String, about: String, icon: String?, shape: [Double], on: Bool, playing: Bool, verb: String
    let hear: () -> Void, use: () -> Void
    init(_ title: String, _ about: String, icon: String? = nil, shape: [Double] = [], on: Bool, playing: Bool = false, verb: String = "Use", hear: @escaping () -> Void, use: @escaping () -> Void) { self.title = title; self.about = about; self.icon = icon; self.shape = shape; self.on = on; self.playing = playing; self.verb = verb; self.hear = hear; self.use = use }
    var body: some View {
        HStack(spacing: 14) {
            if let icon { Icon(icon, 16).foregroundStyle(Color.quiet).frame(width: 44, height: 44).overlay(Circle().strokeBorder(Color.line, lineWidth: 1)) }
            else {
                Button(action: hear) {
                    Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 14)).offset(x: playing ? 0 : 1).foregroundStyle(playing ? Color.paper : Color.ink).frame(width: 44, height: 44).background(playing ? Color.ink : Color.wash, in: Circle())
                }.buttonStyle(Bare()).accessibilityLabel(playing ? "Stop \(title)" : "Hear \(title)")
            }
            VStack(alignment: .leading, spacing: 2) { Text(title).font(on ? .strong : .body2).tracking(-0.2).foregroundStyle(Color.ink).lineLimit(1); if !about.isEmpty { Text(about).font(.small).foregroundStyle(Color.quiet).lineLimit(letters.isAccessibilitySize ? 2 : 1) } }.layoutPriority(1)
            Spacer(minLength: 4)
            if !shape.isEmpty, !letters.isAccessibilitySize { SoundShape(bars: shape, moving: playing, on: on || playing).frame(width: 64, height: 26) }
            Group {
                if on { HStack(spacing: 7) { Dot(.here); Text("In use").font(.small).foregroundStyle(Color.ink) }.frame(minWidth: 62, alignment: .trailing) }
                else { Button(verb, action: use).font(.smallStrong).foregroundStyle(Color.ink).padding(.horizontal, 14).frame(minHeight: 34).background(Color.wash, in: Capsule()).buttonStyle(Bare()).frame(minWidth: 62, minHeight: 44, alignment: .trailing).accessibilityLabel("\(verb) \(title)").accessibilityIdentifier("use-\(title)") }
            }.fixedSize()
        }.frame(minHeight: 70).hair().accessibilityElement(children: .contain)
    }
}
/// How something sounds, as fine lines: a few seconds of the piece itself, or a made-up pattern for a voice.
struct SoundShape: View {
    @Environment(\.accessibilityReduceMotion) private var still
    let bars: [Double]; var moving = false, on = false
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: !moving || still)) { t in
            Canvas { c, s in
                let n = bars.count, step = s.width / CGFloat(n), now = t.date.timeIntervalSinceReferenceDate
                for (i, b) in bars.enumerated() {
                    let v = moving && !still ? b * (0.72 + 0.28 * sin(now * 7 + Double(i) * 0.9)) : b, h = max(2, s.height * v)
                    c.fill(Path(roundedRect: CGRect(x: CGFloat(i) * step, y: (s.height - h) / 2, width: 1.6, height: h), cornerRadius: 0.8), with: .color(on ? .ink : .faint.opacity(0.7)))
                }
            }
        }.accessibilityHidden(true)
    }
    static func voice(_ id: String) -> [Double] {
        var x = id.utf8.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1)) &* 1099511628211 }
        return (0..<20).map { i in x = x &* 6364136223846793005 &+ 1442695040888963407; let r = Double(x >> 40 & 1023) / 1023; return i % 7 == 6 ? 0.12 : 0.25 + 0.7 * r * (0.6 + 0.4 * sin(Double(i) * 0.7)) }
    }
    static let tunes: [String: [Double]] = [
        "window": [0.41, 0.62, 0.62, 0.82, 1.0, 0.76, 0.86, 0.66, 0.4, 0.24, 0.2, 0.4, 0.6, 0.46, 0.42, 0.46, 0.8, 0.82, 0.85, 0.59, 0.36, 0.2, 0.21, 0.7],
        "kitchen": [0.27, 0.22, 0.25, 0.35, 0.68, 0.68, 0.57, 0.47, 0.75, 0.53, 0.62, 0.48, 0.37, 0.31, 0.64, 0.65, 0.9, 1.0, 0.54, 0.38, 0.25, 0.22, 0.2, 0.93],
        "walking": [0.96, 0.56, 0.2, 0.26, 0.67, 0.78, 0.75, 0.82, 0.5, 0.78, 0.52, 0.65, 0.63, 0.81, 0.69, 0.45, 0.75, 0.53, 0.51, 0.62, 0.83, 0.65, 0.47, 1.0],
        "morning": [0.49, 0.63, 0.57, 0.46, 0.26, 0.29, 0.33, 0.3, 0.2, 0.79, 0.72, 0.88, 1.0, 0.88, 0.55, 0.46, 0.36, 0.78, 0.83, 0.89, 0.56, 0.71, 0.72, 0.56],
        "saturday": [0.25, 0.73, 1.0, 0.93, 0.88, 0.86, 0.53, 0.74, 0.91, 0.56, 0.68, 0.77, 0.6, 0.63, 0.62, 0.52, 0.52, 0.41, 0.46, 0.57, 0.42, 0.51, 0.38, 0.2],
        "ridge": [0.82, 0.5, 0.5, 0.58, 0.64, 0.77, 0.74, 0.54, 0.47, 0.57, 0.45, 0.32, 0.59, 1.0, 0.86, 0.63, 0.43, 0.57, 0.88, 0.71, 0.2, 0.66, 0.53, 0.92],
    ]
}

struct MusicScreen: View {
    @Environment(Studio.self) private var studio
    let film: Film
    @State private var player: AVAudioPlayer?
    @State private var files = false
    @State private var trouble = false
    @State private var heard: String?
    static func name(_ f: Film) -> String { switch f.music?.source { case .tune(let id)?: Tunes.named(id)?.name ?? "Music"; case .file(_, let n)?: n; case nil: "None" } }
    var body: some View {
        Page("Music") {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: "How should it feel?", two: "Press play to hear one.", size: .big).padding(.top, 8).padding(.bottom, 12)
                ForEach(Tunes.all) { t in
                    SoundRow(t.name, t.feels, shape: SoundShape.tunes[t.id] ?? [], on: film.music?.source == .tune(t.id), playing: heard == t.id) { if let u = Files.music(t.id) { hear(u, t.id) } } use: { put(.tune(t.id), "Play “\(t.name)”") }.accessibilityIdentifier("tune-\(t.id)")
                }
                if case .file(let n, let name)? = film.music?.source { SoundRow(name, "Your own music", shape: SoundShape.voice(n), on: true, playing: heard == n) { if let u = Files(shelf: studio.shelf, film: film.id).url(n) { hear(u, n) } } use: {} }
                SoundRow("No music", "Only the voice and the sounds", icon: "speaker.slash", on: film.music == nil) {} use: { player?.stop(); heard = nil; studio.change(film.id, "Take the music out") { $0.music = nil } }
                Row("Use your own music") { files = true }.accessibilityIdentifier("own-music")
                if let m = film.music {
                    Section2("How loud"); Ruler(value: Binding(get: { m.volume }, set: { v in player?.volume = Float(v); studio.change(film.id, "Change how loud the music is") { $0.music?.volume = v } }), range: 0.05...1, step: 0.05, ends: ("Soft", "Loud"), name: "Loudness", say: { "\(Int($0 * 100)) percent" })
                    Switch("Softer while someone speaks", on: Binding(get: { m.stepsBack }, set: { v in studio.change(film.id, "Change how the music makes room for the voice") { $0.music?.stepsBack = v } })).padding(.top, 10)
                }
                Aside("The six pieces were made for Stillway. You can use them in any film, anywhere. For your own music, make sure you’re allowed to use it before you post.").padding(.top, 20)
            }.sides()
        }.onDisappear { player?.stop() }
        .fileImporter(isPresented: $files, allowedContentTypes: [.audio]) { r in if case .success(let u) = r { if let n = AudioIn.copy(u, film.id, studio.shelf) { put(.file(n, name: u.deletingPathExtension().lastPathComponent), "Use your own music"); if let f = Files(shelf: studio.shelf, film: film.id).url(n) { hear(f, n) } } else { trouble = true } } }
        .alert("That file couldn’t be played.", isPresented: $trouble) { Button("OK") {} } message: { Text("Songs bought or streamed in the Music app are protected. MP3, M4A and WAV files work.") }
    }
    func put(_ s: Music.Source, _ what: String) { studio.change(film.id, what) { $0.music = Music(s, volume: $0.music?.volume ?? 0.6, stepsBack: $0.music?.stepsBack ?? true) } }
    func hear(_ u: URL, _ id: String) {
        guard !Demo.still else { return }
        player?.stop(); if heard == id { heard = nil; return }
        player = try? AVAudioPlayer(contentsOf: u); player?.volume = Float(film.music?.volume ?? 0.6); player?.play(); heard = id
        Task { while heard == id, player?.isPlaying == true { try? await Task.sleep(for: .milliseconds(250)) }; if heard == id { heard = nil } }
    }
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
                    Section2("Style"); HStack(spacing: 10) {
                        ForEach(Captions.Style.allCases) { s in
                            Button { put { $0.style = s }; UISelectionFeedbackGenerator().selectionChanged() } label: {
                                VStack(alignment: .leading, spacing: 7) {
                                    Color.clear.frame(height: 96).overlay { Still(film: { var f = film; f.captions.style = s; f.captions.size = .large; f.shape = .square; return f }(), at: moment, most: 220).frame(width: 118, height: 118) }.clipShape(RoundedRectangle(cornerRadius: 6))
                                    HStack(spacing: 6) { Text(s.name).font(c.style == s ? .smallStrong : .small).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.8); if c.style == s { Dot(.here, 6) } }
                                }
                            }.buttonStyle(Bare()).accessibilityLabel(s.name).accessibilityAddTraits(c.style == s ? .isSelected : []).accessibilityIdentifier("captions-\(s.rawValue)")
                        }
                    }.padding(.top, 10)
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
        Page("Title and ending", back: { save(); studio.path.removeLast() }) {
            VStack(alignment: .leading, spacing: 0) {
                Still(film: film, at: on == 2 || on == 3 || (film.opening == nil && film.closing != nil) ? Timing(film).length - 1.4 : 1.4).padding(.top, 6)
                Section2("At the beginning")
                WriteBox(text: $open, hint: "Nothing", lines: 1...3).focused($on, equals: 0).accessibilityIdentifier("title-open")
                WriteBox(text: $open2, hint: "A second line, if you like", lines: 1...2, font: .body2).focused($on, equals: 1).padding(.top, 8)
                if film.opening != nil { Switch("Over the first picture", "Off: it stands alone on black", on: Binding(get: { film.opening?.overPicture ?? true }, set: { v in studio.change(film.id, "Change the title") { $0.opening?.overPicture = v } })) }
                Section2("At the end")
                WriteBox(text: $end, hint: "Nothing", lines: 1...3).focused($on, equals: 2).accessibilityIdentifier("title-end")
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
        Page("Quick check") {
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
