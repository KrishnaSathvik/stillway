import AVFoundation
import StillwayKit
import SwiftUI

/// Plays a film and says where it is.
@MainActor @Observable final class Player {
    let av = AVPlayer()
    private(set) var playing = false
    private(set) var time = 0.0
    private(set) var length = 0.0
    private(set) var ready = false
    private(set) var trouble: String?
    private(set) var timing: Timing?
    @ObservationIgnored private var watch: Any?
    @ObservationIgnored private var ends: NSObjectProtocol?
    @ObservationIgnored private var shown: Film?
    @ObservationIgnored private var build: Task<Void, Never>?
    init() {
        av.actionAtItemEnd = .pause
        watch = av.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 20), queue: .main) { [weak self] t in MainActor.assumeIsolated { guard let self, self.ready, !self.scrubbing else { return }; self.time = min(t.seconds, self.length); self.playing = self.av.timeControlStatus != .paused } }
        ends = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] n in let o = n.object as AnyObject; let id = ObjectIdentifier(o); MainActor.assumeIsolated { guard let self, let i = self.av.currentItem, ObjectIdentifier(i) == id else { return }; self.playing = false; self.atEnd = true } }
    }
    @ObservationIgnored private var atEnd = false
    @ObservationIgnored private var scrubbing = false

    /// Shows a film. When only details changed, it stays at the same moment.
    func show(_ film: Film, shelf: Shelf, at: Double? = nil) {
        guard film != shown || at != nil else { return }
        let first = shown?.id != film.id
        shown = film; build?.cancel()
        let t = Timing(film); timing = t; length = t.length
        build = Task {
            if !first { try? await Task.sleep(for: .milliseconds(180)) }
            if Task.isCancelled { return }
            do {
                let r = try await FilmMaker.reel(film, shelf: shelf, short: 720)
                if Task.isCancelled { return }
                let was = playing, from = at ?? (first ? 0 : min(time, max(0, r.length - 0.1)))
                let i = r.item()
                av.replaceCurrentItem(with: i)
                await av.seek(to: FilmMaker.time(first && at == nil ? min(1.2, r.length / 4) : from), toleranceBefore: .zero, toleranceAfter: .zero)
                time = from; ready = true; trouble = nil; fresh = first && at == nil
                if was { av.play() }
            } catch { trouble = error.localizedDescription; ready = false }
        }
    }
    /// The first picture shown is a little way in, because films begin in the dark. Pressing play still starts at the beginning.
    @ObservationIgnored private var fresh = false

    func toggle() {
        if playing { av.pause(); playing = false; return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback); try? AVAudioSession.sharedInstance().setActive(true)
        if atEnd || time >= length - 0.1 || fresh { av.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero); time = 0 }
        atEnd = false; fresh = false; av.play(); playing = true
    }
    func pause() { av.pause(); playing = false }
    func seek(_ t: Double, done: Bool = true) {
        fresh = false; atEnd = false; time = min(max(0, t), length); scrubbing = !done
        av.seek(to: FilmMaker.time(min(time, max(0, length - 0.05))), toleranceBefore: done ? .zero : CMTime(value: 1, timescale: 10), toleranceAfter: done ? .zero : CMTime(value: 1, timescale: 10))
    }
    var scene: Scene.ID? { timing?.slot(at: time)?.id }
    func close() { pause(); build?.cancel(); av.replaceCurrentItem(with: nil); shown = nil; ready = false }
}

struct Picture2: UIViewRepresentable {
    let player: AVPlayer
    final class V: UIView { override static var layerClass: AnyClass { AVPlayerLayer.self }; var l: AVPlayerLayer { layer as! AVPlayerLayer } }
    func makeUIView(context: Context) -> V { let v = V(); v.l.player = player; v.l.videoGravity = .resizeAspect; v.backgroundColor = .clear; return v }
    func updateUIView(_ v: V, context: Context) { v.l.player = player }
}
