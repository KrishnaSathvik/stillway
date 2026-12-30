import AVFoundation
import CoreTransferable
import ImageIO
import PhotosUI
import StillwayKit
import SwiftUI
import UniformTypeIdentifiers
import Vision

/// Brings photos and clips into a film's folder and looks at them: when they were taken, where the faces are, what they show.
enum PhotosIn {
    struct Clip: Transferable {
        let url: URL
        static var transferRepresentation: some TransferRepresentation {
            FileRepresentation(contentType: .movie) { SentTransferredFile($0.url) } importing: { r in
                let to = FileManager.default.temporaryDirectory.appendingPathComponent("clip-\(UUID().uuidString).\(r.file.pathExtension.isEmpty ? "mov" : r.file.pathExtension)")
                try FileManager.default.copyItem(at: r.file, to: to)
                return Clip(url: to)
            }
        }
    }

    /// Gives back what could be read, and how many could not.
    static func bring(_ items: [PhotosPickerItem], into film: Film.ID, shelf: Shelf, each: @escaping @MainActor (Int) -> Void) async -> (got: [PlanMaker.Brought], failed: Int) {
        var out: [Int: PlanMaker.Brought] = [:], done = 0
        // Three at a time: quick, without filling the memory.
        await withTaskGroup(of: (Int, PlanMaker.Brought?).self) { g in
            var next = 0
            func add() { guard next < items.count else { return }; let i = next, item = items[i]; next += 1; g.addTask { (i, await one(item, film, shelf)) } }
            for _ in 0..<3 { add() }
            for await (i, b) in g { out[i] = b; done += 1; let d = done; await each(d); add() }
        }
        return (out.sorted { $0.key < $1.key }.map(\.value), items.count - out.count)
    }

    private static func one(_ item: PhotosPickerItem, _ film: Film.ID, _ shelf: Shelf) async -> PlanMaker.Brought? {
        if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
            guard let c = try? await item.loadTransferable(type: Clip.self) else { return nil }
            defer { try? FileManager.default.removeItem(at: c.url) }
            return await clip(c.url, film, shelf)
        }
        let t = Date(); guard let d = try? await item.loadTransferable(type: Data.self) else { log("not loaded", t); return nil }
        log("loaded", t)
        return await photo(d, film, shelf)
    }

    static func file(_ url: URL, into film: Film.ID, shelf: Shelf) async -> PlanMaker.Brought? {
        let open = url.startAccessingSecurityScopedResource(); defer { if open { url.stopAccessingSecurityScopedResource() } }
        if let t = UTType(filenameExtension: url.pathExtension), t.conforms(to: .movie) { return await clip(url, film, shelf) }
        guard let d = try? Data(contentsOf: url) else { return nil }
        return await photo(d, film, shelf)
    }

    static func photo(_ data: Data, _ film: Film.ID, _ shelf: Shelf, source: Picture.Source = .own) async -> PlanMaker.Brought? {
        guard let img = Images.load(data, most: 3200) else { return nil }
        let name = "photo-\(UUID().uuidString.prefix(8)).jpg", to = shelf.file(name, in: film)
        try? FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Written new, so the place it was taken and other hidden details stay behind.
        guard let d = CGImageDestinationCreateWithURL(to as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(d, img, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(d) else { return nil }
        var p = Picture(kind: .photo, file: name, source: source, ratio: Double(img.width) / Double(img.height), taken: taken(data))
        let (focus, label) = await looked(img)
        p.focus = focus
        return .init(picture: p, label: label)
    }

    static func clip(_ url: URL, _ film: Film.ID, _ shelf: Shelf, source: Picture.Source = .own) async -> PlanMaker.Brought? {
        let a = AVURLAsset(url: url)
        guard let t = try? await a.loadTracks(withMediaType: .video).first, let size = try? await t.load(.naturalSize), let turn = try? await t.load(.preferredTransform), let l = try? await a.load(.duration).seconds, l > 0.2 else { return nil }
        let name = "clip-\(UUID().uuidString.prefix(8)).\(url.pathExtension.isEmpty ? "mov" : url.pathExtension)", to = shelf.file(name, in: film)
        try? FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard (try? FileManager.default.copyItem(at: url, to: to)) != nil else { return nil }
        let r = CGRect(origin: .zero, size: size).applying(turn)
        var p = Picture(kind: .clip, file: name, source: source, ratio: abs(r.width) / max(1, abs(r.height)), clipLength: l, taken: (try? await a.load(.creationDate)?.load(.dateValue)) ?? nil)
        var label: String?
        if let f = await Images.frame(of: to, at: l * 0.3, most: 900) { (p.focus, label) = await looked(f) }
        return .init(picture: p, label: label)
    }

    private static func taken(_ d: Data) -> Date? {
        guard let s = CGImageSourceCreateWithData(d as CFData, nil), let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any], let e = p[kCGImagePropertyExifDictionary] as? [CFString: Any], let t = e[kCGImagePropertyExifDateTimeOriginal] as? String else { return nil }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy:MM:dd HH:mm:ss"; return f.date(from: t)
    }

    /// Everyday words for what the phone recognises. Anything else stays unnamed.
    private static let names: [String: String] = ["beach": "The beach", "mountain": "Mountains", "snow": "Snow", "sunset_sunrise": "The sky", "ocean": "The sea", "lake": "The lake", "river": "The river", "forest": "The woods", "dog": "The dog", "cat": "The cat", "food": "The food", "cake": "The cake", "birthday_cake": "The cake", "wedding": "The wedding", "bride": "The bride", "flower": "Flowers", "bouquet": "Flowers", "car": "The car", "bicycle": "The bike", "train": "The train", "airplane": "The plane", "boat": "The boat", "baby": "The baby", "crowd": "Everyone", "people": "People", "cityscape": "The city", "street": "The street", "house": "The house", "kitchen": "The kitchen", "campfire": "The fire", "tent": "The tent", "waterfall": "The waterfall", "bridge": "The bridge", "garden": "The garden", "stage": "The stage", "guitar": "The guitar", "desert": "The desert", "fireworks": "Fireworks", "christmas_tree": "The tree", "coffee": "Coffee", "horse": "The horse", "bird": "The bird", "playground": "The playground", "swimming_pool": "The pool", "stadium": "The game"]

    /// Looking helps with the framing and the name, but nobody should wait for it: after a few seconds the photo goes in as it is.
    private static let looker = DispatchQueue(label: "look", qos: .utility)
    private final class Once: @unchecked Sendable {
        private let lock = NSLock(); private var c: CheckedContinuation<(Point?, String?), Never>?
        init(_ c: CheckedContinuation<(Point?, String?), Never>) { self.c = c }
        var over: Bool { lock.withLock { c == nil } }
        func say(_ r: (Point?, String?)) { let x = lock.withLock { let x = c; c = nil; return x }; x?.resume(returning: r) }
    }
    static func looked(_ img: CGImage, within s: Double = 4) async -> (Point?, String?) {
        await withCheckedContinuation { c in
            let once = Once(c)
            looker.async { guard !once.over else { return }; let t = Date(); let r = look(img); log("looked", t); once.say(r) }
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + s) { once.say((nil, nil)) }
        }
    }
    static func log(_ what: String, _ from: Date) {
        #if DEBUG
        NSLog("BROUGHT %@ %.1f", what, Date().timeIntervalSince(from))
        #endif
    }
    static func look(_ img: CGImage) -> (Point?, String?) {
        let faces = VNDetectFaceRectanglesRequest(), what = VNClassifyImageRequest(), eye = VNGenerateAttentionBasedSaliencyImageRequest()
        #if targetEnvironment(simulator)
        for r in [faces, what, eye] as [VNRequest] { if let cpu = try? r.supportedComputeStageDevices[.main]?.first(where: { if case .cpu = $0 { true } else { false } }) { r.setComputeDevice(cpu, for: .main) } }
        #endif
        let h = VNImageRequestHandler(cgImage: img)
        for r in [faces, what, eye] as [VNRequest] { try? h.perform([r]) }
        var focus: Point?
        if let f = faces.results, !f.isEmpty {
            let r = f.map(\.boundingBox).reduce(f[0].boundingBox) { $0.union($1) }
            focus = Point(r.midX, 1 - r.midY)
        } else if let s = eye.results?.first?.salientObjects?.first?.boundingBox { focus = Point(s.midX, 1 - s.midY) }
        let label = what.results?.filter { $0.confidence > 0.35 }.sorted { $0.confidence > $1.confidence }.lazy.compactMap { names[$0.identifier] }.first
        return (focus, label)
    }

    /// The liveliest few seconds of a long clip: faces and sharpness, looked at once a second or so.
    static func bestMoment(_ url: URL, length: Double, want: Double) async -> Double {
        guard length > want + 1 else { return 0 }
        let n = min(24, Int(length / 1.2)); guard n > 2 else { return 0 }
        var score: [Double] = []
        for i in 0..<n {
            guard let f = await Images.frame(of: url, at: Double(i) / Double(n) * length, most: 420) else { score.append(0); continue }
            let r = VNDetectFaceRectanglesRequest(); try? VNImageRequestHandler(cgImage: f).perform([r])
            let faces = (r.results ?? []).reduce(0.0) { $0 + min(0.35, $1.boundingBox.width) }
            score.append(faces * 2 + sharp(f))
        }
        let step = length / Double(n), span = max(1, Int(want / step))
        let best = (0...(n - span)).max { a, b in score[a..<(a + span)].reduce(0, +) < score[b..<(b + span)].reduce(0, +) } ?? 0
        return min(Double(best) * step, length - want)
    }
    private static func sharp(_ i: CGImage) -> Double {
        let w = 64, h = 64; var px = [UInt8](repeating: 0, count: w * h)
        guard let c = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return 0 }
        c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h))
        var s = 0.0; for y in 0..<h - 1 { for x in 0..<w - 1 { let k = y * w + x; s += abs(Double(px[k]) - Double(px[k + 1])) + abs(Double(px[k]) - Double(px[k + w])) } }
        return s / Double(w * h) / 255 * 4
    }
}
