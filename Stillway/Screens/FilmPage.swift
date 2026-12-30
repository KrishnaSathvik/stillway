import StillwayKit
import SwiftUI

/// The film, all its scenes at once, and one box to ask for changes.
struct FilmScreen: View {
    @Environment(Studio.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var still
    let film: Film
    @State private var player = Player()
    @State private var text = ""
    @State private var answer: Asker.Answer?
    @State private var busy = false
    @State private var thinking = false
    @State private var before: Film?
    @State private var showBefore = false
    @State private var told: String?
    @State private var grown: CGFloat = 0
    @State private var full = false
    @State private var sheet: Ask?
    @State private var keyboard = false
    @State private var lamp: CGFloat = 150
    @FocusState private var typing: Bool
    enum Ask: Identifiable { case name, send(Film, Quote); var id: String { switch self { case .name: "name"; case .send: "send" } } }

    var making: Making { studio.making(film.id) }
    var proposal: Asker.Proposal? { if case .change(let p)? = answer { p } else { nil } }
    var timing: Timing { Timing(film) }

    var body: some View {
        framed
        .onAppear { appear() }
        .onDisappear { player.pause() }
        .onChange(of: film) { filmChanged() }
        .onChange(of: text) { read() }.onChange(of: player.scene) { if text.contains("this") { read() } }
        .onChange(of: proposal?.scenes ?? []) { _, n in shine(n) }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in withAnimation(.smooth(duration: 0.3)) { keyboard = true } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in withAnimation(.smooth(duration: 0.3)) { keyboard = false } }
        .fullScreenCover(isPresented: $full) { Cinema(film: film) }
        .sheet(item: $sheet) { s in
            switch s {
            case .name: StorySheet(film: film)
            case .send(let f, let q): SendSheet(film: f, quote: q) { apply(f, title: "Make new pictures") }
            }
        }
    }
    func appear() {
        player.show(film, shelf: studio.shelf)
        if text.isEmpty { text = Demo.asked }
        if film.stage == .made { Task { await making.touchUp() } }
    }
    func filmChanged() {
        showBefore = false; player.show(film, shelf: studio.shelf)
        if !busy, making.state != .working { Task { await making.touchUp() } }
    }
    func shine(_ n: [Scene.ID]) { grown = 0; if !n.isEmpty { withAnimation(still ? nil : .smooth(duration: 0.55)) { grown = 1 } } }

    var framed: some View {
        table
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .safeAreaInset(edge: .bottom, spacing: 0) { ask }
        .background(Color.paper).toolbar(.hidden, for: .navigationBar)
    }
    var header: some View {
        Top(title: film.title, back: { studio.path = [] }) {
            Menu {
                Button("Name and description") { sheet = .name }
                Button("Order of scenes") { studio.go(.order(film.id)) }
                Button("Make a copy") { if let c = studio.copy(film.id) { studio.note = .init(text: "This is the copy."); studio.path = [.film(c)] } }
                Button("Earlier versions") { studio.go(.versions(film.id)) }
                Button("Quick check") { studio.go(.check(film.id)) }
                Button("Shorter version") { studio.go(.cut(film.id, nil)) }
                Divider()
                Button("Move to trash", role: .destructive) { studio.path = []; studio.trash(film.id) }
            } label: { Icon("ellipsis", 18).frame(width: 44, height: 44) }.accessibilityLabel("More").accessibilityIdentifier("more")
            // The light belongs to the change while one is being asked for.
            Button { player.pause(); studio.go(.save(film.id)) } label: { HStack(spacing: 7) { Icon("square.and.arrow.down", 14, .medium); Text("Save") } }.buttonStyle(Keep(strong: !hasLamp)).accessibilityLabel("Save").accessibilityIdentifier("save")
        }
    }
    /// Sizes for this phone, with or without the keyboard.
    struct Plan { let w: CGFloat, ph: CGFloat, pw: CGFloat, gap: CGFloat, sh: CGFloat; var top: CGFloat = 8 }
    func plan(_ size: CGSize) -> Plan {
        let w = size.width - 40, ratio = CGFloat(film.shape.ratio)
        let most: CGFloat = keyboard ? min(168, size.height * 0.36) : size.height * (ratio < 1 ? 0.5 : 0.46)
        let ph = min(w / ratio, most)
        return Plan(w: w, ph: ph, pw: ph * ratio, gap: keyboard ? 14 : 24, sh: keyboard ? 40 : 64)
    }
    var table: some View { GeometryReader { g in laid(plan(g.size), g.size) } }
    func laid(_ m: Plan, _ size: CGSize) -> some View {
        let strip = Strip(timing: timing, width: m.w), below = m.top + m.ph + m.gap
        return ZStack(alignment: .top) {
            VStack(spacing: 0) {
                screen.frame(width: m.pw, height: m.ph)
                scenes(strip, m.sh).padding(.top, m.gap).frame(width: m.w, height: m.gap + m.sh, alignment: .topLeading)
                if !keyboard { under(strip).padding(.top, 9) } else { Spacer(minLength: 0) }
            }.padding(.top, m.top).frame(maxWidth: .infinity)
            wedge(m, strip)
            head(strip, y: below, h: m.sh)
            rays(m, strip, size)
        }
    }
    @ViewBuilder func wedge(_ m: Plan, _ strip: Strip) -> some View {
        if let id = player.scene, let r = strip.frame(id) {
            Wedge(top: CGRect(x: 20 + (m.w - m.pw) / 2, y: m.top, width: m.pw, height: m.ph), x0: 20 + r.minX, x1: 20 + r.maxX, y: m.top + m.ph + m.gap).animation(still ? nil : .smooth(duration: 0.3), value: id)
        }
    }
    /// What will change, large, the way it will look, with the lamp's light on it.
    @ViewBuilder func rays(_ m: Plan, _ strip: Strip, _ size: CGSize) -> some View {
        if let p = proposal, !p.scenes.isEmpty {
            let y0 = m.top + m.ph + m.gap + m.sh, lampAt = CGPoint(x: size.width - 28 - lamp / 2, y: size.height + 16)
            let n = p.scenes.count, gap: CGFloat = n > 8 ? 3 : 6, w = min((m.w - gap * CGFloat(n - 1)) / CGFloat(n), 168), room = size.height - y0 - 28 - 42 - 60, h = min(room, max(w * 1.5, 150), 250)
            let left = 20 + (m.w - w * CGFloat(n) - gap * CGFloat(n - 1)) / 2
            if h > 70 {
                let top = y0 + 28 + max(0, (room - h) / 2), names = w >= 56
                ZStack(alignment: .topLeading) {
                    ForEach(Array(p.scenes.enumerated()), id: \.element) { i, id in
                        if let x = p.film[id] ?? film[id] {
                            VStack(alignment: .leading, spacing: 6) {
                                SceneCard(scene: x, film: p.film, most: 500, corner: w < 40 ? 3 : 6, plus: false).frame(width: w, height: h).opacity(p.film[id] == nil ? 0.3 : 1)
                                if names { Text(x.name).font(.tiny).foregroundStyle(Color.ink).lineLimit(2).multilineTextAlignment(.leading).minimumScaleFactor(0.85).frame(width: w, height: 34, alignment: .topLeading) }
                            }.offset(x: left + CGFloat(i) * (w + gap), y: top)
                        }
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).transition(.opacity).accessibilityElement().accessibilityLabel("What will change: \(Say.list(p.scenes.compactMap { (p.film[$0] ?? film[$0])?.name }))")
                Rays(from: lampAt, to: p.scenes.indices.map { CGPoint(x: left + CGFloat($0) * (w + gap) + w / 2, y: top + h + (names ? 50 : 12)) }, up: true, grown: grown, spread: min(90, lamp * 0.5)).padding(.bottom, -20)
            } else {
                Rays(from: lampAt, to: p.scenes.compactMap { id in strip.frame(id).map { CGPoint(x: 20 + $0.midX, y: y0 + 11) } }, up: true, grown: grown, spread: min(90, lamp * 0.5)).padding(.bottom, -20)
            }
        }
    }

    // MARK: The picture

    var screen: some View {
        ZStack {
            Color.black
            Picture2(player: player.av)
            if let t = player.trouble { Text(t).font(.small).foregroundStyle(.white).padding(20).multilineTextAlignment(.center) } else if !player.ready { ProgressView().tint(.white) }
            if showBefore { Text("Before").font(.smallStrong).foregroundStyle(.black).padding(.horizontal, 12).padding(.vertical, 6).background(.white, in: Capsule()).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(12) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8)).contentShape(Rectangle()).onTapGesture { if typing { typing = false } else { player.toggle() } }
        .overlay(alignment: .bottomLeading) { if !player.playing, !keyboard { Button { player.toggle() } label: { Image(systemName: "play.fill").font(.system(size: 17)).foregroundStyle(Color(white: 0.06)).offset(x: 1).frame(width: 46, height: 46).background(.white, in: Circle()) }.buttonStyle(Bare()).padding(12).accessibilityLabel("Play").accessibilityIdentifier("play").transition(.opacity) } }
        .overlay(alignment: .bottomTrailing) { if !player.playing, !keyboard { Button { player.pause(); full = true } label: { Icon("arrow.up.left.and.arrow.down.right", 14).foregroundStyle(.white).frame(width: 46, height: 46) }.buttonStyle(Bare()).padding(8).shadow(color: .black.opacity(0.4), radius: 6).accessibilityLabel("Full screen").accessibilityIdentifier("full") } }
        .accessibilityElement(children: .contain).accessibilityLabel("\(film.title), \(Say.length(timing.length))")
    }

    // MARK: All scenes at once

    func scenes(_ s: Strip, _ h: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(film.scenes.enumerated()), id: \.element.id) { i, x in
                let r = s.frames[i], hit = proposal?.scenes.contains(x.id) ?? false
                SceneCard(scene: x, film: film, most: 260, corner: r.width < 20 ? 2 : 4, plus: false).frame(width: r.width, height: h).opacity(proposal != nil && !hit ? 0.4 : 1).offset(x: r.minX)
                if let st = making.steps[x.id], making.state == .working { Dot(st == .done ? .done : .change, 6).offset(x: r.midX - 3, y: h + 7) }
            }
        }.frame(width: s.width, height: h, alignment: .topLeading).contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { player.seek(s.time($0.location.x), done: false) }.onEnded { player.seek(s.time($0.location.x)) })
        .accessibilityElement().accessibilityLabel("Scenes").accessibilityValue(player.scene.flatMap { film[$0]?.name } ?? "").accessibilityAdjustableAction { d in
            guard let id = player.scene, let i = film.index(id) else { return }
            let n = min(max(0, i + (d == .increment ? 1 : -1)), film.scenes.count - 1); player.seek(timing.slots[n].start + 0.9)
        }.accessibilityIdentifier("strip")
    }
    /// The blue line: this is the moment on the screen.
    func head(_ s: Strip, y: CGFloat, h: CGFloat) -> some View {
        let x = 20 + s.x(player.time)
        return Canvas { c, _ in
            c.fill(Path(CGRect(x: x - 2, y: y - 6, width: 4, height: h + 11)), with: .color(.paper))
            c.fill(Path(CGRect(x: x - 1, y: y - 6, width: 2, height: h + 11)), with: .color(.here)); c.fill(Path(ellipseIn: CGRect(x: x - 4.5, y: y - 10, width: 9, height: 9)), with: .color(.here))
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    @ViewBuilder func under(_ s: Strip) -> some View {
        if proposal?.scenes.isEmpty != false {
            VStack(spacing: 0) {
                HStack {
                    if let id = player.scene, let x = film[id] { Button { player.pause(); studio.go(.scene(film.id, id)) } label: { HStack(spacing: 6) { Text(x.name).font(.strong).foregroundStyle(Color.ink).lineLimit(1); Icon("chevron.right", 11, .medium).foregroundStyle(Color.faint) }.frame(minHeight: 44) }.buttonStyle(Bare()).accessibilityLabel("Change \(x.name)").accessibilityIdentifier("open-scene") }
                    Spacer()
                    Text("\(Say.clock(player.time)) of \(Say.clock(timing.length))").font(.small).monospacedDigit().foregroundStyle(Color.quiet)
                }.sides()
                Told(film: film, now: player.scene) { id in if let t = timing[id] { player.seek(t.start + min(0.9, t.length / 2)) } }.padding(.top, 2)
                if let told { changed(told) } else if film.stage == .made, !owed.isFree { waits }
                tools.hair(.top)
            }.animation(still ? nil : .easeOut(duration: 0.25), value: player.scene)
        }
    }
    static let all: [(String, String)] = [("Words", "text.alignleft"), ("Voice", "waveform"), ("Music", "music.note"), ("Captions", "captions.bubble"), ("Colors", "circle.lefthalf.filled"), ("Titles", "textformat")]
    func page(_ n: String) -> Route { switch n { case "Words": .words(film.id); case "Voice": .narrator(film.id); case "Music": .music(film.id); case "Captions": .captions(film.id); case "Colors": .colors(film.id); default: .titles(film.id) } }
    func tool(_ n: String, _ i: String) -> some View {
        Button { player.pause(); studio.go(page(n)) } label: { VStack(spacing: 6) { Icon(i, 17).frame(height: 20); Text(n).font(.tiny).lineLimit(1).fixedSize() }.foregroundStyle(Color.ink).frame(minHeight: 58).contentShape(Rectangle()) }.buttonStyle(Bare()).accessibilityLabel(n).accessibilityIdentifier("tool-\(n)")
    }
    /// All of them next to each other. With very large text they go on to the side, and fade there.
    var tools: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { ForEach(Array(Self.all.enumerated()), id: \.element.0) { i, t in if i > 0 { Spacer(minLength: 6) }; tool(t.0, t.1) } }.sides()
            ScrollView(.horizontal) { HStack(spacing: 26) { ForEach(Self.all, id: \.0) { tool($0.0, $0.1) } }.padding(.leading, 20).padding(.trailing, 44) }.scrollIndicators(.hidden).goesOn()
        }
    }
    /// Something a service still has to make. It waits until the price is accepted.
    var owed: Quote { studio.quote(film) }
    var waits: some View {
        let n = Set(owed.lines.map(\.scene)).count
        return HStack(spacing: 18) {
            HStack(spacing: 8) { Dot(.change, 6); Text("\(Say.count(n, "scene")) \(n == 1 ? "waits" : "wait") for \(Say.list(owed.services.map(\.name)))").font(.small).foregroundStyle(Color.ink).lineLimit(1) }
            Spacer(minLength: 0)
            Button("Make for \(Say.money(owed.total))") { sheet = .send(film, owed) }.font(.smallStrong).accessibilityIdentifier("make-waiting")
        }.foregroundStyle(Color.ink).buttonStyle(Bare()).frame(minHeight: 48).sides().hair(.top)
    }
    func changed(_ what: String) -> some View {
        HStack(spacing: 18) {
            HStack(spacing: 8) { Dot(.done, 6); Text(what).font(.small).foregroundStyle(Color.ink).lineLimit(1) }
            Spacer(minLength: 0)
            if before != nil { Button(showBefore ? "See after" : "See before") { showBefore.toggle(); if let b = showBefore ? before : film { player.show(b, shelf: studio.shelf) } }.font(.smallStrong).accessibilityIdentifier("see-before") }
            Button("Undo") { showBefore = false; if let w = studio.undo(film.id) { self.told = nil; before = nil; studio.note = .init(text: "Taken back: \(w.lowercasedFirst).") } }.font(.smallStrong).accessibilityIdentifier("undo")
        }.foregroundStyle(Color.ink).buttonStyle(Bare()).frame(minHeight: 48).sides().hair(.top)
    }

    // MARK: The box

    /// The lamp sits on top of what was written, so its light has a clear way up to the scenes.
    var ask: some View {
        VStack(alignment: .leading, spacing: 0) {
            if text.isEmpty, film.stage == .made {
                Group { if typing { tags(nil) } else { ViewThatFits(in: .horizontal) { tags(3); tags(2); tags(nil) } } }.padding(.bottom, 10)
            }
            VStack(alignment: .trailing, spacing: 0) {
                if hasLamp { Button { act() } label: { if busy || thinking { HStack(spacing: 9) { ProgressView().tint(.paper); Text(thinking ? "Thinking" : "Changing") } } else { Text(lampWords) } }.buttonStyle(Lamp()).disabled(busy || thinking).onGeometryChange(for: CGFloat.self) { $0.size.width } action: { lamp = $0 }.padding([.top, .horizontal], 8).transition(.scale(scale: 0.9, anchor: .bottomTrailing).combined(with: .opacity)).accessibilityIdentifier("change") }
                TextField("", text: $text, prompt: Text(typing ? "Say what to change" : "Or say what to change").foregroundStyle(Color.faint), axis: .vertical).font(.lead).tracking(-0.3).lineLimit(1...3).tint(.change).focused($typing).submitLabel(.done).padding(.horizontal, 20).padding(.vertical, 15).accessibilityIdentifier("ask")
                    .onChange(of: text) { if $1.contains("\n") { text = $1.replacingOccurrences(of: "\n", with: ""); act() } }
            }.frame(maxWidth: .infinity, alignment: .leading).overlay(RoundedRectangle(cornerRadius: 34, style: .circular).strokeBorder(typing ? Color.quiet : Color.line, lineWidth: 1).allowsHitTesting(false)).padding(.horizontal, 20)
            if let line { Text(line).font(.small).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 24).padding(.top, 9).accessibilityIdentifier("answer-line") }
        }.padding(.top, 8).padding(.bottom, 10).animation(still ? nil : .smooth(duration: 0.25), value: hasLamp)
    }
    /// A few that fit next to each other, or all of them in a line that goes on to the side.
    @ViewBuilder func tags(_ n: Int?) -> some View {
        if let n { HStack(spacing: 8) { ForEach(ideas.prefix(n), id: \.self) { tag($0) } }.fixedSize().padding(.horizontal, 20) }
        else { ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(ideas, id: \.self) { tag($0) } }.padding(.leading, 20).padding(.trailing, 44) }.scrollIndicators(.hidden).goesOn() }
    }
    func tag(_ t: String) -> some View { Button(t) { text = t }.buttonStyle(Tag()).accessibilityIdentifier("try-\(t)") }
    /// Examples that do something to this very film.
    var ideas: [String] { Asker.examples(for: film) }
    struct Tag: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.font(.small).foregroundStyle(Color.ink).padding(.horizontal, 14).frame(minHeight: 38).overlay(Capsule().strokeBorder(Color.line, lineWidth: 1)).contentShape(Capsule()).opacity(c.isPressed ? 0.5 : 1) } }

    var hasLamp: Bool {
        if busy || thinking { return true }
        switch answer { case .change, .open, .undo, .write, .picture: return true; default: return false }
    }
    var pictureQuote: (Film, Quote)? {
        guard case .picture(let ask, let ids)? = answer, let p = studio.painter else { return nil }
        var f = film
        for i in ids { if let s = film[i], !s.locked { f[i]?.wanted = Wanted(ask: "\(s.see.trimmed). Change: \(ask)", from: p) } }
        return (f, studio.quote(f))
    }
    var lampWords: String {
        switch answer {
        case .change(let p): p.button
        case .open(let page, let say): { if case .cut = page { return say }; return say }()
        case .undo: "Undo the last change"
        case .write: Author.isHere ? "Rewrite it" : "Change the words"
        case .picture(_, let ids): pictureQuote.map { "Make \(Say.number(ids.count, "picture")) for \(Say.money($0.1.total))" } ?? "See how"
        default: "Change"
        }
    }
    var line: String? {
        switch answer {
        case .change(let p): ([p.sentence] + p.notes).joined(separator: " ")
        case .cannot(let w): w
        case .write: Author.isHere ? "Stillway can rewrite this on your iPhone. You can take it back." : "This iPhone can’t rewrite words by itself. You can change them yourself."
        case .picture: studio.painter == nil ? "That needs a new picture. Use another photo, or let AI make one. AI costs money." : nil
        default: nil
        }
    }

    func read() {
        guard !text.trimmed.isEmpty else { answer = nil; return }
        told = nil
        answer = studio.asker(player.scene).read(text, film: film)
    }

    func act() {
        guard !busy, let a = answer else { typing = false; return }
        switch a {
        case .change(let p): if studio.quote(p.film).isFree { apply(p.film, title: p.title) } else { sheet = .send(p.film, studio.quote(p.film)) }
        case .undo: typing = false; text = ""; if let w = studio.undo(film.id) { studio.note = .init(text: "Taken back: \(w.lowercasedFirst).") } else { studio.note = .init(text: "There’s nothing to take back.") }
        case .open(let page, _): typing = false; text = ""; open(page)
        case .write(let what, let ids):
            guard Author.isHere else { typing = false; text = ""; studio.go(.words(film.id)); return }
            thinking = true
            Task { defer { thinking = false }; if let f = try? await Author.rewrite(film, ids, ask: what) { apply(f, title: "Rewrite the words") } else { answer = .cannot("That didn’t work this time. You can change the words yourself under Words.") } }
        case .picture: if let (f, q) = pictureQuote { typing = false; sheet = .send(f, q) } else { typing = false; text = ""; studio.go(.services) }
        case .cannot:
            // Said in an unusual way? The phone's own language model may know what was meant.
            guard Author.isHere else { return }
            thinking = true
            Task { defer { thinking = false }; if let p = await Author.plainly(text, film: film) { let again = studio.asker(player.scene).read(p, film: film); if case .cannot = again { return }; answer = again } }
        }
    }
    func apply(_ f: Film, title: String) {
        typing = false; busy = true; let old = film
        studio.change(film.id, title) { let keep = $0.id; $0 = f; $0.id = keep }
        Task {
            await making.touchUp()
            busy = false; text = ""; answer = nil
            if case .failed(let why) = making.state { studio.note = .init(text: why, action: "Undo", film: film.id); return }
            before = old; told = title; UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
    func open(_ p: Asker.Page) {
        player.pause()
        let id = film.id
        switch p {
        case .scene(let s): studio.go(.scene(id, s)); case .voice: studio.go(.narrator(id)); case .words: studio.go(.words(id)); case .music: studio.go(.music(id)); case .captions: studio.go(.captions(id)); case .colors: studio.go(.colors(id)); case .titles: studio.go(.titles(id))
        case .order: studio.go(.order(id)); case .save: studio.go(.save(id)); case .versions: studio.go(.versions(id)); case .cut(let l): studio.go(.cut(id, l)); case .record: studio.go(.record(id, nil))
        }
    }
}
/// Save is the way out of here, so it's black. It steps back while a change is being asked for.
struct Keep: ButtonStyle {
    let strong: Bool
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.strong).tracking(-0.2).padding(.horizontal, 17).frame(minHeight: 40).foregroundStyle(strong ? Color.paper : Color.ink).background(strong ? Color.ink : Color.wash, in: Capsule()).opacity(c.isPressed ? 0.7 : 1).frame(minHeight: 44).contentShape(Capsule())
    }
}
extension String { var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() } }

/// The story as it goes: what is said now in ink, what comes next in grey. A tap goes there.
struct Told: View {
    @Environment(\.accessibilityReduceMotion) private var still
    let film: Film, now: Scene.ID?
    let go: (Scene.ID) -> Void
    var body: some View {
        ScrollViewReader { r in
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    ForEach(film.scenes) { s in
                        Button { go(s.id) } label: {
                            Text(s.hasWords ? s.words : s.name).titled().lineSpacing(3).foregroundStyle(s.id == now ? Color.ink : Color.faint.opacity(0.75)).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(Bare()).id(s.id).accessibilityIdentifier(s.id == now ? "said-now" : "said")
                    }
                    Color.clear.frame(height: 260)
                }.sides().padding(.top, 4)
            }.scrollIndicators(.hidden)
            .mask { VStack(spacing: 0) { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 6); Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 54) } }
            .onChange(of: now, initial: true) { if let now { withAnimation(still ? nil : .smooth(duration: 0.45)) { r.scrollTo(now, anchor: .top) } } }
        }.frame(maxHeight: .infinity)
    }
}

/// Where each scene sits in the strip: as wide as it is long.
struct Strip {
    let width: CGFloat, frames: [CGRect], timing: Timing
    init(timing: Timing, width: CGFloat) {
        self.width = width; self.timing = timing
        let n = CGFloat(timing.slots.count), gap: CGFloat = n > 24 ? 1 : n > 14 ? 2 : 3, room = width - gap * max(0, n - 1), sum = max(timing.slots.reduce(0) { $0 + $1.length }, 0.1)
        var x: CGFloat = 0
        frames = timing.slots.map { s in let w = max(2, room * s.length / sum); defer { x += w + gap }; return CGRect(x: x, y: 0, width: w, height: 1) }
    }
    func frame(_ id: Scene.ID) -> CGRect? { timing.slots.firstIndex { $0.id == id }.map { frames[$0] } }
    func x(_ t: Double) -> CGFloat {
        guard let i = timing.slots.lastIndex(where: { $0.start <= t }) else { return 0 }
        return frames[i].minX + frames[i].width * min(1, (t - timing.slots[i].start) / max(timing.slots[i].length, 0.01))
    }
    func time(_ x: CGFloat) -> Double {
        guard let i = frames.lastIndex(where: { $0.minX <= max(0, x) }) else { return 0 }
        return timing.slots[i].start + timing.slots[i].length * Double(min(1, (max(0, x) - frames[i].minX) / max(frames[i].width, 1)))
    }
}
