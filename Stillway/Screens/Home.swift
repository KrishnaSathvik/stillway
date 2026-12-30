import StillwayKit
import SwiftUI

/// "What's your next film?" One box, one lamp, and the light falling on the films you have.
struct Home: View {
    @Environment(Studio.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var text = ""
    @State private var length: Double? = 60
    @State private var shape: Shape = .wide
    @State private var limit: Double?
    @State private var sheet: Ask?
    @State private var writing = false
    @State private var lit: CGFloat = 0
    @FocusState private var typing: Bool
    enum Ask: Identifiable { case length, shape, limit; var id: Self { self } }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Headline(one: "What’s your next film?", two: "One sentence is enough.").padding(.top, 14)
                    box.padding(.top, 16).id("box")
                    choices.padding(.top, 2)
                    lamp.padding(.top, 8)
                    stack
                }.sides().padding(.bottom, 12)
            }.scrollDismissesKeyboard(.interactively).scrollBounceBehavior(.always)
                .onChange(of: typing) { if $1 { withAnimation { scroll.scrollTo("box", anchor: .top) } } }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack { HStack(spacing: 8) { Mark(); Text("Stillway").font(.brand).tracking(-0.4) }; Spacer(); Button { studio.go(.settings) } label: { Text("Settings").font(.body2).foregroundStyle(Color.quiet).frame(minHeight: 44) }.buttonStyle(Bare()).accessibilityIdentifier("settings") }
                .foregroundStyle(Color.ink).frame(height: 50).sides().background(Color.paper.opacity(0.97))
        }
        .background(Color.paper)
        .sheet(item: $sheet) { which in
            switch which {
            case .length: LengthSheet(length: $length)
            case .shape: ShapeSheet(shape: $shape)
            case .limit: LimitSheet(limit: $limit)
            }
        }
        .onAppear { length = studio.prefs.length == 0 ? nil : studio.prefs.length; shape = studio.prefs.shape; if text.isEmpty { text = Demo.typed }; if let d = Demo.sheet { sheet = d == "length" ? .length : d == "shape" ? .shape : d == "limit" ? .limit : nil }; withAnimation(still ? nil : .smooth(duration: 0.9)) { lit = 1 } }
        .onChange(of: length) { studio.prefs.length = $1 ?? 0 }.onChange(of: shape) { studio.prefs.shape = $1 }
        .onChange(of: studio.path) { if $1.isEmpty { text = Demo.typed; writing = false } }
    }

    func ways(_ w: [(String, Route)]) -> some View {
        ForEach(w, id: \.0) { n, r in
            Button(n) { typing = false; studio.go(r) }.font(.body2).tracking(-0.2).lineLimit(1).fixedSize().foregroundStyle(Color.quiet).frame(minHeight: 44).padding(.trailing, 20).accessibilityLabel("Start from \(n.lowercased())").accessibilityIdentifier("from-\(n)")
        }
    }
    var ideas: some View { Button { typing = false; studio.go(.ideas) } label: { Text("Ideas").font(.body2).tracking(-0.2).lineLimit(1).fixedSize().foregroundStyle(Color.quiet) }.frame(minHeight: 44).accessibilityIdentifier("from-Ideas") }
    var box: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("", text: $text, prompt: Text("A film about my grandfather’s radio shop").foregroundStyle(Color.faint), axis: .vertical)
                .font(.lead).tracking(-0.3).lineLimit(1...6).lineSpacing(3).foregroundStyle(Color.ink).tint(.change).focused($typing).accessibilityLabel("What’s your film about?").accessibilityIdentifier("idea")
            // One line, or two when the text is set very large.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) { ways([("Script", .script), ("Photos", .photos), ("Voice", .voice), ("Clips", .clips)]); Spacer(minLength: 0); ideas }
                VStack(alignment: .leading, spacing: 0) { HStack(spacing: 0) { ways([("Script", .script), ("Photos", .photos), ("Voice", .voice)]) }; HStack(spacing: 0) { ways([("Clips", .clips)]); Spacer(minLength: 0); ideas } }
            }.buttonStyle(Bare())
        }.padding(.horizontal, 18).padding(.top, 17).padding(.bottom, 5)
            .background(Color.paper, in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(typing ? Color.quiet : Color.line, lineWidth: 1))
            .contentShape(Rectangle()).onTapGesture { typing = true }
    }

    var choices: some View {
        HStack(spacing: 22) {
            choice(length.map { Say.length($0) } ?? "Any length", "length") { sheet = .length }
            choice(shape.name, "shape") { sheet = .shape }
            if studio.painter != nil { choice(limit.map { "Up to \(Say.money($0))" } ?? "No limit", "limit") { sheet = .limit } }
        }.padding(.leading, 18)
    }
    func choice(_ t: String, _ id: String, _ act: @escaping () -> Void) -> some View {
        Button { typing = false; act() } label: { HStack(spacing: 5) { Text(t).font(.body2).tracking(-0.2); Icon("chevron.down", 10, .medium) }.foregroundStyle(Color.ink).frame(minHeight: 44) }.buttonStyle(Bare()).accessibilityIdentifier("choose-\(id)")
    }

    var ready: Bool { !text.trimmed.isEmpty }
    var lamp: some View {
        Button(action: plan) {
            ZStack { HStack(spacing: 10) { Text("See the plan"); Icon("arrow.right", 16, .medium) }.opacity(writing ? 0 : 1); if writing { HStack(spacing: 10) { ProgressView().tint(.paper); Text("Writing the plan") } } }
        }.buttonStyle(Lamp()).disabled(writing).frame(maxWidth: .infinity).accessibilityIdentifier("plan")
    }
    /// Never a dead button: without words it takes you to the box.
    func plan() {
        guard ready else { typing = true; return }
        typing = false
        let idea = text.trimmed, wish = PlanMaker.Wish(length: length, shape: shape)
        writing = true
        Task {
            var f: Film
            if Author.isHere, let w = try? await Author.film(idea: idea, wish: wish) { f = w } else { f = PlanMaker.film(idea: idea, wish: wish) }
            if f.limit == nil { f.limit = limit }
            studio.add(f); studio.go(.plan(f.id))
        }
    }

    /// The light: a film that doesn't exist yet, then your two newest, each with its name.
    var stack: some View {
        let films = Array(studio.live.prefix(2)), n = films.count
        return GeometryReader { g in
            let w = g.size.width, tops: [CGFloat] = n == 2 ? [30, 68, 122] : n == 1 ? [40, 104] : [64], last = tops[n], slope = w / 2 / last, big = Self.big
            ZStack(alignment: .top) {
                Cone(slope: slope, warm: tops[0] + 6, on: lit * (ready ? 1 : 0.55)).frame(height: last)
                ForEach(Array(films.reversed().enumerated()).reversed(), id: \.element.id) { i, f in
                    let y = tops[i + 1], ww = 2 * slope * y, front = i == n - 1, h = front ? big : (tops[i + 2] - y) + 18
                    Button { studio.go(f.stage == .made ? .film(f.id) : .plan(f.id)) } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            Cover(film: f).frame(width: ww, height: h)
                                .overlay(alignment: .top) { if !front { LinearGradient(colors: [.black.opacity(0.62), .black.opacity(0.3), .clear], startPoint: .top, endPoint: .bottom).frame(height: 66).clipShape(RoundedRectangle(cornerRadius: 6)).allowsHitTesting(false) } }
                                .overlay(alignment: .topLeading) { if !front { Text(f.title).font(.smallStrong).foregroundStyle(.white).lineLimit(1).shadow(color: .black.opacity(0.55), radius: 5).padding(.horizontal, 12).padding(.top, 22) } }
                                .overlay(alignment: .bottomLeading) { if front, f.stage == .made { Image(systemName: "play.fill").font(.system(size: 14)).foregroundStyle(Color(white: 0.06)).offset(x: 1).frame(width: 40, height: 40).background(.white, in: Circle()).padding(12) } }
                            if front { Caption(film: f).frame(width: ww, alignment: .leading).padding(.top, 10) }
                        }
                    }.buttonStyle(Bare()).offset(y: y).accessibilityLabel("\(f.title). \(Caption.state(f))").accessibilityIdentifier("film-\(i)")
                }
                Button { typing = true } label: {
                    Glow().overlay(alignment: .topLeading) { Text(n == 0 ? "Your first film" : "Your next film").font(n == 0 ? .lead : .tiny).foregroundStyle(.white).lineLimit(1).fixedSize().padding(.horizontal, n == 0 ? 16 : 9).padding(.vertical, n == 0 ? 14 : 8) }
                        .frame(width: 2 * slope * tops[0], height: n == 0 ? big : tops[1] - tops[0] + 14).clipShape(RoundedRectangle(cornerRadius: 6)).opacity(lit)
                }.buttonStyle(Bare()).offset(y: tops[0]).accessibilityHidden(true)
                if n == 0 { Text("It shows up here. Need a start? Tap Ideas.").font(.small).foregroundStyle(Color.quiet).frame(maxWidth: .infinity, alignment: .leading).offset(y: last + big + 12) }
                else {
                    Button { studio.go(.films) } label: { HStack(spacing: 6) { Text(studio.live.count > 2 ? "All \(studio.live.count) films" : "All films"); Icon("arrow.right", 13) }.font(.body2).foregroundStyle(Color.quiet).frame(minHeight: 44) }.buttonStyle(Bare())
                        .frame(maxWidth: .infinity, alignment: .trailing).offset(y: last + big + 1).accessibilityIdentifier("all-films")
                }
            }
        }.frame(height: (n == 2 ? 122 : n == 1 ? 104 : 64) + Self.big + 58)
    }
    /// Tall enough to see, low enough that the name and "All films" stay above the tabs.
    static var big: CGFloat { max(116, min(230, UIScreen.main.bounds.height - 720)) }
}

/// A film's own picture: the moment someone picked, or its strongest scene.
struct Cover: View {
    let film: Film; var corner: CGFloat = 6
    var best: Scene? {
        if let t = film.coverAt, let s = Timing(film).slot(at: t) { return film[s.id] }
        let with = film.scenes.filter { $0.picture != nil }
        return film.isExample ? film.scenes.first { $0.name == "Goodbye" } ?? with.first : with.isEmpty ? nil : with[min(with.count - 1, with.count * 2 / 3)]
    }
    var body: some View {
        if let s = best { Photo(picture: s.picture, film: film.id, frame: s.frame, look: s.look ?? film.look, most: 1100, corner: corner, at: s.clipStart) }
        else { Glow().overlay(alignment: .topLeading) { Text(film.title).font(.lead).foregroundStyle(.white).padding(14).multilineTextAlignment(.leading) }.clipShape(RoundedRectangle(cornerRadius: corner)) }
    }
}
struct Caption: View {
    let film: Film
    static func state(_ f: Film) -> String { f.isExample ? "An example to watch and change" : f.stage == .made ? "Ready to watch" : f.emptyScenes.isEmpty ? "Ready to make" : "\(Say.count(f.emptyScenes.count, "scene")) \(f.emptyScenes.count == 1 ? "needs" : "need") a picture" }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(film.title).font(.strong).tracking(-0.2).foregroundStyle(Color.ink).lineLimit(1)
            HStack(spacing: 7) { Dot(film.stage == .made ? .done : .change, 6); Text(Self.state(film)).font(.small).foregroundStyle(Color.quiet) }
        }.padding(.trailing, 90)
    }
}

// MARK: The three choices

struct LengthSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var length: Double?
    @State private var own = 60.0
    var body: some View {
        Sheet("How long?", "You can change it later.") {
            ForEach([15.0, 30, 60, 120, 180], id: \.self) { l in Pick(Say.length(l).capitalizedFirst, on: length == l) { length = l; dismiss() } }
            Pick("Whatever it needs", on: length == nil) { length = nil; dismiss() }
            HStack { Text("Or exactly \(Say.length(own))").font(.body2); Spacer(); Button("Use this") { length = own; dismiss() }.buttonStyle(Words()).font(.strong) }.padding(.top, 14)
            Ruler(value: $own, range: 10...300, step: 5, ends: ("10 seconds", "5 minutes"), name: "Length", say: Say.length)
        }.onAppear { own = length ?? 60 }
    }
}
struct ShapeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var shape: Shape
    var body: some View {
        Sheet("What shape?", "Your photos are cut to fit, faces first.") {
            ForEach(Shape.allCases) { s in
                Button { shape = s; dismiss() } label: {
                    HStack(spacing: 18) {
                        ShapeMark(shape: s, on: shape == s).frame(width: 46, height: 46)
                        VStack(alignment: .leading, spacing: 2) { Text(s.name).font(shape == s ? .strong : .body2); Text(s.good).font(.small).foregroundStyle(Color.quiet) }
                        Spacer(); Dot(.here).opacity(shape == s ? 1 : 0)
                    }.foregroundStyle(Color.ink).padding(.vertical, 10).hair().contentShape(Rectangle())
                }.buttonStyle(Bare()).accessibilityAddTraits(shape == s ? .isSelected : []).accessibilityIdentifier("shape-\(s.rawValue)")
            }
        }
    }
}
struct ShapeMark: View {
    let shape: Shape, on: Bool
    var body: some View { GeometryReader { g in let r = shape.ratio, m = min(g.size.width, g.size.height), w = r >= 1 ? m : m * r, h = r >= 1 ? m / r : m; RoundedRectangle(cornerRadius: 3).strokeBorder(on ? Color.ink : Color.faint, lineWidth: 1.3).frame(width: w, height: h).position(x: g.size.width / 2, y: g.size.height / 2) }.accessibilityHidden(true) }
}
struct LimitSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var limit: Double?
    var body: some View {
        Sheet("Spend how much at most?", "Only for pictures and voices made by your service.") {
            ForEach([1.0, 5, 10, 25], id: \.self) { l in Pick("Up to \(Say.money(l))", on: limit == l) { limit = l; dismiss() } }
            Pick("No limit for this film", "Your limits in Settings still count.", on: limit == nil) { limit = nil; dismiss() }
        }
    }
}
extension String { var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() } }
