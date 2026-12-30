import StillwayKit
import SwiftUI

/// Two clear ways to begin, and the light of the black one falling on the films you have.
struct Home: View {
    @Environment(Studio.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var letters
    @State private var lit: CGFloat = 0
    @State private var ways = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: "Make a short film.", two: "With photos or an idea.").padding(.top, 14)
                starts.padding(.top, 20)
                stack
                if !studio.live.isEmpty { Row("Your films", "\(studio.live.count)") { studio.go(.films) }.accessibilityIdentifier("all-films") }
                Row("More ways to start", "Text, voice, videos") { ways = true }.accessibilityIdentifier("more-ways")
            }.sides().padding(.bottom, 16)
        }.scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack { HStack(spacing: 8) { Mark(); Text("Stillway").font(.brand).tracking(-0.4) }; Spacer(); Button { studio.go(.settings) } label: { Text("Settings").font(.body2).foregroundStyle(Color.quiet).frame(minHeight: 44) }.buttonStyle(Bare()).accessibilityIdentifier("settings") }
                .foregroundStyle(Color.ink).frame(height: 50).sides().background(Color.paper.opacity(0.97))
        }
        .background(Color.paper)
        .sheet(isPresented: $ways) { WaysSheet() }
        .onAppear { ways = Demo.sheet == "ways"; withAnimation(still ? nil : .smooth(duration: 0.9)) { lit = 1 } }
    }

    var big: Bool { letters.isAccessibilitySize }
    @ViewBuilder var starts: some View {
        let photos = Button { studio.pickAtOnce = true; studio.go(.photos) } label: { HStack(spacing: 8) { Icon("photo.on.rectangle", 16); Text("Choose photos") } }.buttonStyle(Lamp(wide: true, tight: true)).accessibilityIdentifier("from-photos")
        let idea = Button { studio.go(.idea) } label: { HStack(spacing: 8) { Icon("pencil", 16); Text("Type an idea") } }.buttonStyle(Ring(wide: true)).accessibilityIdentifier("from-idea")
        if big { VStack(spacing: 10) { photos; idea } } else { HStack(spacing: 10) { photos; idea } }
    }

    /// The light: a film that doesn't exist yet, then your two newest, each with its name.
    var stack: some View {
        let films = Array(studio.live.prefix(2)), n = films.count
        return GeometryReader { g in
            let w = g.size.width, tops: [CGFloat] = n == 2 ? [30, 68, 122] : n == 1 ? [40, 104] : [64], last = tops[n], slope = w / 2 / last, tall = Self.tall
            // The lamp is the left one of the two, so its light comes from there.
            let at: CGFloat = big ? 0.5 : (w - 10) / 4 / w
            ZStack(alignment: .topLeading) {
                Cone(slope: slope, warm: tops[0] + 6, on: lit, at: at).frame(height: last)
                ForEach(Array(films.reversed().enumerated()).reversed(), id: \.element.id) { i, f in
                    let y = tops[i + 1], ww = 2 * slope * y, front = i == n - 1, h = front ? tall : (tops[i + 2] - y) + 18
                    Button { studio.open(f) } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            Cover(film: f, named: false).frame(width: ww, height: h)
                                .overlay(alignment: .top) { if !front { LinearGradient(colors: [.black.opacity(0.62), .black.opacity(0.3), .clear], startPoint: .top, endPoint: .bottom).frame(height: 66).clipShape(RoundedRectangle(cornerRadius: 6)).allowsHitTesting(false) } }
                                .overlay(alignment: .topLeading) { if !front { Text(f.title).font(.smallStrong).foregroundStyle(.white).lineLimit(1).shadow(color: .black.opacity(0.55), radius: 5).padding(.horizontal, 12).padding(.top, 22) } }
                                .overlay(alignment: .bottomLeading) { if front, f.stage == .made { Image(systemName: "play.fill").font(.system(size: 14)).foregroundStyle(Color(white: 0.06)).offset(x: 1).frame(width: 40, height: 40).background(.white, in: Circle()).padding(12) } }
                                .overlay(alignment: .bottomLeading) { if front, f.stage == .plan { HStack(spacing: 7) { Text("Go on"); Icon("arrow.right", 13, .medium) }.font(.strong).foregroundStyle(Color(white: 0.06)).padding(.horizontal, 17).frame(height: 40).background(.white, in: Capsule()).padding(12) } }
                            if front { Caption(film: f).frame(width: ww, alignment: .leading).padding(.top, 10) }
                        }
                    }.buttonStyle(Bare()).offset(x: w * at * (1 - y / last), y: y).accessibilityLabel("\(f.title). \(Caption.state(f))").accessibilityIdentifier(front ? "film-newest" : "film-older")
                }
                Glow().overlay(alignment: .topLeading) { Text(n == 0 ? "Your first film" : n == 2 && Self.tall < 150 ? "Next film" : "Your next film").font(n == 0 ? .lead : .tiny).foregroundStyle(.white).lineLimit(1).fixedSize().padding(.horizontal, n == 0 ? 16 : 9).padding(.vertical, n == 0 ? 14 : 8) }
                    .frame(width: 2 * slope * tops[0], height: n == 0 ? tall : tops[1] - tops[0] + 14).clipShape(RoundedRectangle(cornerRadius: 6)).opacity(lit).offset(x: w * at * (1 - tops[0] / last), y: tops[0]).allowsHitTesting(false).accessibilityHidden(true)
                if n == 0 { Text("It shows up here.").font(.small).foregroundStyle(Color.quiet).offset(y: last + tall + 12) }
            }
        }.frame(height: (n == 2 ? 122 : n == 1 ? 104 : 64) + Self.tall + (n == 0 ? 44 : 64))
    }
    /// As tall as this phone allows with everything else still in view.
    static var tall: CGFloat { max(112, min(250, UIScreen.main.bounds.height - 632)) }
}
/// What fewer people start with.
struct WaysSheet: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Sheet("What do you have?") {
            way("A text", "Paste it or open a file. A voice reads it, word for word.", "text.alignleft", .script).accessibilityIdentifier("from-Script")
            way("Your voice", "Tell it out loud, then add photos to it.", "mic", .voice).accessibilityIdentifier("from-Voice")
            way("Videos", "Stillway finds the best moment in each one.", "play.rectangle", .clips).accessibilityIdentifier("from-Clips")
        }
    }
    func way(_ t: String, _ a: String, _ i: String, _ r: Route) -> some View { Way(t, a, i) { dismiss(); studio.go(r) } }
}

/// One sentence, or one of ours to change. The scenes come next.
struct IdeaStart: View {
    @Environment(Studio.self) private var studio
    @State private var text = ""
    @State private var writing = false
    @FocusState private var typing: Bool
    var body: some View {
        Page("From an idea") {
            VStack(alignment: .leading, spacing: 0) {
                Steps(all: [.story, .photos, .film], now: .story)
                Headline(one: "What’s your film about?", two: "Start with one sentence.", size: .big).padding(.top, 18)
                WriteBox(text: $text, hint: "My grandfather’s radio shop", lines: 2...6).focused($typing).padding(.top, 16).accessibilityLabel("What’s your film about?").accessibilityIdentifier("idea")
                // Out of the way once they write their own.
                if text.trimmed.isEmpty || Starters.all.contains(where: { $0.line == text }) {
                    Section2("Or take one of these and change it").padding(.top, -8)
                    ForEach(Starters.all) { s in
                        Button { text = s.line; typing = false; UISelectionFeedbackGenerator().selectionChanged() } label: {
                            HStack(spacing: 12) { Text(s.line).font(.body2).tracking(-0.2).foregroundStyle(Color.ink).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 8); Dot(.here).opacity(text == s.line ? 1 : 0) }.padding(.vertical, 12).frame(minHeight: 50).hair().contentShape(Rectangle())
                        }.buttonStyle(Bare()).accessibilityIdentifier("idea-\(s.name)")
                    }
                }
            }.sides()
        } foot: {
            Button(action: go) { if writing { HStack(spacing: 10) { ProgressView().tint(.quiet); Text("Writing your story") } } else { Text("See the scenes") } }.buttonStyle(Lamp(wide: true)).disabled(writing || text.trimmed.isEmpty).accessibilityIdentifier("plan")
        }.onAppear { if text.isEmpty { text = Demo.typed } }
    }
    func go() {
        typing = false; writing = true
        let idea = text.trimmed, s = Starters.all.first { $0.line == idea }, wish = PlanMaker.Wish(length: s?.length ?? 60, shape: s?.shape ?? .wide)
        Task {
            var f = PlanMaker.film(idea: idea, wish: wish)
            if Author.isHere, let w = try? await Author.film(idea: idea, wish: wish) { let limit = f.limit; f = w; f.limit = f.limit ?? limit }
            studio.add(f); studio.path = [.plan(f.id)]
        }
    }
}

/// A film's own picture: the moment someone picked, or its strongest scene.
struct Cover: View {
    let film: Film; var corner: CGFloat = 6, named = true
    var best: Scene? {
        if let t = film.coverAt, let s = Timing(film).slot(at: t) { return film[s.id] }
        let with = film.scenes.filter { $0.picture != nil }
        return film.isExample ? film.scenes.first { $0.name == "Goodbye" } ?? with.first : with.isEmpty ? nil : with[min(with.count - 1, with.count * 2 / 3)]
    }
    var body: some View {
        if let s = best { Photo(picture: s.picture, film: film.id, frame: s.frame, look: s.look ?? film.look, most: 1100, corner: corner, at: s.clipStart) }
        else { Glow().overlay(alignment: .topLeading) { if named { Text(film.title).font(.lead).foregroundStyle(.white).padding(14).multilineTextAlignment(.leading) } }.clipShape(RoundedRectangle(cornerRadius: corner)) }
    }
}
struct Caption: View {
    let film: Film
    /// For a film that isn't finished: the next thing to do.
    static func state(_ f: Film) -> String {
        if f.isExample { return "An example to watch and change" }
        if f.stage == .made { return "Ready to watch" }
        return switch f.next { case .story: f.hasWords ? "Next: finish the story" : "Next: tell the story"; case .photos: "Next: add \(Say.number(f.unfilled.count, "photo"))"; case .film: "Next: make the film" }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(film.title).font(.strong).tracking(-0.2).foregroundStyle(Color.ink).lineLimit(1)
            HStack(spacing: 7) { Dot(film.stage == .made ? .done : .change, 6); Text(Self.state(film)).font(.small).foregroundStyle(Color.quiet) }
        }.padding(.trailing, 90)
    }
}

// MARK: Length, shape, limit

struct LengthSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var length: Double?
    @State private var own = 60.0
    var body: some View {
        Sheet("How long should it be?", "You can change it later too.") {
            ForEach([15.0, 30, 60, 120, 180], id: \.self) { l in Pick(Say.length(l).capitalizedFirst, on: length == l) { length = l; dismiss() } }
            Pick("As long as the words need", on: length == nil) { length = nil; dismiss() }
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
        Sheet("Spend how much at most?", "Only for pictures and voices made by AI.") {
            ForEach([1.0, 5, 10, 25], id: \.self) { l in Pick("Up to \(Say.money(l))", on: limit == l) { limit = l; dismiss() } }
            Pick("No limit for this film", "Your limits in Settings still count.", on: limit == nil) { limit = nil; dismiss() }
        }
    }
}
extension String { var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() } }
