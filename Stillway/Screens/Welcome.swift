import StillwayKit
import SwiftUI

/// The first thing anyone sees. One idea, one button, nothing to sign up for.
struct Welcome: View {
    @Environment(Studio.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var lit = false
    @State private var watching = false
    private let shots = [(4, 0.36), (6, 0.58), (8, 1.0)]
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, slope = w / 2 / 172, small = g.size.height < 720
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) { Mark(); Text("Stillway").font(.brand).tracking(-0.4) }.foregroundStyle(Color.ink).frame(height: 50)
                Headline(one: "Turn your photos", two: "into a short film.").padding(.top, small ? 6 : 18)
                VStack(alignment: .leading, spacing: small ? 7 : 10) { step(1, "Pick your photos."); step(2, "Say what happened. A voice reads it."); step(3, "Watch it, change it, save it.") }.padding(.top, small ? 12 : 18)
                Button { studio.prefs.welcomed = true } label: { HStack(spacing: 10) { Text("Make a film"); Icon("arrow.right", 16, .medium) } }.buttonStyle(Lamp()).padding(.top, small ? 16 : 26).frame(maxWidth: .infinity).accessibilityIdentifier("start")
                ZStack(alignment: .top) {
                    Cone(slope: slope, warm: 176, on: lit ? 1 : 0)
                    ForEach(Array(shots.enumerated()).reversed(), id: \.offset) { i, s in
                        let y = CGFloat([34, 92, 172][i]), h = [84, 116, 560][i], ww = i == 2 ? w : 2 * slope * y
                        Photo(picture: Example.film().scenes[s.0].picture, film: Example.id, most: 1000).frame(width: ww, height: CGFloat(h)).offset(y: y).opacity(lit ? 1 : 0).animation(still ? nil : .smooth(duration: 0.7).delay(0.25 + Double(i) * 0.14), value: lit)
                    }
                }.frame(width: w).frame(maxHeight: .infinity, alignment: .top).clipped().padding(.horizontal, -20)
            }.sides()
        }.ignoresSafeArea(edges: .bottom)
        .overlay(alignment: .bottom) {
            VStack(spacing: 12) {
                Button { watching = true } label: { HStack(spacing: 9) { Image(systemName: "play.fill").font(.system(size: 12)); Text("Watch an example") } }.buttonStyle(Glass()).accessibilityIdentifier("example")
                Text("Free, no account. Your photos stay on your iPhone.").font(.small).foregroundStyle(.white).multilineTextAlignment(.center).padding(.horizontal, 20)
            }.padding(.bottom, 12).padding(.top, 60).frame(maxWidth: .infinity).background { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.62), location: 0.6), .init(color: .black.opacity(0.86), location: 1)], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
        }
        .background(Color.paper).onAppear { withAnimation(still ? nil : .smooth(duration: 1.1)) { lit = true } }
        .fullScreenCover(isPresented: $watching) { Cinema(film: studio[Example.id] ?? Example.film()) }
    }
}
extension Welcome {
    func step(_ n: Int, _ t: String) -> some View { HStack(alignment: .firstTextBaseline, spacing: 12) { Text("\(n)").font(.small).monospacedDigit().foregroundStyle(Color.faint).frame(width: 10, alignment: .leading); Text(t).font(.body2).foregroundStyle(Color.ink).fixedSize(horizontal: false, vertical: true) }.accessibilityElement(children: .combine) }
}
/// White on a photo.
struct Glass: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.font(.strong).foregroundStyle(Color(white: 0.06)).padding(.horizontal, 20).frame(minHeight: 46).background(.white, in: Capsule()).opacity(c.isPressed ? 0.8 : 1) } }

/// A film and nothing else.
struct Cinema: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let film: Film
    @State private var player = Player()
    @State private var controls = true
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            Picture2(player: player.av).aspectRatio(film.shape.ratio, contentMode: .fit).accessibilityLabel(film.title)
            if !player.ready { ProgressView().tint(.white) }
        }
        .contentShape(Rectangle()).onTapGesture { withAnimation(.easeOut(duration: 0.2)) { controls.toggle() } }
        .overlay(alignment: .top) { if controls { HStack { Button { dismiss() } label: { Icon("xmark", 18).frame(width: 44, height: 44) }.buttonStyle(Bare()).accessibilityLabel("Close").accessibilityIdentifier("close"); Spacer(); Text(film.title).font(.strong); Spacer(); Color.clear.frame(width: 44, height: 44) }.foregroundStyle(.white).padding(.horizontal, 10) } }
        .overlay(alignment: .bottom) {
            if controls {
                HStack(spacing: 16) {
                    Button { player.toggle() } label: { Image(systemName: player.playing ? "pause.fill" : "play.fill").font(.system(size: 18)).frame(width: 52, height: 52).background(.white, in: Circle()).foregroundStyle(.black) }.buttonStyle(Bare()).accessibilityLabel(player.playing ? "Pause" : "Play")
                    Slider(value: Binding(get: { player.time }, set: { player.seek($0, done: false) }), in: 0...max(player.length, 1)) { if !$0 { player.seek(player.time) } }.tint(.white).accessibilityLabel("Where you are in the film")
                    Text("\(Say.clock(player.time)) of \(Say.clock(player.length))").font(.small).monospacedDigit().foregroundStyle(.white)
                }.padding(.horizontal, 20).padding(.bottom, 18)
            }
        }
        .preferredColorScheme(.dark).statusBarHidden(!controls)
        .onAppear { player.show(film, shelf: studio.shelf, at: 0); Task { while !player.ready { if player.trouble != nil { return }; try? await Task.sleep(for: .milliseconds(100)) }; if !Demo.still { player.toggle(); try? await Task.sleep(for: .seconds(2.5)); withAnimation { controls = false } } } }
        .onDisappear { player.close() }
    }
}
