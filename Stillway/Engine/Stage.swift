import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import StillwayKit
import UIKit

/// Draws one moment of a film: the picture, its movement, colors, joins, words and captions.
/// The player and the saved file both come through here, so they always match.
final class Stage: @unchecked Sendable {
    let film: Film, timing: Timing, size: CGSize, files: Files
    let captions: [CaptionLine]
    private let slots: [Timing.Slot]
    private let scenes: [Scene]
    private let lock = NSLock()
    private var stills: [Int: CIImage] = [:]
    private var order: [Int] = []
    private var texts: [String: CIImage] = [:]
    private var last: [Int: CIImage] = [:]
    /// First frames of clips, for moments when the player has none.
    var posters: [Int: CGImage] = [:]

    init(film: Film, size: CGSize, files: Files) {
        self.film = film; self.size = size; self.files = files
        timing = Timing(film); slots = timing.slots; scenes = film.scenes
        captions = film.captions.on && film.narrator.kind != .silent ? CaptionMaker.lines(for: film, letters: film.shape == .tall ? 24 : film.shape == .wide ? 40 : 28) : []
    }

    var frame: CGRect { CGRect(origin: .zero, size: size) }
    var paper: CIImage { CIImage(color: CIColor(red: 0.055, green: 0.059, blue: 0.063)).cropped(to: frame) }

    /// Which scenes show at this moment: one, or two while they join.
    func showing(at t: Double) -> [Int] {
        guard let i = slots.lastIndex(where: { $0.start <= t + 0.0005 }) else { return [] }
        let s = slots[i]
        return i > 0 && t < s.start + s.joinLength ? [i - 1, i] : [i]
    }

    func draw(at t: Double, clip: (Int) -> CIImage?) -> CIImage {
        var out = paper
        if t < timing.opening, let o = film.opening { return over(card(o, at: t, length: o.length, start: 0), out) }
        if t >= timing.length - timing.closing - 0.0005, timing.closing > 0, let c = film.closing {
            let start = timing.length - timing.closing
            if let l = slots.indices.last, t < start + 0.6 { let q = ease((t - start) / 0.6); out = fade(scene(l, at: t, clip: clip), out, q) }
            return over(card(c, at: t - start, length: c.length, start: 0.2), out)
        }
        let on = showing(at: t)
        guard let i = on.last else { return out }
        let s = slots[i]
        if on.count == 2 {
            let p = ease(min(1, max(0, (t - s.start) / max(s.joinLength, 0.01))))
            let a = scene(i - 1, at: t, clip: clip), b = scene(i, at: t, clip: clip)
            switch s.join {
            case .cut: out = b
            case .blend: out = fade(a, b, p)
            case .dark, .light:
                let c = s.join == .dark ? paper : CIImage(color: CIColor(red: 0.985, green: 0.985, blue: 0.98)).cropped(to: frame)
                out = p < 0.5 ? fade(a, c, p * 2) : fade(c, b, p * 2 - 1)
            case .slide:
                let w = size.width
                out = b.transformed(by: .init(translationX: w * (1 - p), y: 0)).composited(over: a.transformed(by: .init(translationX: -w * 0.35 * p, y: 0))).composited(over: paper).cropped(to: frame)
            }
        } else { out = scene(i, at: t, clip: clip) }
        // The film's own title sits over the first picture and steps aside for the first words.
        if let o = film.opening, o.overPicture, t < o.length { out = over(card(o, at: t, length: min(o.length, timing.length), start: 0.25), dark(out, 0.3 * band(t, 0.1, o.length, 0.6))) }
        if let c = film.closing, c.overPicture { let st = timing.length - c.length; if t > st { out = over(card(c, at: t - st, length: c.length, start: 0.2), dark(out, 0.32 * band(t - st, 0, c.length + 1, 0.6))) } }
        // A scene without a picture already shows its words, large.
        if scenes[i].picture != nil || scenes[i].text != nil, let line = captions.first(where: { $0.start <= t && t < $0.end }), !(film.opening?.overPicture == true && t < (film.opening?.length ?? 0) && film.captions.place == .middle) { out = caption(line, at: t, over: out) }
        // Out of the dark at the start, back into it at the end.
        if timing.opening == 0, t < 0.35 { out = fade(paper, out, ease(t / 0.35)) }
        if t > timing.length - 0.5 { out = fade(out, paper, ease((t - timing.length + 0.5) / 0.5)) }
        return out.cropped(to: frame)
    }

    // MARK: One scene

    func scene(_ i: Int, at t: Double, clip: (Int) -> CIImage?) -> CIImage {
        let s = scenes[i], slot = slots[i]
        let tail = i + 1 < slots.count ? slots[i + 1].joinLength : 0.6
        let p = min(1, max(0, (t - slot.start) / max(slot.length + tail, 0.1)))
        var out: CIImage
        if let pic = s.picture, let raw = source(i, pic, clip) {
            out = placed(raw, s, pic, p)
            out = Looks.apply(s.look ?? film.look, s.look == nil ? film.lookAmount : 1, to: out)
        } else {
            out = words(s)
            // The film's title comes first, then the scene's own words.
            if i == 0, let o = film.opening, o.overPicture, t < o.length { out = fade(paper, out, ease((t - o.length + 0.5) / 0.5)) }
        }
        if let text = s.text, !text.text.trimmed.isEmpty {
            let a = band(t - slot.start, 0.3, slot.length + tail, 0.4)
            out = over(alpha(label(text), a), out)
        }
        return out
    }

    private func source(_ i: Int, _ p: Picture, _ clip: (Int) -> CIImage?) -> CIImage? {
        if p.kind == .clip {
            if let c = clip(i) { lock.withLock { last[i] = c }; return c }
            return lock.withLock { last[i] } ?? posters[i].map { CIImage(cgImage: $0) }
        }
        if let c = lock.withLock({ stills[i] }) { return c }
        guard let u = files.url(p.file), let g = Images.load(u, most: max(size.width, size.height) * 1.5) else { return nil }
        let c = CIImage(cgImage: g)
        lock.withLock {
            stills[i] = c; order.append(i)
            // Only the pictures around this moment stay in memory.
            while order.count > 5 { stills[order.removeFirst()] = nil }
        }
        return c
    }

    /// Fills the frame, keeps the important part in view, and moves gently.
    func placed(_ raw: CIImage, _ s: Scene, _ pic: Picture, _ p: Double) -> CIImage {
        var img = raw.transformed(by: .init(translationX: -raw.extent.minX, y: -raw.extent.minY))
        if s.frame.flipped { img = img.transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -img.extent.width, y: 0)) }
        let iw = img.extent.width, ih = img.extent.height
        let a = s.move.amount, far = 1 + 0.05 + 0.22 * a
        var z = 1.0, dx = 0.0, dy = 0.0
        switch s.move.kind {
        case .still: break
        case .closer: z = 1 + (far - 1) * p
        case .away: z = far - (far - 1) * p
        case .left: z = far; dx = (0.5 - p)
        case .right: z = far; dx = (p - 0.5)
        case .up: z = far; dy = (0.5 - p)
        case .down: z = far; dy = (p - 0.5)
        }
        if s.frame.whole {
            let g = CIFilter.gaussianBlur(); g.inputImage = fit(img, max(size.width / iw, size.height / ih) * 1.1, .init(0.5, 0.5), 0, 0).clampedToExtent(); g.radius = Float(size.width / 28)
            let back = dark((g.outputImage ?? paper).cropped(to: frame), 0.28)
            let k = min(size.width / iw, size.height / ih) * (1 + (z - 1) * 0.35)
            let w = img.transformed(by: .init(scaleX: k, y: k))
            return w.transformed(by: .init(translationX: (size.width - w.extent.width) / 2, y: (size.height - w.extent.height) / 2)).composited(over: back).cropped(to: frame)
        }
        let k = max(size.width / iw, size.height / ih) * s.frame.zoom * z
        var f = s.frame.at ?? pic.focus ?? .middle
        if s.frame.flipped, s.frame.at == nil { f.x = 1 - f.x }
        return fit(img, k, f, dx, dy)
    }
    /// Where the picture sits: the wanted place, plus a drift of which the start and the end both fit.
    static func within(_ want: Double, _ room: Double, drift: Double, at p: Double) -> Double {
        guard room > 0 else { return 0 }
        guard p != 0 else { return min(max(0, want), room) }
        let d = min(drift, room)
        return min(max(d / 2, want), room - d / 2) + p * d
    }
    private func fit(_ img: CIImage, _ k: Double, _ f: Point, _ dx: Double, _ dy: Double) -> CIImage {
        let w = img.extent.width * k, h = img.extent.height * k
        let roomX = w - size.width, roomY = h - size.height
        // The focus point goes to the middle, as far as the edges allow. Drifting uses the room that zooming made.
        let extra = size.width * (max(1.05, k / max(size.width / img.extent.width, size.height / img.extent.height)) - 1)
        // The drift keeps clear of the edges, so a face near one still moves.
        let x = Self.within(f.x * w - size.width / 2, roomX, drift: extra, at: dx), y = Self.within((1 - f.y) * h - size.height / 2, roomY, drift: extra * size.height / size.width, at: -dy)
        return img.transformed(by: CGAffineTransform(scaleX: k, y: k)).transformed(by: .init(translationX: -x, y: -y)).cropped(to: frame)
    }

    /// A scene without a picture shows its words. Honest, and still a film.
    func words(_ s: Scene) -> CIImage {
        let t = s.text != nil ? "" : s.hasWords ? s.words : s.name
        guard !t.isEmpty else { return paper }
        return over(text("w" + t, t, size: unit * (t.count > 90 ? 0.052 : t.count > 40 ? 0.066 : 0.084), weight: .light, width: 0.8, place: .middle), paper)
    }

    // MARK: Words

    var unit: Double { min(size.width, size.height * 1.25) }

    func label(_ t: ScreenText) -> CIImage { text("l\(t.place)\(t.size)" + t.text, t.text, size: unit * (t.size == .small ? 0.045 : t.size == .medium ? 0.075 : 0.125), weight: .light, width: 0.86, place: t.place) }

    func card(_ c: TitleCard, at t: Double, length: Double, start: Double) -> CIImage {
        let a = band(t, start, length, 0.55)
        let one = text("c" + c.text + c.second, c.text, second: c.second, size: unit * (c.text.count > 26 ? 0.078 : 0.1), weight: .light, width: 0.84, place: .middle)
        return alpha(one, a)
    }

    func caption(_ line: CaptionLine, at t: Double, over base: CIImage) -> CIImage {
        let c = film.captions, big = unit * (c.size == .small ? 0.048 : c.size == .medium ? 0.062 : 0.08) * (size.height > size.width * 1.1 ? 1.3 : 1) // tall films are watched small, on a phone
        var under = base
        if c.style != .box, c.place != .middle {
            let g = CIFilter.linearGradient(), h = size.height
            g.point0 = CGPoint(x: 0, y: c.place == .bottom ? 0 : h); g.point1 = CGPoint(x: 0, y: c.place == .bottom ? h * 0.46 : h * 0.54)
            g.color0 = CIColor(red: 0, green: 0, blue: 0, alpha: 0.88); g.color1 = CIColor(red: 0, green: 0, blue: 0, alpha: 0)
            let a = band(t, line.start - 0.2, line.end + 0.2, 0.2)
            if let o = g.outputImage?.cropped(to: frame) { under = over(alpha(o, a), under) }
        }
        let lit = c.style == .words ? line.words.lastIndex { $0.at <= t + 0.02 } ?? 0 : nil
        return over(text("p\(c.style)\(c.place)\(c.size)\(lit ?? -1)\(line.start)" + line.text, line.text, size: big, weight: .medium, width: film.shape == .tall ? 0.82 : 0.78, place: c.place, box: c.style == .box, lit: lit), under)
    }

    private func text(_ key: String, _ t: String, second: String = "", size points: Double, weight: Lettering.Weight, width: Double, place: ScreenText.Place, box: Bool = false, lit: Int? = nil) -> CIImage {
        if let i = lock.withLock({ texts[key] }) { return i }
        let i = Lettering.draw(t, second: second, points: points, weight: weight, width: size.width * width, box: box, lit: lit)
        let c = CIImage(cgImage: i), e = c.extent
        // Phone apps put their own buttons at the bottom of tall films, so captions keep clear of them.
        let edge = film.shape == .tall ? size.height * 0.17 : size.height * 0.075
        let air = weight == .medium && !box ? points * (Lettering.cloud - 0.55) : 0
        let y = switch place { case .top: size.height - e.height - edge * 0.9 + air; case .middle: (size.height - e.height) / 2; case .bottom: edge - air }
        let out = c.transformed(by: .init(translationX: ((size.width - e.width) / 2).rounded(), y: y.rounded()))
        lock.withLock { if texts.count > 160 { texts.removeAll() }; texts[key] = out }
        return out
    }

    // MARK: Small helpers

    func ease(_ p: Double) -> Double { let q = min(1, max(0, p)); return q * q * (3 - 2 * q) }
    /// 0 outside, 1 inside, with soft edges.
    func band(_ t: Double, _ a: Double, _ b: Double, _ soft: Double) -> Double { ease((t - a) / soft) * ease((b - t) / soft) }
    func over(_ a: CIImage, _ b: CIImage) -> CIImage { a.composited(over: b).cropped(to: frame) }
    func alpha(_ i: CIImage, _ a: Double) -> CIImage {
        if a > 0.995 { return i }
        return i.applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: a, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: a, z: 0, w: 0), "inputBVector": CIVector(x: 0, y: 0, z: a, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: a)])
    }
    func dark(_ i: CIImage, _ a: Double) -> CIImage { a < 0.005 ? i : over(CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: a)), i) }
    func fade(_ a: CIImage, _ b: CIImage, _ p: Double) -> CIImage {
        if p <= 0.001 { return a }; if p >= 0.999 { return b }
        let f = CIFilter.dissolveTransition(); f.inputImage = a; f.targetImage = b; f.time = Float(p)
        return (f.outputImage ?? b).cropped(to: frame)
    }
}

/// Letters for films, drawn once and reused.
enum Lettering {
    enum Weight: String { case light = "Light", regular = "Regular", medium = "Medium", semi = "Semi" }
    static func font(_ size: Double, _ w: Weight) -> UIFont { UIFont(name: "StillwayText-\(w.rawValue)", size: size) ?? .systemFont(ofSize: size, weight: w == .light ? .light : w == .regular ? .regular : .medium) }

    /// Room around a caption for its cloud, in letter heights.
    static let cloud = 1.5
    static func draw(_ t: String, second: String, points: Double, weight: Weight, width: Double, box: Bool, lit: Int?) -> CGImage {
        let para = NSMutableParagraphStyle(); para.alignment = .center; para.lineBreakMode = .byWordWrapping; para.lineHeightMultiple = points > 50 ? 0.96 : 1.02; para.lineBreakStrategy = .pushOut
        let small = weight == .medium
        let shade = NSShadow(); shade.shadowBlurRadius = points * (small ? 0.16 : 0.22); shade.shadowColor = UIColor.black.withAlphaComponent(box ? 0 : small ? 0.75 : 0.42); shade.shadowOffset = .init(width: 0, height: points * 0.03)
        let a: [NSAttributedString.Key: Any] = [.font: font(points, weight), .foregroundColor: UIColor.white, .paragraphStyle: para, .kern: -points * (weight == .light ? 0.03 : 0.012), .shadow: shade]
        let s = NSMutableAttributedString(string: t, attributes: a)
        if let lit {
            var at = 0
            for (i, w) in t.split(separator: " ", omittingEmptySubsequences: false).enumerated() {
                let r = NSRange(location: at, length: w.utf16.count)
                if i > lit { s.addAttribute(.foregroundColor, value: UIColor.white.withAlphaComponent(0.52), range: r) }
                at += w.utf16.count + 1
            }
        }
        if !second.isEmpty { var b = a; b[.font] = font(points * 0.42, .regular); b[.kern] = -points * 0.004; b[.foregroundColor] = UIColor.white.withAlphaComponent(0.82); s.append(NSAttributedString(string: "\n" + second, attributes: b)) }
        let pad = points * (small && !box ? cloud : 0.55)
        let r = s.boundingRect(with: CGSize(width: width, height: 5000), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        let size = CGSize(width: ceil(r.width) + pad * 2, height: ceil(r.height) + pad * 2)
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = false; f.preferredRange = .standard
        let img = UIGraphicsImageRenderer(size: size, format: f).image { _ in
            if box { UIColor(red: 0.055, green: 0.059, blue: 0.063, alpha: 0.972).setFill(); UIBezierPath(roundedRect: CGRect(x: pad * 0.32, y: pad * 0.5, width: size.width - pad * 0.64, height: size.height - pad), cornerRadius: points * 0.22).fill() }
            // Handwriting, leaves, a white shirt: a soft dark cloud behind the letters keeps them readable on anything.
            // The picture is mixed in linear light, where black looks thinner than it is. Drawn twice, it looks as dark as it says.
            if small, !box, let g = UIGraphicsGetCurrentContext() {
                g.saveGState(); g.setShadow(offset: CGSize(width: size.width * 2, height: 0), blur: points * 1.1, color: UIColor.black.withAlphaComponent(0.72).cgColor)
                let cloud = UIBezierPath(roundedRect: CGRect(x: pad - size.width * 2, y: pad, width: ceil(r.width), height: ceil(r.height)), cornerRadius: points * 0.5)
                UIColor.black.setFill(); cloud.fill(); cloud.fill()
                g.restoreGState()
            }
            s.draw(with: CGRect(x: pad, y: pad, width: ceil(r.width), height: ceil(r.height)), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        }
        return img.cgImage!
    }
}
