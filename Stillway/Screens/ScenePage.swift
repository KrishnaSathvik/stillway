import PhotosUI
import StillwayKit
import SwiftUI

/// One scene: what you see, what you hear, how long.
struct SceneScreen: View {
    @Environment(Studio.self) private var studio
    let film: Film
    @State var start: Scene.ID
    @State private var words = ""
    @State private var picking = false
    @State private var item: [PhotosPickerItem] = []
    @State private var loading = false
    @State private var sheet: Ask?
    @State private var length: Double?
    @State private var trouble = false
    @State private var more = false
    @FocusState private var typing: Bool
    enum Ask: Identifiable { case name, move, frame, trim, text, sound, look, join, people, earlier, make, send(Film); var id: String { "\(self)".prefix(6).description } }

    var s: Scene { film[start] ?? film.scenes[0] }
    var i: Int { film.index(s.id) ?? 0 }
    var timing: Timing { Timing(film) }
    func edit(_ what: String, _ f: @escaping (inout Scene) -> Void) { let id = s.id; studio.change(film.id, what) { if var x = $0[id] { f(&x); $0[id] = x } } }

    var body: some View {
        Page("Scene \(i + 1) of \(film.scenes.count)", back: { saveWords(); studio.path.removeLast() }) {
            VStack(alignment: .leading, spacing: 0) {
                picture.padding(.top, 4)
                Button { sheet = .name } label: { Headline(one: s.name, size: .big) }.buttonStyle(Bare()).padding(.top, 18).accessibilityHint("Changes the name").accessibilityIdentifier("scene-name")
                if s.picture == nil, !s.see.isEmpty { Text("Show: \(s.see.lowercasedFirst)").font(.body2).foregroundStyle(Color.quiet).padding(.top, 4) }
                said.padding(.top, 18)
                long.padding(.top, 22)
                rows.padding(.top, 14)
            }.sides()
        } trail: {
            HStack(spacing: 0) {
                step(-1, "chevron.left", "Scene before"); step(1, "chevron.right", "Next scene")
                Menu {
                    Button(s.locked ? "Unlock this scene" : "Lock this scene") { edit(s.locked ? "Unlock \(s.name)" : "Lock \(s.name)") { $0.locked.toggle() } }
                    Button("Show it twice") { let id = s.id; studio.change(film.id, "Copy \(s.name)") { f in if let i = f.index(id) { var c = f.scenes[i]; c.id = UUID(); c.name += " again"; f.scenes.insert(c, at: i + 1) } } }
                    Button("Split in two") { split() }.disabled(timing.slots[i].length < 3)
                    if i + 1 < film.scenes.count { Button("Make one scene of this and the next") { let id = s.id; studio.change(film.id, "Join two scenes") { $0.merge(id) }; words = film[id]?.words ?? words; refresh() } }
                    Divider()
                    Button("Take this scene out", role: .destructive) { out() }.disabled(film.scenes.count < 2)
                } label: { Icon("ellipsis", 18).frame(width: 44, height: 44) }.accessibilityLabel("More").accessibilityIdentifier("more").padding(.trailing, -12)
            }
        }
        .photosPicker(isPresented: $picking, selection: $item, maxSelectionCount: 1, matching: .any(of: [.images, .videos]))
        .onChange(of: item) { if let x = $1.first { item = []; bring(x) } }
        .alert("That photo couldn’t be read.", isPresented: $trouble) { Button("OK") {} } message: { Text("It may still be in iCloud. Open it in Photos first, then try again.") }
        .sheet(item: $sheet) { w in
            switch w {
            case .name: NameSheet(title: "Name the scene", text: s.name) { n in edit("Rename the scene") { $0.name = n } }
            case .move: MoveSheet(film: film, scene: s)
            case .frame: FrameSheet(film: film, scene: s)
            case .trim: TrimSheet(film: film, scene: s)
            case .text: TextSheet(film: film, scene: s)
            case .sound: SoundSheet(film: film, scene: s)
            case .look: LookSheet(film: film, scene: s)
            case .join: JoinSheet(film: film, scene: s)
            case .people: WhoSheet(film: film, scene: s, everyone: studio.people.isEmpty && studio.places.isEmpty ? nil : { studio.go(.people) })
            case .earlier: EarlierSheet(film: film, scene: s)
            case .make: MakeSheet(film: film, scene: s) { sheet = .send($0) }
            case .send(let f): SendSheet(film: f, quote: studio.quote(f)) { let id = s.id, w = f[s.id]?.wanted; studio.change(film.id, "Have \(s.name) made") { $0[id]?.wanted = w }; Task { await studio.making(film.id).touchUp(); if case .failed(let why) = studio.making(film.id).state { studio.note = .init(text: why) } } }
            }
        }
        .onAppear { words = s.words; if let d = Demo.sheet { let all: [String: Ask] = ["move": .move, "frame": .frame, "trim": .trim, "text": .text, "sound": .sound, "look": .look, "join": .join, "people": .people, "make": .make]; sheet = all[d]; if d == "more" { more = true } } }.onDisappear { saveWords() }
        .onChange(of: typing) { if !$1 { saveWords() } }
    }

    // MARK: Picture

    var picture: some View {
        let r = film.shape.ratio, making = studio.making(film.id).steps[s.id] == .working
        return ZStack {
            if s.picture != nil { Living(scene: s, film: film, length: timing.slots[i].length) }
            else { Button { picking = true } label: { SceneCard(scene: s, film: film, plus: false).overlay { VStack(spacing: 8) { Icon("plus", 22, .light); Text("Add a photo or video").font(.body2) }.foregroundStyle(Color.quiet) } }.buttonStyle(Bare()).accessibilityIdentifier("add-picture") }
            if loading || making { RoundedRectangle(cornerRadius: 8).fill(.black.opacity(0.35)); VStack(spacing: 10) { ProgressView().tint(.white); if making { Text("Being made").font(.small).foregroundStyle(.white) } } }
        }.aspectRatio(r, contentMode: .fit).frame(maxHeight: r < 1 ? 380 : 330).frame(maxWidth: .infinity)
        .overlay(alignment: .topTrailing) { if s.locked { HStack(spacing: 6) { Icon("lock.fill", 11); Text("Locked").font(.tiny) }.foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 6).background(.black.opacity(0.5), in: Capsule()).padding(10) } }
    }
    func bring(_ x: PhotosPickerItem) {
        loading = true; let id = s.id
        Task {
            let r = await PhotosIn.bring([x], into: film.id, shelf: studio.shelf) { _ in }
            if var b = r.got.first?.picture {
                // A long clip starts at its liveliest moment. It can be moved under "Which moment".
                var from = 0.0
                if b.kind == .clip, let l = b.clipLength, let u = Files(shelf: studio.shelf, film: film.id).url(b.file) { from = await PhotosIn.bestMoment(u, length: l, want: timing[id]?.length ?? 5) }
                b.focus = b.focus ?? .middle; let p = b
                studio.change(film.id, "Change the picture in \(film[id]?.name ?? "a scene")") { $0[id]?.use(p); $0[id]?.clipStart = from; $0[id]?.wanted = nil }
            } else { trouble = true }
            loading = false
        }
    }

    // MARK: Words

    var said: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What the voice says").font(.small).foregroundStyle(Color.quiet)
            WriteBox(text: $words, hint: s.ask ?? "Nothing. The picture speaks for itself.", lines: 2...8, font: .body2).focused($typing).accessibilityIdentifier("scene-words")
            if film.narrator.kind == .own, s.spoken?.made == "own", words.trimmed != s.words { Aside("This changes the captions. Your recording stays as it is.") }
            else if film.narrator.kind == .silent, !words.trimmed.isEmpty { HStack { Aside("This film has no voice, so nobody reads this."); Spacer(); Button("Pick one") { saveWords(); studio.go(.narrator(film.id)) }.buttonStyle(Words()).font(.smallStrong) } }
        }
    }
    func saveWords() {
        let t = words.trimmed; guard t != s.words else { return }
        let id = s.id; studio.change(film.id, "Change the words in \(s.name)") { $0.say(t, in: id) }
    }
    func refresh() { words = film[start]?.words ?? "" }

    // MARK: Length

    var long: some View {
        let now = length ?? timing.slots[i].length, low = PlanMaker.least(s, pace: film.narrator.pace)
        return VStack(alignment: .leading, spacing: 4) {
            HStack { Text("Length").font(.small).foregroundStyle(Color.quiet); Spacer(); Text(String(format: "%.1f seconds", now)).font(.smallStrong).monospacedDigit() }
            Ruler(value: Binding(get: { max(now, low) }, set: { length = max($0, low) }), range: 1...max(16, (now + 4).rounded(.up)), step: 0.1, ends: ("1 second", Say.length(max(16, (now + 4).rounded(.up)))), name: "Length", say: { String(format: "%.1f seconds", $0) }) { if let l = length { edit("Change the length of \(s.name)") { $0.length = l }; length = nil } }
            if s.hasWords { HStack { Aside(now < low + 0.06 ? "As short as the voice allows" : s.length == nil ? "As long as the voice needs" : "Set by you"); Spacer(); if s.length != nil { Button("Let the voice decide") { edit("Let the voice set the length") { $0.length = nil } }.buttonStyle(Words(color: .quiet)).font(.small) } } }
        }
    }

    // MARK: The rest

    var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let p = s.picture {
                Row(p.kind == .clip ? "Change the video" : "Change the photo") { picking = true }.accessibilityIdentifier("change-picture")
                if s.pictures.count > 1 { Row("Earlier pictures", "\(s.pictures.count - 1)") { sheet = .earlier } }
                if p.kind == .clip { Row("Which moment", "From \(Say.clock(s.clipStart))") { sheet = .trim } }
                Row("How it moves", s.move.kind.name) { sheet = .move }.accessibilityIdentifier("movement")
                Row("Which part shows", s.frame.whole ? "All of it" : s.frame.at == nil && s.frame.zoom == 1 ? "Chosen for you" : "Set by you") { sheet = .frame }.accessibilityIdentifier("framing")
            }
            Row("Words on the picture", s.text?.text ?? "None") { sheet = .text }.accessibilityIdentifier("screen-words")
            if studio.painter != nil { Row(s.picture == nil ? "Let AI make a picture" : "Let AI change or move it", makes) { sheet = .make }.accessibilityIdentifier("have-made") }
            More(title: "More choices", detail: "Colors, sound, people", open: $more) {
                if s.picture != nil { Row("Colors", s.look?.name ?? "Like the film") { sheet = .look } }
                Row("Background sound", SoundSheet.name(s)) { sheet = .sound }
                if i > 0 { Row("How it starts", (s.join ?? film.join).name) { sheet = .join } }
                Row("People and place", who) { sheet = .people }.accessibilityIdentifier("who-where")
            }
        }
    }
    var makes: String? { guard let w = s.wanted else { return nil }; return w.picture ? "Waiting" : w.moving ? "Waiting" : nil }
    var who: String { let n = studio.people.filter { s.people.contains($0.id) }.map(\.name) + studio.places.filter { $0.id == s.place }.map(\.name); return n.isEmpty ? "Not set" : n.joined(separator: ", ") }

    func step(_ d: Int, _ icon: String, _ say: String) -> some View {
        Button { saveWords(); let n = i + d; guard film.scenes.indices.contains(n) else { return }; start = film.scenes[n].id; length = nil; refresh() } label: { Icon(icon, 15).frame(width: 40, height: 44) }.buttonStyle(Bare()).disabled(!film.scenes.indices.contains(i + d)).opacity(film.scenes.indices.contains(i + d) ? 1 : 0.25).accessibilityLabel(say).accessibilityIdentifier(d > 0 ? "next-scene" : "scene-before")
    }
    func split() { let id = s.id; studio.change(film.id, "Split \(s.name)") { _ = $0.split(id) }; refresh(); studio.note = .init(text: "Now there are two.", action: "Undo", film: film.id) }
    func out() {
        let id = s.id, n = s.name; studio.path.removeLast()
        studio.change(film.id, "Take out \(n)") { $0[id] = nil }; studio.note = .init(text: "\(n) is out.", action: "Undo", film: film.id)
    }
}

/// The photo moving the way it will in the film.
struct Living: View {
    @Environment(Studio.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var still
    let scene: Scene, film: Film; var length: Double = 5
    @State private var image: UIImage?
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still || Demo.still || scene.move.kind == .still)) { t in
            let k = max(4, length), p = still || Demo.still ? 0.5 : (t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: k + 0.8)) / k
            GeometryReader { g in
                if let image {
                    let m = Self.place(scene, image.size, g.size, min(1, p))
                    ZStack {
                        if scene.frame.whole { Image(uiImage: image).resizable().scaledToFill().frame(width: g.size.width, height: g.size.height).blur(radius: 22).overlay(.black.opacity(0.28)) }
                        Image(uiImage: image).resizable().frame(width: m.width, height: m.height).scaleEffect(x: scene.frame.flipped ? -1 : 1).position(x: m.midX, y: m.midY)
                    }.frame(width: g.size.width, height: g.size.height).clipped()
                } else { Color.wash }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay { if let t = scene.text, !t.text.isEmpty { Text(t.text).font(.custom("StillwayText-Light", size: t.size == .small ? 16 : t.size == .medium ? 26 : 42)).foregroundStyle(.white).shadow(color: .black.opacity(0.4), radius: 5).multilineTextAlignment(.center).padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: t.place == .top ? .top : t.place == .bottom ? .bottom : .center) } }
        .task(id: "\(scene.picture?.file ?? "")\(scene.look ?? film.look)\(Int(scene.clipStart * 4))") {
            guard let p = scene.picture else { return }
            let i = await Thumbs.shared.image(p, files: Files(shelf: studio.shelf, film: film.id), most: 1300, at: scene.clipStart), l = scene.look ?? film.look
            image = l == .natural ? i : await Task.detached { i?.cgImage.flatMap { Looks.quick($0, l) } ?? i }.value
        }.accessibilityElement().accessibilityLabel("The picture in \(scene.name)")
    }
    /// The same sums as the film maker, for the screen.
    static func place(_ s: Scene, _ i: CGSize, _ box: CGSize, _ p: Double) -> CGRect {
        let iw = Double(max(i.width, 1)), ih = Double(max(i.height, 1)), bw = Double(box.width), bh = Double(box.height)
        let a = s.move.amount, far = 1.05 + 0.22 * a
        var z = 1.0, dx = 0.0, dy = 0.0
        switch s.move.kind {
        case .still: break
        case .closer: z = 1 + (far - 1) * p
        case .away: z = far - (far - 1) * p
        case .left: z = far; dx = 0.5 - p
        case .right: z = far; dx = p - 0.5
        case .up: z = far; dy = 0.5 - p
        case .down: z = far; dy = p - 0.5
        }
        if s.frame.whole {
            let k = min(bw / iw, bh / ih) * (1 + (z - 1) * 0.35), w = iw * k, h = ih * k
            return CGRect(x: (bw - w) / 2, y: (bh - h) / 2, width: w, height: h)
        }
        let fill = max(bw / iw, bh / ih), k = fill * s.frame.zoom * z, w = iw * k, h = ih * k, extra = max(1.05, k / fill) - 1
        var f = s.frame.at ?? s.picture?.focus ?? .middle
        if s.frame.flipped, s.frame.at == nil { f.x = 1 - f.x }
        let x = Stage.within(f.x * w - bw / 2, w - bw, drift: bw * extra, at: dx), y = Stage.within(f.y * h - bh / 2, h - bh, drift: bh * extra, at: dy)
        return CGRect(x: -x, y: -y, width: w, height: h)
    }
}

// MARK: Sheets

struct NameSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String; @State var text: String; var hint = "Name"; let done: (String) -> Void
    var body: some View { Sheet(title) { WriteBox(text: $text, hint: hint, lines: 1...2).accessibilityIdentifier("name-field"); Button("Done") { if !text.trimmed.isEmpty { done(text.trimmed) }; dismiss() }.buttonStyle(Lamp(wide: true)).padding(.top, 18).disabled(text.trimmed.isEmpty).accessibilityIdentifier("name-done") } }
}

struct MoveSheet: View {
    @Environment(Studio.self) private var studio
    let film: Film; @State var scene: Scene
    var body: some View {
        Sheet("How should it move?") {
            Living(scene: scene, film: film, length: 5).aspectRatio(max(film.shape.ratio, 1.2), contentMode: .fit).padding(.bottom, 8)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 20), GridItem(.flexible())], spacing: 0) { ForEach(Move.Kind.allCases) { k in Pick(k.name, on: scene.move.kind == k) { scene.move.kind = k; put() }.accessibilityIdentifier("move-\(k.rawValue)") } }
            if scene.move.kind != .still { Section2("How much"); Ruler(value: $scene.move.amount, range: 0...1, step: 0.02, ends: ("Barely", "A lot"), name: "How much it moves", say: { "\(Int($0 * 100)) percent" }) { put() } }
        }
    }
    func put() { let m = scene.move, id = scene.id; studio.change(film.id, "Change the movement in \(scene.name)") { $0[id]?.move = m } }
}

struct FrameSheet: View {
    @Environment(Studio.self) private var studio
    let film: Film; @State var scene: Scene
    @State private var from: Point?; @State private var zoom0: Double?
    var held: Scene { var s = scene; s.move = Move(.still); return s }
    var body: some View {
        Sheet("What should show?", "Drag to move, pinch to come closer.") {
            GeometryReader { g in
                Living(scene: held, film: film)
                    .overlay { if !scene.frame.whole { Thirds().stroke(.white.opacity(0.5), lineWidth: 0.7) } }
                    .gesture(DragGesture().onChanged { d in
                        guard !scene.frame.whole else { return }
                        let f = from ?? scene.frame.at ?? scene.picture?.focus ?? .middle; from = f
                        let r = scene.picture?.ratio ?? 1.5, k = max(g.size.width / r, g.size.height) * scene.frame.zoom
                        scene.frame.at = Point(min(1, max(0, f.x - d.translation.width / (k * r))), min(1, max(0, f.y - d.translation.height / k)))
                    }.onEnded { _ in from = nil; put() }.simultaneously(with: MagnifyGesture().onChanged { m in let z = zoom0 ?? scene.frame.zoom; zoom0 = z; scene.frame.zoom = min(3, max(1, z * m.magnification)) }.onEnded { _ in zoom0 = nil; put() }))
            }.aspectRatio(film.shape.ratio, contentMode: .fit).frame(maxHeight: 340).frame(maxWidth: .infinity)
            Section2("Closer"); Ruler(value: $scene.frame.zoom, range: 1...3, step: 0.02, ends: ("As taken", "Very close"), name: "Closer", say: { String(format: "%.1f times", $0) }) { put() }.disabled(scene.frame.whole).opacity(scene.frame.whole ? 0.35 : 1)
            Switch("Show the whole picture", "With soft edges where it doesn’t reach", on: Binding(get: { scene.frame.whole }, set: { scene.frame.whole = $0; put() }))
            Switch("Mirror it", on: Binding(get: { scene.frame.flipped }, set: { scene.frame.flipped = $0; put() }))
            if scene.frame != Frame() { Button("Let Stillway choose") { scene.frame = Frame(); put() }.buttonStyle(Words(color: .quiet)).padding(.top, 6) }
        }
    }
    func put() { let f = scene.frame, id = scene.id; studio.change(film.id, "Change what shows in \(scene.name)") { $0[id]?.frame = f } }
}
struct Thirds: SwiftUI.Shape { func path(in r: CGRect) -> Path { var p = Path(); for k in [1.0 / 3, 2.0 / 3] { p.move(to: .init(x: r.width * k, y: 0)); p.addLine(to: .init(x: r.width * k, y: r.height)); p.move(to: .init(x: 0, y: r.height * k)); p.addLine(to: .init(x: r.width, y: r.height * k)) }; return p } }

struct TrimSheet: View {
    @Environment(Studio.self) private var studio
    let film: Film; @State var scene: Scene
    var whole: Double { scene.picture?.clipLength ?? 1 }
    var shown: Double { Timing.length(of: scene, pace: film.narrator.pace) }
    var body: some View {
        Sheet("Which moment of the video?", "It shows \(Say.length(shown * scene.speed)) of \(Say.length(whole)).") {
            Living(scene: { var s = scene; s.move = Move(.still); return s }(), film: film).aspectRatio(max(film.shape.ratio, 1), contentMode: .fit).frame(maxHeight: 260).frame(maxWidth: .infinity)
            Section2("Start at \(Say.clock(scene.clipStart))")
            Ruler(value: $scene.clipStart, range: 0...max(0.2, whole - 1), step: 0.1, ends: ("0:00", Say.clock(whole)), name: "Start", say: Say.clock) { put() }
            Section2("Speed: \(scene.speed == 1 ? "normal" : scene.speed < 1 ? "\(String(format: "%.1f", 1 / scene.speed)) times slower" : "\(String(format: "%.1f", scene.speed)) times faster")")
            Ruler(value: Binding(get: { log2(scene.speed) }, set: { scene.speed = abs($0) < 0.06 ? 1 : pow(2, $0) }), range: -2...2, step: 0.05, ends: ("Slow motion", "Fast"), name: "Speed", say: { String(format: "%.1f times", pow(2, $0)) }) { put() }
            Switch("Keep its own sound", scene.hasWords ? "Quietly, under the voice" : nil, on: Binding(get: { scene.keepsClipSound }, set: { scene.keepsClipSound = $0; put() }))
        }
    }
    func put() { let x = scene; studio.change(film.id, "Change the moment in \(scene.name)") { $0[x.id]?.clipStart = x.clipStart; $0[x.id]?.speed = x.speed; $0[x.id]?.keepsClipSound = x.keepsClipSound } }
}

struct TextSheet: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let film: Film; let scene: Scene
    @State private var t = ScreenText("")
    var body: some View {
        Sheet("Words on the picture") {
            WriteBox(text: $t.text, hint: "December 2014", lines: 1...4).accessibilityIdentifier("screen-text")
            Section2("Where"); Three(ScreenText.Place.allCases, name: \.name, on: $t.place)
            Section2("Size"); Three(ScreenText.Size.allCases, name: \.name, on: $t.size)
            Button("Done") { let id = scene.id, x = t; studio.change(film.id, x.text.trimmed.isEmpty ? "Take the words off the picture" : "Put words on the picture") { $0[id]?.text = x.text.trimmed.isEmpty ? nil : ScreenText(x.text.trimmed, place: x.place, size: x.size) }; dismiss() }.buttonStyle(Lamp(wide: true)).padding(.top, 24).accessibilityIdentifier("screen-text-done")
        }.onAppear { t = scene.text ?? ScreenText("") }
    }
}
/// A few short choices next to each other.
struct Three<T: Hashable & Identifiable>: View {
    let all: [T], name: KeyPath<T, String>; @Binding var on: T
    init(_ all: [T], name: KeyPath<T, String>, on: Binding<T>) { self.all = all; self.name = name; _on = on }
    var body: some View {
        HStack(spacing: 24) { ForEach(all) { x in Button { on = x; UISelectionFeedbackGenerator().selectionChanged() } label: { VStack(spacing: 6) { Text(x[keyPath: name]).font(on == x ? .strong : .body2).foregroundStyle(on == x ? Color.ink : Color.quiet); Dot(.here, 5).opacity(on == x ? 1 : 0) }.frame(minHeight: 44) }.buttonStyle(Bare()).accessibilityAddTraits(on == x ? .isSelected : []) }; Spacer(minLength: 0) }
    }
}

struct SoundSheet: View {
    @Environment(Studio.self) private var studio
    let film: Film; let scene: Scene
    @State private var player: AVAudioPlayer?
    @State private var files = false
    @State private var heard: String?
    static func name(_ s: Scene) -> String { switch s.sound?.kind { case .place(let id)?: PlaceSounds.name(id); case .file(_, let n)?: n; case nil: "None" } }
    var now: Scene { studio[film.id]?[scene.id] ?? scene }
    var body: some View {
        Sheet("What do you hear there?", "It plays softly under this scene.") {
            SoundRow("Nothing", "Only the voice and the music", icon: "speaker.slash", on: now.sound == nil) {} use: { put(nil); player?.stop(); heard = nil }
            ForEach(PlaceSounds.all, id: \.id) { p in SoundRow(p.name, "", shape: SoundShape.voice(p.id), on: now.sound?.kind == .place(p.id), playing: heard == p.id) { if let u = Files.place(p.id) { hear(u, p.id) } } use: { put(.place(p.id)) } }
            if case .file(_, let n)? = now.sound?.kind { Pick(n, on: true) {} }
            Row("Use a sound of yours") { files = true }
            if let s = now.sound { Section2("How loud"); Ruler(value: Binding(get: { s.volume }, set: { v in let id = scene.id; player?.volume = Float(v); studio.change(film.id, "Change the loudness of the sound") { $0[id]?.sound?.volume = v } }), range: 0.05...1, step: 0.05, ends: ("Soft", "Loud"), name: "Loudness", say: { "\(Int($0 * 100)) percent" }) }
        }.onDisappear { player?.stop() }
        .fileImporter(isPresented: $files, allowedContentTypes: [.audio]) { r in if case .success(let u) = r, let n = AudioIn.copy(u, film.id, studio.shelf) { put(.file(n, name: u.deletingPathExtension().lastPathComponent)) } }
    }
    func put(_ k: Sound.Kind?) { let id = scene.id, v = now.sound?.volume ?? 0.5; studio.change(film.id, "Change the sound in \(scene.name)") { $0[id]?.sound = k.map { Sound($0, volume: v) } } }
    func hear(_ u: URL, _ id: String) {
        player?.stop(); if heard == id { heard = nil; return }
        player = try? AVAudioPlayer(contentsOf: u); player?.volume = Float(now.sound?.volume ?? 0.5); player?.play(); heard = id
        Task { while heard == id, player?.isPlaying == true { try? await Task.sleep(for: .milliseconds(250)) }; if heard == id { heard = nil } }
    }
}
enum AudioIn {
    /// Copies a sound file into the film. Gives back its name there.
    static func copy(_ u: URL, _ film: Film.ID, _ shelf: Shelf) -> String? {
        let open = u.startAccessingSecurityScopedResource(); defer { if open { u.stopAccessingSecurityScopedResource() } }
        guard (try? AVAudioFile(forReading: u)) != nil else { return nil }
        let n = "sound-\(UUID().uuidString.prefix(8)).\(u.pathExtension)", to = shelf.file(n, in: film)
        try? FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
        return (try? FileManager.default.copyItem(at: u, to: to)) == nil ? nil : n
    }
}
import AVFoundation

struct LookSheet: View {
    @Environment(Studio.self) private var studio
    let film: Film; let scene: Scene
    var now: Scene { studio[film.id]?[scene.id] ?? scene }
    var body: some View {
        Sheet("Colors in this scene") {
            Pick("Like the film", film.look.name, on: now.look == nil) { put(nil) }
            LookGrid(picture: scene.picture, film: film.id, on: now.look) { put($0) }.padding(.top, 16)
        }
    }
    func put(_ l: Look?) { let id = scene.id; studio.change(film.id, "Change the colors of \(scene.name)") { $0[id]?.look = l } }
}
struct LookGrid: View {
    let picture: Picture?, film: Film.ID, on: Look?; let act: (Look) -> Void
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 14) {
            ForEach(Look.allCases) { l in
                Button { act(l); UISelectionFeedbackGenerator().selectionChanged() } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Photo(picture: picture, film: film, look: l, most: 320).frame(height: 78)
                        HStack(spacing: 6) { Text(l.name).font(on == l ? .smallStrong : .small).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.8); if on == l { Dot(.here, 6) } }
                    }
                }.buttonStyle(Bare()).accessibilityLabel(l.name).accessibilityAddTraits(on == l ? .isSelected : []).accessibilityIdentifier("look-\(l.rawValue)")
            }
        }
    }
}

struct JoinSheet: View {
    @Environment(Studio.self) private var studio
    let film: Film; let scene: Scene
    var now: Scene { studio[film.id]?[scene.id] ?? scene }
    var body: some View {
        Sheet("How does it start?") {
            ForEach(Join.allCases) { j in
                Button { let id = scene.id; studio.change(film.id, "Change how \(scene.name) begins") { $0[id]?.join = j }; UISelectionFeedbackGenerator().selectionChanged() } label: {
                    HStack(spacing: 18) { JoinMark(film: film, scene: scene, join: j).frame(width: 118, height: 44); Text(j.name).font((now.join ?? film.join) == j ? .strong : .body2).foregroundStyle(Color.ink); Spacer(); Dot(.here).opacity((now.join ?? film.join) == j ? 1 : 0) }.padding(.vertical, 9).hair().contentShape(Rectangle())
                }.buttonStyle(Bare()).accessibilityLabel(j.name).accessibilityAddTraits((now.join ?? film.join) == j ? .isSelected : [])
            }
            Button("Use this between all scenes") { let j = now.join ?? film.join; studio.change(film.id, "Change how scenes begin") { f in f.join = j; for i in f.scenes.indices { f.scenes[i].join = nil } } }.buttonStyle(Words(color: .quiet)).padding(.top, 6)
        }
    }
}

/// The scene before and this one, halfway through the change.
struct JoinMark: View {
    let film: Film, scene: Scene, join: Join
    var body: some View {
        let i = film.index(scene.id) ?? 0, before = film.scenes[max(0, i - 1)]
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, half = w / 2
            ZStack(alignment: .leading) {
                switch join {
                case .blend:
                    SceneCard(scene: before, film: film, most: 260, corner: 0, plus: false).frame(width: w * 0.68, height: h)
                    SceneCard(scene: scene, film: film, most: 260, corner: 0, plus: false).frame(width: w * 0.68, height: h).mask(LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .center)).offset(x: w * 0.32)
                case .slide:
                    SceneCard(scene: before, film: film, most: 260, corner: 0, plus: false).frame(width: half, height: h)
                    SceneCard(scene: scene, film: film, most: 260, corner: 0, plus: false).frame(width: w * 0.62, height: h).shadow(color: .black.opacity(0.5), radius: 5, x: -2).offset(x: w * 0.38)
                default:
                    SceneCard(scene: before, film: film, most: 260, corner: 0, plus: false).frame(width: half, height: h)
                    SceneCard(scene: scene, film: film, most: 260, corner: 0, plus: false).frame(width: half, height: h).offset(x: half)
                    if join != .cut { LinearGradient(colors: [.clear, join == .dark ? .black : .white, .clear], startPoint: .leading, endPoint: .trailing).frame(width: w * 0.66, height: h).offset(x: w * 0.17) }
                }
            }.frame(width: w, height: h, alignment: .leading)
        }.clipShape(RoundedRectangle(cornerRadius: 5)).accessibilityHidden(true)
    }
}

struct WhoSheet: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let film: Film; let scene: Scene; var everyone: (() -> Void)?
    @State private var new: CardKind?
    var now: Scene { studio[film.id]?[scene.id] ?? scene }
    var body: some View {
        Sheet("Who is in it, and where?", "Later you can ask for “the scenes with \(studio.people.first?.name ?? "Priya")” by name.") {
            Section2("People")
            ForEach(studio.people) { p in Pick(p.name, on: now.people.contains(p.id)) { let id = scene.id; studio.change(film.id, "Change who is in \(scene.name)") { f in if let k = f[id]?.people.firstIndex(of: p.id) { f[id]?.people.remove(at: k) } else { f[id]?.people.append(p.id) } } } }
            Row("Add a person") { new = .person }
            Section2("Place")
            ForEach(studio.places) { p in Pick(p.name, on: now.place == p.id) { let id = scene.id, to = now.place == p.id ? nil : p.id; studio.change(film.id, "Change where \(scene.name) is") { $0[id]?.place = to } } }
            Row("Add a place") { new = .place }
            if let everyone { Button("See everyone you’ve added") { dismiss(); everyone() }.buttonStyle(Words(color: .quiet)).padding(.top, 8).accessibilityIdentifier("see-everyone") }
        }.sheet(item: $new) { k in NameSheet(title: k == .person ? "Who is it?" : "Which place?", text: "") { n in
            let id = scene.id
            if k == .person { let p = Person(name: n); studio.people.append(p); studio.change(film.id, "Change who is in \(scene.name)") { $0[id]?.people.append(p.id) } } else { let p = Place(name: n); studio.places.append(p); studio.change(film.id, "Change where \(scene.name) is") { $0[id]?.place = p.id } }
        } }
    }
}

struct EarlierSheet: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let film: Film; let scene: Scene
    var body: some View {
        Sheet("Pictures you’ve had here") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                ForEach(scene.pictures) { p in Button { let id = scene.id; studio.change(film.id, "Go back to an earlier picture") { $0[id]?.use(p) }; dismiss() } label: { Photo(picture: p, film: film.id).frame(height: 116).overlay(alignment: .bottomLeading) { if p.id == scene.picture?.id { Dot(.here, 9).padding(9) } } }.buttonStyle(Bare()).accessibilityLabel(p.id == scene.picture?.id ? "The picture now" : "An earlier picture") }
            }
        }
    }
}

/// Asking a service for this one scene. The price is on the button.
struct MakeSheet: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let film: Film; let scene: Scene; let next: (Film) -> Void
    @State private var w = Wanted()
    @State private var ask = ""
    var wanted: Wanted { var x = w; x.ask = ask.trimmed == scene.see.trimmed ? "" : ask.trimmed; x.from = studio.painter ?? .fal; return x }
    /// Only this scene: nothing else that may be waiting is bought along with it.
    var asked: Film { var f = film; for i in f.scenes.indices { f.scenes[i].wanted = nil }; f[scene.id]?.wanted = wanted; f.narrator.kind = .silent; return f }
    var quote: Quote { studio.quote(asked) }
    var body: some View {
        Sheet(scene.picture == nil ? "What should it show?" : "New, or moving?") {
            if scene.picture != nil {
                Pick("Make this picture move", on: !w.picture) { w.picture = false; w.moving = true }.disabled(studio.keys[.fal] == nil)
                Pick("Make a new picture", on: w.picture) { w.picture = true; w.moving = false }.padding(.bottom, 14)
            }
            WriteBox(text: $ask, hint: w.picture ? "An old radio on a wooden table, morning light" : "He looks up and smiles", lines: 2...6, font: .body2).accessibilityIdentifier("make-ask")
            if w.picture, studio.keys[.fal] != nil { Switch("Let it move too", "A few seconds of real movement", on: $w.moving).padding(.top, 8) }
            if !studio.likeness(scene).isEmpty { Aside("It will look like \(Say.list(studio.people.filter { scene.people.contains($0.id) }.map(\.name) + studio.places.filter { $0.id == scene.place }.map(\.name))), from the photos you added.").padding(.top, 10) }
            Button("Make it for \(Say.money(quote.total))") { let f = asked; dismiss(); Task { try? await Task.sleep(for: .seconds(0.45)); next(f) } }.buttonStyle(Lamp(wide: true)).padding(.top, 20).disabled(quote.isFree || (w.picture && ask.trimmed.isEmpty)).accessibilityIdentifier("make-one")
            Aside("Prices from \(studio.painter?.name ?? "the company"), \(studio.book.checked).").frame(maxWidth: .infinity).padding(.top, 10)
        }.onAppear { w = Wanted(picture: scene.picture?.kind != .photo || studio.keys[.fal] == nil, moving: scene.picture?.kind == .photo && studio.keys[.fal] != nil); ask = scene.wanted?.ask ?? (scene.picture == nil ? scene.see : "") }
    }
}
