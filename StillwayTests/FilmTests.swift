import AVFoundation
import StillwayKit
import Testing
import UIKit
@testable import Stillway

/// Makes real films and looks at what's in the file: length, size, picture, sound and captions.
@MainActor @Suite(.serialized) struct FilmTests {
    let shelf = Shelf(root: FileManager.default.temporaryDirectory.appendingPathComponent("films-\(UUID().uuidString)"))

    func example() throws -> Film {
        let s = Studio(root: shelf.root, keys: Keys(group: "stillway.testing"))
        return try #require(s[Example.id])
    }
    func save(_ f: Film, _ q: FilmMaker.Quality = .small, rate: Int32 = 6) async throws -> URL {
        FilmMaker.rate = rate; defer { FilmMaker.rate = 30 }
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")
        try await FilmMaker.save(f, shelf: shelf, quality: q, to: u) { _ in }
        return u
    }
    func frame(_ u: URL, _ t: Double) async throws -> CGImage {
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: u)); g.requestedTimeToleranceAfter = .zero; g.requestedTimeToleranceBefore = .zero
        return try await g.image(at: CMTime(seconds: t, preferredTimescale: 600)).image
    }
    /// Brightness of a small copy of the picture, from 0 to 1.
    func light(_ i: CGImage, _ part: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) -> [Double] {
        let c = i.cropping(to: CGRect(x: part.minX * Double(i.width), y: part.minY * Double(i.height), width: part.width * Double(i.width), height: part.height * Double(i.height)))!
        var d = [UInt8](repeating: 0, count: 64 * 36)
        let x = CGContext(data: &d, width: 64, height: 36, bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        x.draw(c, in: CGRect(x: 0, y: 0, width: 64, height: 36)); return d.map { Double($0) / 255 }
    }
    func apart(_ a: [Double], _ b: [Double]) -> Double { zip(a, b).reduce(0) { $0 + abs($1.0 - $1.1) } / Double(a.count) }
    func loud(_ u: URL, _ from: Double, _ to: Double) async throws -> Double {
        let a = AVURLAsset(url: u), t = try #require(try await a.loadTracks(withMediaType: .audio).first)
        let r = try AVAssetReader(asset: a); r.timeRange = CMTimeRange(start: CMTime(seconds: from, preferredTimescale: 600), end: CMTime(seconds: to, preferredTimescale: 600))
        let o = AVAssetReaderTrackOutput(track: t, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false])
        r.add(o); r.startReading(); var sum = 0.0, n = 0.0
        while let b = o.copyNextSampleBuffer(), let d = CMSampleBufferGetDataBuffer(b) {
            var bytes = [Int16](repeating: 0, count: CMBlockBufferGetDataLength(d) / 2); CMBlockBufferCopyDataBytes(d, atOffset: 0, dataLength: bytes.count * 2, destination: &bytes)
            for s in bytes { sum += pow(Double(s) / 32768, 2); n += 1 }
        }
        return n == 0 ? 0 : (sum / n).squareRoot()
    }

    @Test func theExampleComesOutWhole() async throws {
        let f = try example(), t = Timing(f), u = try await save(f), a = AVURLAsset(url: u)
        let length = try await a.load(.duration).seconds
        #expect(abs(length - t.length) < 0.25, "the film is \(length), the plan says \(t.length)")
        let v = try #require(try await a.loadTracks(withMediaType: .video).first), size = try await v.load(.naturalSize)
        #expect(size == CGSize(width: 1280, height: 720))
        // The first moment is what Photos shows of a film, so it isn't dark.
        let first = light(try await frame(u, 0)); #expect(first.max()! - first.min()! > 0.15 && first.reduce(0, +) / Double(first.count) > 0.08, "the film starts in the dark")
        // Every scene shows a picture, and no two scenes in a row look the same.
        var last: [Double]?
        for s in t.slots { let p = light(try await frame(u, s.start + s.length * 0.55)); let m = p.reduce(0, +) / Double(p.count); #expect(m > 0.02 && p.max()! - p.min()! > 0.1, "\(f[s.id]!.name) is blank"); if let last { #expect(apart(p, last) > 0.02, "\(f[s.id]!.name) looks like the one before") }; last = p }
        // Someone speaks, and it's louder than the music alone at the end.
        let talk = t.slots[8].start + 3, voice = try await loud(u, talk, talk + 2), end = try await loud(u, length - 0.4, length)
        #expect(voice > 0.02, "no voice: \(voice)"); #expect(end < voice / 3, "the end isn't quiet: \(end)")
        let whole = FileManager.default.temporaryDirectory.appendingPathComponent("walk-example.mp4"); try? FileManager.default.removeItem(at: whole); try FileManager.default.copyItem(at: u, to: whole)
        print("FILM \(whole.path)")
    }

    /// The example as people would save it, smooth. Takes a quarter of an hour without a graphics chip, so only when asked for.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["SMOOTH"] != nil)) func theExampleSmooth() async throws {
        let u = try await save(try example(), rate: 24), to = FileManager.default.temporaryDirectory.appendingPathComponent("example-smooth.mp4"); try? FileManager.default.removeItem(at: to); try FileManager.default.moveItem(at: u, to: to)
        print("FILM \(to.path)")
    }

    @Test func theFileIsAsBigAsTheSavePageSays() async throws {
        var f = try example(); f.scenes = Array(f.scenes[4...5]); f.closing = nil
        let u = try await save(f, rate: 30), size = Double(try u.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) / 1_000_000, said = FilmMaker.Quality.small.perMinute * Timing(f).length / 60
        print("SIZE \(size) said \(said)"); #expect(size < said * 1.3 && size > said * 0.2, "\(size) MB, the page says \(said)")
    }

    @Test func captionsAreInThePicture() async throws {
        var f = try example(); f.scenes = Array(f.scenes[4...5]); f.opening = nil; f.closing = nil; f.music = nil
        let line = try #require(CaptionMaker.lines(for: f).first), at = (line.start + line.end) / 2, low = CGRect(x: 0.15, y: 0.72, width: 0.7, height: 0.24)
        for s in Captions.Style.allCases {
            f.captions = Captions(on: true, style: s); let with = light(try await frame(try await save(f), at), low)
            f.captions.on = false; let without = light(try await frame(try await save(f), at), low)
            #expect(apart(with, without) > 0.008, "\(s.name) captions don't show")
        }
    }

    @Test func everyShapeAndQuality() async throws {
        var f = try example(); f.scenes = Array(f.scenes.prefix(2)); f.closing = nil
        for (s, w, h) in [(StillwayKit.Shape.wide, 1280.0, 720.0), (.tall, 720, 1280), (.square, 720, 720), (.portrait, 720, 900)] { f.shape = s; let v = try await AVURLAsset(url: save(f)).loadTracks(withMediaType: .video)[0].load(.naturalSize); #expect(v == CGSize(width: w, height: h), "\(s)") }
        f.shape = .wide; let v = try await AVURLAsset(url: save(f, .good, rate: 30)).loadTracks(withMediaType: .video)[0]; #expect(try await v.load(.naturalSize) == CGSize(width: 1920, height: 1080)); #expect(try await v.load(.nominalFrameRate) > 28)
    }

    @Test func emptyScenesShowTheirWords() async throws {
        var f = PlanMaker.film(idea: "A film about my grandfather’s radio shop"); f.narrator.kind = .silent
        let u = try await save(f), t = Timing(f), p = light(try await frame(u, t.slots[1].start + t.slots[1].length / 2))
        #expect(p.max()! - p.min()! > 0.2)
    }

    @Test func aMovingPhotoMovesAndAStillOneDoesnt() async throws {
        var f = try example(); f.scenes = [f.scenes[0]]; f.opening = nil; f.closing = nil; f.captions.on = false; f.scenes[0].length = 3
        for k in Move.Kind.allCases { f.scenes[0].move = Move(k, amount: 0.8); let u = try await save(f), d = apart(light(try await frame(u, 0.5)), light(try await frame(u, 2.5))); if k == .still { #expect(d < 0.004, "still: \(d)") } else { #expect(d > 0.004, "\(k.name) doesn't move: \(d)") } }
    }

    @Test func clipsPlayAndKeepTheirSoundWhenAsked() async throws {
        // A clip made from the example itself: it moves and it has sound.
        var f = try example(); f.scenes = Array(f.scenes[6...7]); f.closing = nil; let made = try await save(f)
        var g = Film(title: "Clip", origin: .clips); let b = try #require(await PhotosIn.clip(made, g.id, shelf)); #expect(b.picture.clipLength ?? 0 > 4)
        var s = Scene(name: "Clip", length: 3); s.use(b.picture); s.keepsClipSound = true; g.scenes = [s]; g.captions.on = false
        #expect(try await loud(save(g), 0.5, 2.5) > 0.01)
        g.scenes[0].keepsClipSound = false; let quiet = try await save(g); let has = try await AVURLAsset(url: quiet).loadTracks(withMediaType: .audio).first != nil
        if has { #expect(try await loud(quiet, 0.5, 2.5) < 0.001) }
        g.scenes[0].speed = 2; let fast = try await save(g); #expect(abs(try await AVURLAsset(url: fast).load(.duration).seconds - Timing(g).length) < 0.2)
    }

    @Test func musicStepsBackForTheVoice() async throws {
        var f = try example(); f.scenes = [f.scenes[8]]; f.opening = nil; f.closing = nil; f.scenes[0].length = 24; f.scenes[0].sound = nil; f.captions.on = false; f.narrator.kind = .own
        let t = Timing(f), end = t.slots[0].voiceAt + (f.scenes[0].spoken?.length ?? 0)
        // The voice is replaced by silence, so only the music is heard.
        let quiet = shelf.file("quiet.caf", in: f.id), form = try #require(AVAudioFormat(standardFormatWithSampleRate: 22050, channels: 1)), n = AVAudioFrameCount(22050 * (f.scenes[0].spoken?.length ?? 5))
        try FileManager.default.createDirectory(at: quiet.deletingLastPathComponent(), withIntermediateDirectories: true)
        let nothing = try #require(AVAudioPCMBuffer(pcmFormat: form, frameCapacity: n)); nothing.frameLength = n
        do { let w = try AVAudioFile(forWriting: quiet, settings: form.settings); try w.write(from: nothing) }
        f.scenes[0].spoken?.file = "quiet.caf"
        let u = try await save(f), under = try await loud(u, t.slots[0].voiceAt + 2, end - 1.5), after = try await loud(u, end + 4, end + 7)
        #expect(after > under * 1.6, "under the voice \(under), after it \(after)")
    }

    @Test func thePhonesVoiceReads() async throws {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("say.caf")
        let r = try await Speaker.speak("The shop smelled of solder and tea. He could fix anything.", voice: nil, pace: 1, pitch: 1, sayings: [], to: u)
        #expect(r.length > 2 && r.length < 9); #expect(r.timings.isEmpty || r.timings.count == 11) // no marks from the voice means the app estimates them; #expect(zip(r.timings, r.timings.dropFirst()).allSatisfy { $0.at <= $1.at })
    }

    @Test func manyScenesStillWork() async throws {
        var f = try example(); let one = f.scenes; f.scenes = (0..<48).map { i in var s = one[i % 12]; s.id = UUID(); s.words = ""; s.spoken = nil; s.length = 1.2; return s }; f.closing = nil
        let u = try await save(f); #expect(abs(try await AVURLAsset(url: u).load(.duration).seconds - Timing(f).length) < 0.3)
    }
}
