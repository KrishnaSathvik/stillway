import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import StillwayKit
import UIKit

/// Finds a film's files: its own folder first, then what ships with the app.
struct Files: Sendable {
    let shelf: Shelf
    let film: Film.ID
    func url(_ name: String) -> URL? {
        let own = shelf.file(name, in: film)
        if FileManager.default.fileExists(atPath: own.path) { return own }
        let parts = name.split(separator: ".", maxSplits: 1).map(String.init)
        return parts.count == 2 ? Bundle.main.url(forResource: parts[0], withExtension: parts[1]) : nil
    }
    static func music(_ id: String) -> URL? { Bundle.main.url(forResource: id, withExtension: "m4a") }
    static func place(_ id: String) -> URL? { Bundle.main.url(forResource: "place-" + id, withExtension: "m4a") }
}

enum Images {
    /// Reads a picture no larger than needed, the right way up.
    static func load(_ url: URL, most: CGFloat) -> CGImage? {
        guard let s = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return load(s, most: most)
    }
    static func load(_ data: Data, most: CGFloat) -> CGImage? {
        guard let s = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return load(s, most: most)
    }
    private static func load(_ s: CGImageSource, most: CGFloat) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: most] as CFDictionary)
    }
    static func frame(of clip: URL, at time: Double, most: CGFloat) async -> CGImage? {
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: clip))
        g.appliesPreferredTrackTransform = true; g.maximumSize = CGSize(width: most, height: most)
        g.requestedTimeToleranceBefore = CMTime(seconds: 0.2, preferredTimescale: 600); g.requestedTimeToleranceAfter = CMTime(seconds: 0.4, preferredTimescale: 600)
        return try? await g.image(at: CMTime(seconds: time, preferredTimescale: 600)).image
    }
}

/// Small pictures for the screens, kept in memory.
actor Thumbs {
    static let shared = Thumbs()
    private let cache = NSCache<NSString, UIImage>()
    private var busy: [String: Task<UIImage?, Never>] = [:]
    /// The size each picture was last read in.
    private var last: [String: String] = [:]
    init() { cache.totalCostLimit = 90 << 20 }

    func image(_ picture: Picture, files: Files, most: CGFloat, at: Double = 0) async -> UIImage? {
        let key = "\(files.film)-\(picture.file)-\(Int(most))-\(Int(at * 10))"
        if let i = cache.object(forKey: key as NSString) { return i }
        if let t = busy[key] { return await t.value }
        let t = Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let url = files.url(picture.file) else { return nil }
            let c = picture.kind == .photo ? Images.load(url, most: most) : await Images.frame(of: url, at: at + 0.1, most: most)
            return c.map { UIImage(cgImage: $0) }
        }
        busy[key] = t
        let i = await t.value
        busy[key] = nil
        if let i { cache.setObject(i, forKey: key as NSString, cost: Int(i.size.width * i.size.height * 4)); last["\(files.film)-\(picture.file)-\(Int(at * 10))"] = key }
        return i
    }
    /// The same picture in another size, when it's already here: something to look at until the right one is ready.
    func ready(_ picture: Picture, film: Film.ID, at: Double = 0) -> UIImage? { last["\(film)-\(picture.file)-\(Int(at * 10))"].flatMap { cache.object(forKey: $0 as NSString) } }
    func forget() { cache.removeAllObjects(); last = [:] }
}

/// Colors for a whole scene. Quiet versions: the photo should still look like the photo.
enum Looks {
    static func apply(_ look: Look, _ amount: Double, to image: CIImage) -> CIImage {
        guard look != .natural, amount > 0.01 else { return image }
        let e = image.extent, out: CIImage
        func tone(sat: Double = 1, bright: Double = 0, contrast: Double = 1, _ i: CIImage) -> CIImage {
            let f = CIFilter.colorControls(); f.inputImage = i; f.saturation = Float(sat); f.brightness = Float(bright); f.contrast = Float(contrast); return f.outputImage ?? i
        }
        func heat(_ to: Double, _ tint: Double = 0, _ i: CIImage) -> CIImage {
            let f = CIFilter.temperatureAndTint(); f.inputImage = i; f.neutral = CIVector(x: 6500, y: 0); f.targetNeutral = CIVector(x: to, y: tint); return f.outputImage ?? i
        }
        func curve(_ p: [Double], _ i: CIImage) -> CIImage {
            let f = CIFilter.toneCurve(); f.inputImage = i
            f.point0 = CGPoint(x: 0, y: p[0]); f.point1 = CGPoint(x: 0.25, y: p[1]); f.point2 = CGPoint(x: 0.5, y: p[2]); f.point3 = CGPoint(x: 0.75, y: p[3]); f.point4 = CGPoint(x: 1, y: p[4]); return f.outputImage ?? i
        }
        func edge(_ k: Double, _ i: CIImage) -> CIImage {
            let f = CIFilter.vignette(); f.inputImage = i; f.intensity = Float(k); f.radius = Float(max(e.width, e.height) / 1000); return f.outputImage ?? i
        }
        switch look {
        case .natural: out = image
        case .warm: out = curve([0.015, 0.26, 0.53, 0.78, 0.99], tone(sat: 1.06, heat(4900, 4, image)))
        case .cool: out = curve([0.01, 0.245, 0.505, 0.76, 1], tone(sat: 0.9, heat(8600, -3, image)))
        case .bright: out = curve([0.03, 0.32, 0.6, 0.83, 1], image)
        case .dim: out = edge(0.5, curve([0, 0.17, 0.4, 0.67, 0.93], tone(sat: 0.95, image)))
        case .soft:
            let g = CIFilter.gaussianBlur(); g.inputImage = image.clampedToExtent(); g.radius = Float(e.width / 90)
            let glow = (g.outputImage ?? image).cropped(to: e).applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.38)])
            out = curve([0.05, 0.29, 0.54, 0.79, 0.985], tone(sat: 0.94, glow.composited(over: image)))
        case .rich: out = curve([0, 0.235, 0.51, 0.785, 1], tone(sat: 1.26, image))
        case .faded: out = curve([0.09, 0.3, 0.52, 0.75, 0.94], tone(sat: 0.68, image))
        case .old:
            let warm = curve([0.08, 0.28, 0.53, 0.77, 0.94], tone(sat: 0.74, heat(5000, 8, image)))
            let n = CIFilter.randomGenerator().outputImage?.cropped(to: e).applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0), "inputGVector": CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0), "inputBVector": CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0.075)])
            out = edge(0.7, n?.applyingFilter("CISoftLightBlendMode", parameters: [kCIInputBackgroundImageKey: warm]) ?? warm)
        case .blackWhite: out = curve([0.01, 0.235, 0.51, 0.79, 0.99], tone(sat: 0, image))
        }
        let done = out.cropped(to: e)
        guard amount < 0.99 else { return done }
        let d = CIFilter.dissolveTransition(); d.inputImage = image; d.targetImage = done; d.time = Float(amount)
        return (d.outputImage ?? done).cropped(to: e)
    }
}
