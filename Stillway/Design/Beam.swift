import StillwayKit
import SwiftUI

/// A photo in a small frame, cut around the part that matters.
struct Photo: View {
    @Environment(Studio.self) private var studio
    let picture: Picture?, film: Film.ID
    var frame: Frame? = nil, look: Look = .natural, most: CGFloat = 700, corner: CGFloat = 6, at: Double = 0
    @State private var image: UIImage?
    var body: some View {
        GeometryReader { g in
            ZStack {
                Color.wash
                if let image {
                    let f = frame?.at ?? picture?.focus ?? .middle, s = image.size, box = g.size
                    let k = max(box.width / max(s.width, 1), box.height / max(s.height, 1)) * (frame?.zoom ?? 1), w = s.width * k, h = s.height * k
                    let x = min(max(0, f.x * w - box.width / 2), max(0, w - box.width)), y = min(max(0, f.y * h - box.height / 2), max(0, h - box.height))
                    Image(uiImage: image).resizable().frame(width: w, height: h).scaleEffect(x: frame?.flipped == true ? -1 : 1).position(x: w / 2 - x, y: h / 2 - y).transition(.opacity)
                }
            }.frame(width: g.size.width, height: g.size.height).clipped()
        }.clipShape(RoundedRectangle(cornerRadius: corner))
        .task(id: "\(film)\(picture?.file ?? "")\(look)\(Int(at))") {
            guard let picture else { image = nil; return }
            // Never an empty card while the picture is read or its colors change: first what's already here.
            if image == nil { image = await Thumbs.shared.ready(picture, film: film, at: at) }
            let i = await Thumbs.shared.image(picture, files: Files(shelf: studio.shelf, film: film), most: most, at: at)
            if image == nil { image = i }
            let shown = look == .natural ? i : await Task.detached { i.flatMap { $0.cgImage }.map { Looks.quick($0, look) } ?? i }.value
            if Task.isCancelled { return }
            withAnimation(.easeOut(duration: 0.2)) { image = shown }
        }.accessibilityHidden(true)
    }
}
extension Looks {
    static let small = CIContext()
    static func quick(_ g: CGImage, _ l: Look) -> UIImage? { let c = CIImage(cgImage: g); return small.createCGImage(apply(l, 1, to: c), from: c.extent).map { UIImage(cgImage: $0) } }
}

/// The scene as it shows in lists: its photo, or an empty place waiting for one.
struct SceneCard: View {
    let scene: Scene, film: Film
    var most: CGFloat = 500, corner: CGFloat = 6, plus = true, tells = false
    var body: some View {
        if let p = scene.picture { Photo(picture: p, film: film.id, frame: scene.frame, look: scene.look ?? film.look, most: most, corner: corner, at: scene.clipStart) }
        else if scene.hasWords, film.wordsOnly == true || film.stage == .made {
            // The way it will look: its words in white on black.
            RoundedRectangle(cornerRadius: corner).fill(Color(white: 0.09)).overlay { GeometryReader { g in if g.size.width > 44 { Text(scene.words).font(.custom("StillwayText-Regular", size: g.size.height > 120 ? 13 : 8)).foregroundStyle(.white).multilineTextAlignment(.center).lineLimit(g.size.height > 120 ? 8 : 4).padding(g.size.height > 120 ? 10 : 5).frame(width: g.size.width, height: g.size.height) } } }
        }
        else if scene.wanted?.picture == true { Glow().clipShape(RoundedRectangle(cornerRadius: corner)) }
        else { RoundedRectangle(cornerRadius: corner).fill(Color.paper).overlay(RoundedRectangle(cornerRadius: corner).strokeBorder(Color.line, lineWidth: 1)).overlay(alignment: .bottomLeading) { if tells, !scene.see.isEmpty { Text(scene.see).font(.tiny).foregroundStyle(Color.quiet).lineLimit(5).minimumScaleFactor(0.85).multilineTextAlignment(.leading).padding(10) } }.overlay(alignment: tells ? .topLeading : .center) { if plus { Icon("plus", 17, .light).foregroundStyle(Color.quiet).padding(tells ? 11 : 0) } } }
    }
}

// MARK: Light

/// Places on the screen that light runs between.
struct Spots: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) { value.merge(nextValue()) { $1 } }
}
extension View {
    func spot(_ name: String) -> some View { anchorPreference(key: Spots.self, value: .bounds) { [name: $0] } }
}

/// Lines from the button to what it will make or change. They grow out of the button when they appear.
struct Rays: View, Animatable {
    let from: CGPoint, to: [CGPoint]
    /// Which end the points sit at.
    var up = false
    var grown: CGFloat = 1
    var color: Color = .change
    var spread: CGFloat = 60
    var animatableData: CGFloat { get { grown } set { grown = newValue } }
    var body: some View {
        Canvas { c, size in
            guard grown > 0.001, !to.isEmpty else { return }
            let far = to.map { abs($0.y - from.y) }.max() ?? 1, n = CGFloat(max(to.count - 1, 1))
            for (i, p) in to.enumerated() {
                let a = CGPoint(x: from.x + (to.count == 1 ? 0 : (CGFloat(i) / n - 0.5) * spread), y: from.y)
                let e = CGPoint(x: a.x + (p.x - a.x) * grown, y: a.y + (p.y - a.y) * grown)
                var line = Path(); line.move(to: a); line.addLine(to: e)
                let g = Gradient(stops: [.init(color: .ink, location: 0), .init(color: color, location: 0.55), .init(color: color, location: 1)])
                c.stroke(line, with: .linearGradient(g, startPoint: a, endPoint: CGPoint(x: a.x, y: a.y + (up ? -far : far))), lineWidth: 1)
                if grown > 0.97 { c.fill(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)), with: .color(color)) }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The cone of light on Home: from the lamp down over your films.
struct Cone: View, Animatable {
    let slope: CGFloat, warm: CGFloat
    var on: CGFloat
    /// Where the lamp is, from the left edge (0) to the right (1). The light always reaches both sides.
    var at: CGFloat = 0.5
    var animatableData: CGFloat { get { on } set { on = newValue } }
    var body: some View {
        Canvas { c, s in
            let x = s.width * at, h = s.height, l0 = slope * 2 * at, r0 = slope * 2 * (1 - at)
            var w = Path(); w.move(to: .init(x: x, y: 0)); w.addLine(to: .init(x: x - l0 * warm, y: warm)); w.addLine(to: .init(x: x + r0 * warm, y: warm)); w.closeSubpath()
            c.fill(w, with: .linearGradient(Gradient(colors: [.change.opacity(0.42 * on), .change.opacity(0.08 * on)]), startPoint: .init(x: x, y: 0), endPoint: .init(x: x, y: warm)))
            for k in [-l0, r0] {
                var l = Path(); l.move(to: .init(x: x, y: 0)); l.addLine(to: .init(x: x + k * h, y: h))
                c.stroke(l, with: .color(.line), lineWidth: 1)
                c.stroke(l, with: .linearGradient(Gradient(stops: [.init(color: .change.opacity(on), location: 0), .init(color: .change.opacity(on), location: 0.3), .init(color: .change.opacity(0), location: 0.75)]), startPoint: .init(x: x, y: 0), endPoint: .init(x: x, y: h)), lineWidth: 1)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The soft blue wedge from the film to the scene that's on now.
struct Wedge: View, Animatable {
    let top: CGRect
    var x0: CGFloat, x1: CGFloat, y: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> { get { .init(x0, x1) } set { x0 = newValue.first; x1 = newValue.second } }
    var body: some View {
        Canvas { c, _ in
            var p = Path(); p.move(to: .init(x: top.minX + 8, y: top.maxY)); p.addLine(to: .init(x: x0, y: y)); p.addLine(to: .init(x: x1, y: y)); p.addLine(to: .init(x: top.maxX - 8, y: top.maxY)); p.closeSubpath()
            c.fill(p, with: .linearGradient(Gradient(colors: [.here.opacity(0.02), .here.opacity(0.16)]), startPoint: .init(x: 0, y: top.maxY), endPoint: .init(x: 0, y: y)))
            for (a, b) in [(top.minX + 8, x0), (top.maxX - 8, x1)] { var l = Path(); l.move(to: .init(x: a, y: top.maxY)); l.addLine(to: .init(x: b, y: y)); c.stroke(l, with: .color(.here.opacity(0.32)), lineWidth: 1) }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
