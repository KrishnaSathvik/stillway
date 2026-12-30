import AVFoundation
import CoreImage
import StillwayKit
import UIKit

/// A film ready to play or save.
struct Reel: @unchecked Sendable {
    let asset: AVComposition
    let video: AVVideoComposition
    let mix: AVAudioMix
    let stage: Stage
    var length: Double { stage.timing.length }

    @MainActor func item() -> AVPlayerItem {
        let i = AVPlayerItem(asset: asset)
        i.videoComposition = video; i.audioMix = mix
        i.audioTimePitchAlgorithm = .spectral
        return i
    }
}

enum FilmTrouble: LocalizedError {
    case empty, blank, save(String), full
    var errorDescription: String? {
        switch self {
        case .empty: "This film has no scenes yet."
        case .blank: "Stillway couldn’t put the film together. Close the app, open it again and try once more."
        case .save(let why): why
        case .full: "Your iPhone is full. Make some room, then save again."
        }
    }
}

/// Puts pictures, voice, music and sounds on one timeline.
enum FilmMaker {
    static func size(_ shape: StillwayKit.Shape, short: Double) -> CGSize {
        func even(_ d: Double) -> Double { (d / 2).rounded() * 2 }
        return shape.ratio >= 1 ? CGSize(width: even(short * shape.ratio), height: even(short)) : CGSize(width: even(short), height: even(short / shape.ratio))
    }
    static func time(_ s: Double) -> CMTime { CMTime(seconds: s, preferredTimescale: 600) }

    /// Pictures a second. Tests ask for fewer, because a Mac without a graphics chip draws them slowly.
    static nonisolated(unsafe) var rate: Int32 = 30
    static func reel(_ film: Film, shelf: Shelf, short: Double = 720, fps: Int32 = rate) async throws -> Reel {
        guard !film.scenes.isEmpty else { throw FilmTrouble.empty }
        let files = Files(shelf: shelf, film: film.id)
        let stage = Stage(film: film, size: size(film.shape, short: short), files: files)
        let timing = stage.timing, total = time(timing.length)
        let comp = AVMutableComposition()

        // Something has to run underneath, so that every moment gets drawn even when there are only photos.
        guard let blank = Bundle.main.url(forResource: "blank", withExtension: "mp4"), let base = comp.addMutableTrack(withMediaType: .video, preferredTrackID: 1) else { throw FilmTrouble.blank }
        let black = AVURLAsset(url: blank)
        guard let source = try await black.loadTracks(withMediaType: .video).first else { throw FilmTrouble.blank }
        let blackLength = try await black.load(.duration)
        var at = CMTime.zero
        while at < total { let l = min(blackLength, total - at); try base.insertTimeRange(CMTimeRange(start: .zero, duration: l), of: source, at: at); at = at + l }

        var volumes: [AVMutableAudioMixInputParameters] = []
        // MARK: Clips, on two tracks in turn, so that one can still run while the next comes in.
        var clips: [Int: (track: CMPersistentTrackID, turn: CGAffineTransform, from: Double, to: Double)] = [:]
        let rows = [comp.addMutableTrack(withMediaType: .video, preferredTrackID: 11), comp.addMutableTrack(withMediaType: .video, preferredTrackID: 12)]
        let sounds = [comp.addMutableTrack(withMediaType: .audio, preferredTrackID: 21), comp.addMutableTrack(withMediaType: .audio, preferredTrackID: 22)]
        let soundVolumes = sounds.map { AVMutableAudioMixInputParameters(track: $0) }
        var row = 0
        for (i, scene) in film.scenes.enumerated() {
            guard let p = scene.picture, p.kind == .clip, let url = files.url(p.file) else { continue }
            let slot = timing.slots[i], asset = AVURLAsset(url: url)
            guard let v = try? await asset.loadTracks(withMediaType: .video).first, let turn = try? await v.load(.preferredTransform), let length = try? await asset.load(.duration).seconds else { continue }
            stage.posters[i] = await Images.frame(of: url, at: min(scene.clipStart + 0.05, max(0, length - 0.1)), most: max(stage.size.width, stage.size.height))
            let tail = i + 1 < timing.slots.count ? timing.slots[i + 1].joinLength : 0
            let speed = max(0.1, scene.speed), want = (slot.length + tail) * speed
            let have = min(want, length - scene.clipStart - 0.02)
            guard have > 0.05 else { continue }
            let range = CMTimeRange(start: time(scene.clipStart), duration: time(have)), shown = time(have / speed)
            try? rows[row]?.insertTimeRange(range, of: v, at: time(slot.start))
            if speed != 1 { rows[row]?.scaleTimeRange(CMTimeRange(start: time(slot.start), duration: range.duration), toDuration: shown) }
            clips[i] = (rows[row]!.trackID, turn, slot.start, slot.start + shown.seconds)
            if scene.keepsClipSound, let s = try? await asset.loadTracks(withMediaType: .audio).first {
                let heard = min(have, slot.length * speed)
                try? sounds[row]?.insertTimeRange(CMTimeRange(start: range.start, duration: time(heard)), of: s, at: time(slot.start))
                if speed != 1 { sounds[row]?.scaleTimeRange(CMTimeRange(start: time(slot.start), duration: time(heard)), toDuration: time(heard / speed)) }
                fades(soundVolumes[row], from: slot.start, to: slot.start + heard / speed, volume: scene.hasWords ? 0.3 : 1)
            }
            row = 1 - row
        }
        volumes += soundVolumes

        // MARK: Voice
        var talks: [(Double, Double)] = []
        if film.narrator.kind != .silent, let voice = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: 31) {
            for (i, scene) in film.scenes.enumerated() {
                guard let s = scene.spoken, let url = files.url(s.file) else { continue }
                let a = AVURLAsset(url: url)
                guard let track = try? await a.loadTracks(withMediaType: .audio).first, let end = try? await a.load(.duration).seconds else { continue }
                var t = timing.slots[i].voiceAt
                for p in s.pieces {
                    let l = min(p.length, end - p.start); guard l > 0.02 else { continue }
                    try? voice.insertTimeRange(CMTimeRange(start: time(p.start), duration: time(l)), of: track, at: time(t)); t += p.length
                }
                talks.append((timing.slots[i].voiceAt, t))
            }
            let m = AVMutableAudioMixInputParameters(track: voice); m.setVolume(1, at: .zero); volumes.append(m)
        }

        // MARK: Sounds of a place, two tracks so that neighbours can overlap
        let place = [comp.addMutableTrack(withMediaType: .audio, preferredTrackID: 41), comp.addMutableTrack(withMediaType: .audio, preferredTrackID: 42)]
        let placeVolumes = place.map { AVMutableAudioMixInputParameters(track: $0) }
        var turn = 0
        for (i, scene) in film.scenes.enumerated() {
            guard let s = scene.sound else { continue }
            let url = switch s.kind { case .place(let id): Files.place(id); case .file(let n, _): files.url(n) }
            guard let url, let track = place[turn] else { continue }
            let from = timing.slots[i].start, to = min(timing.slots[i].end + 0.5, timing.length)
            try? await loop(url, into: track, from: from, to: to, start: 0)
            fades(placeVolumes[turn], from: from, to: to, volume: Float(s.volume), soft: 0.5)
            turn = 1 - turn
        }
        volumes += placeVolumes

        // MARK: Music that steps back when someone speaks
        if let m = film.music, let track = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: 51) {
            let url = switch m.source { case .tune(let id): Files.music(id); case .file(let n, _): files.url(n) }
            if let url {
                try? await loop(url, into: track, from: 0, to: timing.length, start: m.from)
                let p = AVMutableAudioMixInputParameters(track: track)
                duck(p, volume: Float(m.volume), talks: m.stepsBack ? talks : [], length: timing.length)
                volumes.append(p)
            }
        }
        for t in comp.tracks where t.segments.isEmpty { comp.removeTrack(t) }

        let mix = AVMutableAudioMix(); mix.inputParameters = volumes.filter { v in comp.tracks.contains { $0.trackID == v.trackID } }
        let video = AVMutableVideoComposition()
        video.customVideoCompositorClass = Drawer.self
        video.renderSize = stage.size
        video.frameDuration = CMTime(value: 1, timescale: fps)
        video.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2; video.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2; video.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
        // One instruction for each stretch in which the same clips run.
        var cuts: [Double] = [0, timing.length]
        for c in clips.values { cuts.append(c.from); cuts.append(c.to) }
        var edges: [CMTime] = []
        for c in cuts.sorted() where c >= 0 && c <= timing.length { let t = time(c); if let l = edges.last, (t - l).seconds <= 0.004 { continue }; edges.append(t) }
        var orders: [Order] = []
        for (a, b) in zip(edges, edges.dropFirst()) {
            let mid = (a.seconds + b.seconds) / 2
            let on = clips.filter { $0.value.from <= mid && mid < $0.value.to }
            orders.append(Order(stage: stage, range: CMTimeRange(start: a, end: b), clips: on.mapValues { ($0.track, $0.turn) }))
        }
        // Rounding must never leave a gap at the end.
        if let l = orders.last, l.timeRange.end < comp.duration { orders[orders.count - 1] = Order(stage: stage, range: CMTimeRange(start: l.timeRange.start, end: comp.duration), clips: l.clips) }
        video.instructions = orders
        return Reel(asset: comp.copy() as! AVComposition, video: video.copy() as! AVVideoComposition, mix: mix, stage: stage)
    }

    private static func loop(_ url: URL, into track: AVMutableCompositionTrack, from: Double, to: Double, start: Double) async throws {
        let a = AVURLAsset(url: url)
        guard let s = try await a.loadTracks(withMediaType: .audio).first else { return }
        let l = try await a.load(.duration).seconds
        var t = from, skip = min(max(0, start), max(0, l - 1))
        while t < to - 0.02 { let n = min(l - skip, to - t); guard n > 0.02 else { break }; try track.insertTimeRange(CMTimeRange(start: time(skip), duration: time(n)), of: s, at: time(t)); t += n; skip = 0 }
    }

    private static func fades(_ p: AVMutableAudioMixInputParameters, from: Double, to: Double, volume: Float, soft: Double = 0.18) {
        let s = min(soft, (to - from) / 3)
        p.setVolumeRamp(fromStartVolume: 0, toEndVolume: volume, timeRange: CMTimeRange(start: time(from), end: time(from + s)))
        p.setVolumeRamp(fromStartVolume: volume, toEndVolume: 0, timeRange: CMTimeRange(start: time(to - s), end: time(to)))
    }

    /// Down before the voice, up again when it has been quiet for a moment.
    static func duck(_ p: AVMutableAudioMixInputParameters, volume v: Float, talks: [(Double, Double)], length: Double) {
        var joined: [(Double, Double)] = []
        for t in talks.sorted(by: { $0.0 < $1.0 }) { if let l = joined.last, t.0 - l.1 < 1.8 { joined[joined.count - 1].1 = max(l.1, t.1) } else { joined.append(t) } }
        let low = v * 0.34, out = min(2.5, length / 4), end = length - out
        var marks: [(Double, Float)] = [(0, 0), (min(0.6, length / 6), v)]
        for (a, b) in joined {
            let x = max(marks.last!.0 + 0.01, a - 0.45), y = max(x + 0.05, a + 0.05)
            marks.append((x, marks.last!.1)); marks.append((y, low)); marks.append((max(y + 0.01, b + 0.1), low)); marks.append((max(y + 0.02, b + 0.9), v))
        }
        marks = marks.filter { $0.0 < end }
        marks.append((end, marks.last?.1 ?? v)); marks.append((length, 0))
        for (a, b) in zip(marks, marks.dropFirst()) where b.0 - a.0 > 0.001 { p.setVolumeRamp(fromStartVolume: a.1, toEndVolume: b.1, timeRange: CMTimeRange(start: time(a.0), end: time(b.0))) }
    }

    // MARK: Saving

    enum Quality: String, CaseIterable, Identifiable, Codable {
        case small, good, best
        var id: String { rawValue }
        var name: String { switch self { case .small: "Small file"; case .good: "Good"; case .best: "Best" } }
        var about: String { switch self { case .small: "Quick to send"; case .good: "Right for almost everything"; case .best: "For a big TV. Takes longer and needs more space." } }
        var short: Double { switch self { case .small: 720; case .good: 1080; case .best: 2160 } }
        /// Megabytes for a minute, roughly.
        var perMinute: Double { switch self { case .small: 30; case .good: 75; case .best: 260 } }
    }

    static func save(_ film: Film, shelf: Shelf, quality: Quality, to url: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        let reel = try await reel(film, shelf: shelf, short: quality.short)
        try? FileManager.default.removeItem(at: url)
        guard let s = AVAssetExportSession(asset: reel.asset, presetName: quality == .best ? AVAssetExportPresetHEVCHighestQuality : AVAssetExportPresetHighestQuality) else { throw FilmTrouble.blank }
        s.videoComposition = reel.video; s.audioMix = reel.mix; s.shouldOptimizeForNetworkUse = true
        // Left alone it makes files twice as big as anyone needs. This keeps to what the Save page says.
        s.fileLengthLimit = Int64(max(1.5, quality.perMinute * reel.length / 60) * 1_000_000)
        s.metadata = [(AVMetadataIdentifier.commonIdentifierTitle, film.title), (.commonIdentifierSoftware, "Stillway")].map { let m = AVMutableMetadataItem(); m.identifier = $0; m.value = $1 as NSString; m.extendedLanguageTag = "und"; return m }
        let box = UncheckedBox(s)
        let watch = Task { for await state in box.value.states(updateInterval: 0.2) { if case .exporting(let p) = state { progress(p.fractionCompleted) } } }
        defer { watch.cancel() }
        do { try await box.value.export(to: url, as: .mp4) }
        catch is CancellationError { try? FileManager.default.removeItem(at: url); throw CancellationError() }
        catch {
            try? FileManager.default.removeItem(at: url)
            if Task.isCancelled { throw CancellationError() }
            let e = error as NSError
            if e.code == AVError.diskFull.rawValue || e.code == NSFileWriteOutOfSpaceError { throw FilmTrouble.full }
            throw FilmTrouble.save("The film couldn’t be saved. Keep Stillway open while it works, and try again.")
        }
        progress(1)
    }

    /// One moment of a film as a picture.
    static func still(_ film: Film, shelf: Shelf, at t: Double, short: Double = 720) async throws -> UIImage {
        let r = try await reel(film, shelf: shelf, short: short)
        let g = AVAssetImageGenerator(asset: r.asset)
        g.videoComposition = r.video; g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = .zero
        return UIImage(cgImage: try await g.image(at: time(min(max(0, t), r.length - 0.05))).image)
    }
}

struct UncheckedBox<T>: @unchecked Sendable { let value: T; init(_ v: T) { value = v } }

/// What to draw for one stretch of time.
final class Order: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    let stage: Stage, timeRange: CMTimeRange, clips: [Int: (CMPersistentTrackID, CGAffineTransform)]
    let enablePostProcessing = false, containsTweening = true
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID = kCMPersistentTrackID_Invalid
    init(stage: Stage, range: CMTimeRange, clips: [Int: (CMPersistentTrackID, CGAffineTransform)]) {
        self.stage = stage; timeRange = range; self.clips = clips
        requiredSourceTrackIDs = ([1] + clips.values.map(\.0)).map { NSNumber(value: $0) }
    }
}

/// The part iOS calls for every frame.
final class Drawer: NSObject, AVVideoCompositing, @unchecked Sendable {
    let sourcePixelBufferAttributes: [String: any Sendable]? = [kCVPixelBufferPixelFormatTypeKey as String: [kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelFormatType_32BGRA]]
    let requiredPixelBufferAttributesForRenderContext: [String: any Sendable] = [kCVPixelBufferPixelFormatTypeKey as String: [kCVPixelFormatType_32BGRA]]
    private let queue = DispatchQueue(label: "stillway.draw", qos: .userInitiated)
    private static let context = CIContext(options: [.cacheIntermediates: false, .name: "film"])
    private static let space = CGColorSpace(name: CGColorSpace.itur_709) ?? CGColorSpaceCreateDeviceRGB()
    private let lock = NSLock()
    private var stopped = 0

    func renderContextChanged(_ c: AVVideoCompositionRenderContext) {}
    func startRequest(_ r: AVAsynchronousVideoCompositionRequest) {
        let mine = lock.withLock { stopped }
        let box = UncheckedBox(r)
        queue.async { [self] in
            let r = box.value
            autoreleasepool {
                if lock.withLock({ stopped }) != mine { r.finishCancelledRequest(); return }
                guard let o = r.videoCompositionInstruction as? Order, let out = r.renderContext.newPixelBuffer() else { r.finish(with: NSError(domain: "Stillway", code: 1)); return }
                let img = o.stage.draw(at: r.compositionTime.seconds) { i in
                    guard let (track, turn) = o.clips[i], let b = r.sourceFrame(byTrackID: track) else { return nil }
                    let raw = CIImage(cvPixelBuffer: b)
                    // Clips store which way is up in a transform meant for a picture that starts at the top.
                    guard !turn.isIdentity else { return raw }
                    let h = raw.extent.height
                    let flip = CGAffineTransform(scaleX: 1, y: -1).translatedBy(x: 0, y: -h)
                    let up = raw.transformed(by: flip.concatenating(turn)), e = up.extent
                    return up.transformed(by: CGAffineTransform(scaleX: 1, y: -1).translatedBy(x: 0, y: -(e.minY * 2 + e.height)))
                }
                let s = r.renderContext.size
                let k = o.stage.size == s ? img : img.transformed(by: .init(scaleX: s.width / o.stage.size.width, y: s.height / o.stage.size.height))
                Self.context.render(k, to: out, bounds: CGRect(origin: .zero, size: s), colorSpace: Self.space)
                r.finish(withComposedVideoFrame: out)
            }
        }
    }
    func cancelAllPendingVideoCompositionRequests() { lock.withLock { stopped += 1 } }
}
