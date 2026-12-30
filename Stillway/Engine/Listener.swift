import AVFoundation
import Speech
import StillwayKit

/// Writes down what is said in a recording, on the phone.
enum Listener {
    enum Trouble: LocalizedError { case none, off
        var errorDescription: String? { switch self { case .none: "This iPhone couldn’t write down the words. You can type them yourself."; case .off: "Stillway can’t write down speech yet. Allow it in the iPhone’s Settings." } }
    }

    static func words(in url: URL) async throws -> [TimedWord] {
        if let w = try? await modern(url), !w.isEmpty { return w }
        return try await classic(url)
    }

    private static func modern(_ url: URL) async throws -> [TimedWord] {
        guard SpeechTranscriber.isAvailable, let locale = await SpeechTranscriber.supportedLocale(equivalentTo: .current) else { throw Trouble.none }
        let t = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
        if let r = try await AssetInventory.assetInstallationRequest(supporting: [t]) { try await r.downloadAndInstall() }
        let analyzer = SpeechAnalyzer(modules: [t])
        let file = try AVAudioFile(forReading: url)
        let collect = Task { () -> [TimedWord] in
            var out: [TimedWord] = []
            for try await r in t.results where r.isFinal {
                for run in r.text.runs {
                    guard let range = run.audioTimeRange else { continue }
                    let text = String(r.text[run.range].characters), parts = text.split(whereSeparator: \.isWhitespace).map(String.init)
                    guard !parts.isEmpty else { continue }
                    let each = range.duration.seconds / Double(parts.count)
                    for (i, p) in parts.enumerated() {
                        // A full stop on its own belongs to the word before.
                        if !p.contains(where: { $0.isLetter || $0.isNumber }), !out.isEmpty { out[out.count - 1].text += p; continue }
                        out.append(TimedWord(p, at: range.start.seconds + each * Double(i), length: each))
                    }
                }
            }
            return out
        }
        if let last = try await analyzer.analyzeSequence(from: file) { try await analyzer.finalizeAndFinish(through: last) } else { await analyzer.cancelAndFinishNow() }
        return try await collect.value
    }

    private static func classic(_ url: URL) async throws -> [TimedWord] {
        let ok = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) } }
        guard ok else { throw Trouble.off }
        guard let r = SFSpeechRecognizer(), r.isAvailable, r.supportsOnDeviceRecognition else { throw Trouble.none }
        let ask = SFSpeechURLRecognitionRequest(url: url)
        ask.requiresOnDeviceRecognition = true; ask.addsPunctuation = true; ask.shouldReportPartialResults = false
        let once = Once()
        return try await withCheckedThrowingContinuation { c in
            r.recognitionTask(with: ask) { result, error in
                if let result, result.isFinal { let w = result.bestTranscription.segments.map { TimedWord($0.substring, at: $0.timestamp, length: $0.duration) }; if once.first() { c.resume(returning: w) } }
                else if error != nil, once.first() { c.resume(throwing: Trouble.none) }
            }
        }
    }
}
final class Once: @unchecked Sendable { private let l = NSLock(); private var done = false; func first() -> Bool { l.withLock { defer { done = true }; return !done } } }

/// Records the person's voice.
@MainActor @Observable final class Recorder {
    enum State: Equatable { case ready, recording, paused, done, denied, trouble(String) }
    var state: State = Demo.denied ? .denied : .ready
    var length = 0.0
    var levels: [Float] = []
    private(set) var url: URL?
    @ObservationIgnored private var rec: AVAudioRecorder?
    @ObservationIgnored private var tick: Task<Void, Never>?
    /// For tests and pictures, where there is no microphone.
    static var pretend = false

    func start() async {
        if state == .paused { rec?.record(); state = .recording; watch(); return }
        if !Self.pretend { guard await AVAudioApplication.requestRecordPermission() else { state = .denied; return } }
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("recording-\(UUID().uuidString).m4a")
        do {
            let s = AVAudioSession.sharedInstance(); try s.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetoothHFP]); try s.setActive(true)
            let r = try AVAudioRecorder(url: u, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1, AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue])
            r.isMeteringEnabled = true
            guard r.record() else { throw NSError(domain: "r", code: 1) }
            rec = r; url = u; levels = []; length = 0; state = .recording; watch()
        } catch { state = .trouble("The microphone is busy. End any call, then try again.") }
    }
    func pause() { rec?.pause(); state = .paused; tick?.cancel() }
    func stop() {
        length = rec?.currentTime ?? length; rec?.stop(); tick?.cancel()
        state = length > 0.4 ? .done : .ready
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    }
    func forget() { rec?.stop(); tick?.cancel(); if let url { try? FileManager.default.removeItem(at: url) }; url = nil; rec = nil; levels = []; length = 0; state = .ready }
    private func watch() {
        tick?.cancel()
        tick = Task { [weak self] in
            while !Task.isCancelled, let self, let r = self.rec {
                r.updateMeters(); self.length = r.currentTime
                self.levels.append(max(0.02, min(1, pow(10, r.averagePower(forChannel: 0) / 28))))
                if self.levels.count > 400 { self.levels.removeFirst(100) }
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }
}
