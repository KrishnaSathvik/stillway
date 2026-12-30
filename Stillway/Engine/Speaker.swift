import AVFoundation
import StillwayKit

/// The iPhone's own voices.
enum PhoneVoices {
    static let accents: [String: String] = ["en-US": "American", "en-GB": "British", "en-AU": "Australian", "en-IN": "Indian", "en-IE": "Irish", "en-ZA": "South African", "en-scotland": "Scottish", "en-GB-u-sd-gbsct": "Scottish"]
    /// Joke voices don't belong in someone's film.
    private static let odd: Set<String> = ["Albert", "Bad News", "Bahh", "Bells", "Boing", "Bubbles", "Cellos", "Good News", "Jester", "Organ", "Superstar", "Trinoids", "Whisper", "Wobble", "Zarvox", "Fred", "Junior", "Kathy", "Ralph", "Eddy", "Flo", "Grandma", "Grandpa", "Reed", "Rocko", "Sandy", "Shelley"]

    static func all(language: String = "en") -> [Asker.Voice] {
        AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(language) && !odd.contains($0.name.components(separatedBy: " (")[0]) && !$0.voiceTraits.contains(.isPersonalVoice) }.map(voice)
            .sorted { ($0.quality, $1.name) > ($1.quality, $0.name) }
    }
    static func voice(_ v: AVSpeechSynthesisVoice) -> Asker.Voice {
        Asker.Voice(id: v.identifier, name: v.name.components(separatedBy: " (")[0], accent: accents[v.language] ?? Locale(identifier: "en_US").localizedString(forIdentifier: v.language) ?? v.language, woman: v.gender == .female ? true : v.gender == .male ? false : nil, quality: v.quality.rawValue)
    }
    /// The best voice for these words, in their language.
    static func best(for words: String) -> AVSpeechSynthesisVoice? {
        let lang = AVSpeechSynthesisVoice.currentLanguageCode()
        let hint = NLLanguageHint.of(words) ?? String(lang.prefix(2))
        let fit = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(hint) && !odd.contains($0.name.components(separatedBy: " (")[0]) && !$0.voiceTraits.contains(.isPersonalVoice) }
        return fit.max { a, b in (a.quality.rawValue, a.language == lang ? 1 : 0, a.name == "Samantha" ? 1 : 0) < (b.quality.rawValue, b.language == lang ? 1 : 0, b.name == "Samantha" ? 1 : 0) } ?? AVSpeechSynthesisVoice(language: lang)
    }
    static func name(_ id: String?) -> String { id.flatMap { AVSpeechSynthesisVoice(identifier: $0) }.map { voice($0).name } ?? "The iPhone’s best voice" }
}

/// Turns words into a sound file and says when each word is spoken.
final class Speaker: NSObject, @unchecked Sendable {
    enum Trouble: LocalizedError { case silent; var errorDescription: String? { "The iPhone’s voice couldn’t read this. Pick another voice, or record it yourself." } }

    /// Everything that changes how a scene sounds. When this is the same, nothing has to be made again.
    static func key(_ words: String, _ n: Narrator, _ sayings: [Saying]) -> String {
        "\(n.kind)|\(n.pace)|\(n.pitch)|\(sayings.filter { words.localizedCaseInsensitiveContains($0.word) }.map { $0.word + "=" + $0.sound })|\(words)"
    }
    static func said(_ words: String, _ sayings: [Saying]) -> String {
        sayings.filter { !$0.word.trimmed.isEmpty && !$0.sound.trimmed.isEmpty }.reduce(words) { $0.replacingOccurrences(of: "\\b\(NSRegularExpression.escapedPattern(for: $1.word.trimmed))\\b", with: NSRegularExpression.escapedTemplate(for: $1.sound.trimmed), options: [.regularExpression, .caseInsensitive]) }
    }

    static func speak(_ words: String, voice id: String?, pace: Double, pitch: Double, sayings: [Saying], to url: URL) async throws -> (length: Double, timings: [TimedWord]) {
        try await One(words, id, pace, pitch, sayings, url).run()
    }

    /// One reading. Kept alive until the last sound has arrived.
    private final class One: @unchecked Sendable {
        let talk = AVSpeechSynthesizer(), words: String, said: String, url: URL, say: AVSpeechUtterance
        let lock = NSLock()
        var file: AVAudioFile?, frames: Int64 = 0, rate = 22050.0, bytes = 2, marks: [(NSRange, Int)] = [], answer: CheckedContinuation<Void, Error>?
        init(_ words: String, _ id: String?, _ pace: Double, _ pitch: Double, _ sayings: [Saying], _ url: URL) {
            self.words = words; self.url = url; said = Speaker.said(words, sayings)
            say = AVSpeechUtterance(string: said)
            say.voice = id.flatMap { AVSpeechSynthesisVoice(identifier: $0) } ?? PhoneVoices.best(for: words)
            say.rate = min(AVSpeechUtteranceMaximumSpeechRate, max(AVSpeechUtteranceMinimumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * Float(0.94 + (pace - 1) * 0.55)))
            say.pitchMultiplier = Float(min(2, max(0.5, pitch)))
        }
        func finish(_ e: Error?) { let a = lock.withLock { let a = answer; answer = nil; return a }; if let e { a?.resume(throwing: e) } else { a?.resume() } }

        func run() async throws -> (length: Double, timings: [TimedWord]) {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: url)
            let limit = Task { try await Task.sleep(for: .seconds(25)); self.finish(Trouble.silent) }
            defer { limit.cancel() }
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                lock.withLock { answer = c }
                DispatchQueue.main.async { [self] in
                    talk.write(say, toBufferCallback: { [self] b in
                        guard let p = b as? AVAudioPCMBuffer else { return }
                        if p.frameLength == 0 { finish(frames > 0 ? nil : Trouble.silent); return }
                        do {
                            if file == nil {
                                rate = p.format.sampleRate; bytes = Int(p.format.streamDescription.pointee.mBytesPerFrame)
                                file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: p.format.channelCount, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false], commonFormat: p.format.commonFormat, interleaved: p.format.isInterleaved)
                            }
                            try file?.write(from: p); frames += Int64(p.frameLength)
                        } catch { finish(Trouble.silent) }
                    }, toMarkerCallback: { [self] m in for x in m where x.mark == .word { marks.append((x.textRange, Int(x.byteSampleOffset))) } })
                }
            }
            file = nil // Closes it, so that others can read it.
            let whole = Double(frames) / rate
            guard whole > 0.05 else { throw Trouble.silent }
            return (whole, timings(whole))
        }

        /// The voice's own word marks, when they make sense. Otherwise the estimate from the length of the words does.
        func timings(_ whole: Double) -> [TimedWord] {
            let shown = words.split(whereSeparator: \.isWhitespace).map(String.init), spoken = said.split(whereSeparator: \.isWhitespace)
            guard shown.count == spoken.count else { return [] }
            let starts = spoken.map { said.distance16(to: $0.startIndex) }
            var at = [Double?](repeating: nil, count: starts.count)
            for (r, b) in marks {
                guard let i = starts.lastIndex(where: { $0 <= r.location }), at[i] == nil else { continue }
                at[i] = Double(b) / Double(max(bytes, 1)) / rate
            }
            var out: [TimedWord] = [], last = -0.001
            for (i, w) in shown.enumerated() {
                guard let t = at[i], t > last, t < whole else { return [] }
                out.append(TimedWord(w, at: t, length: 0)); last = t
            }
            for i in out.indices { out[i].length = max(0.05, (i + 1 < out.count ? out[i + 1].at : whole) - out[i].at) }
            return out
        }
    }
}
extension String { func distance16(to i: Index) -> Int { utf16.distance(from: utf16.startIndex, to: i.samePosition(in: utf16) ?? utf16.startIndex) } }

import NaturalLanguage
enum NLLanguageHint {
    /// The language, when it's clear enough and the text long enough to tell.
    static func of(_ t: String) -> String? {
        guard t.count > 24 else { return nil }
        let r = NLLanguageRecognizer(); r.processString(t)
        guard let l = r.dominantLanguage, (r.languageHypotheses(withMaximum: 1)[l] ?? 0) > 0.8 else { return nil }
        return l.rawValue
    }
}

enum Hearing {
    /// Loudness every 20 milliseconds, from 0 to 1.
    static func levels(_ url: URL, from: Double = 0, length: Double? = nil, step: Double = 0.02) -> [Float] {
        guard let f = try? AVAudioFile(forReading: url) else { return [] }
        let rate = f.processingFormat.sampleRate, n = AVAudioFrameCount(rate * step)
        guard let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: n * 64) else { return [] }
        f.framePosition = min(f.length, AVAudioFramePosition(from * rate))
        var left = Int64((length ?? .greatestFiniteMagnitude) < 1e6 ? length! * rate : Double(f.length)), out: [Float] = []
        while left > 0, f.framePosition < f.length {
            guard (try? f.read(into: b, frameCount: AVAudioFrameCount(min(Int64(n * 64), left)))) != nil, b.frameLength > 0, let d = b.floatChannelData?[0] else { break }
            var i = 0
            while i < Int(b.frameLength) { let e = min(i + Int(n), Int(b.frameLength)); var s: Float = 0; for k in i..<e { s += d[k] * d[k] }; out.append((s / Float(e - i)).squareRoot()); i = e }
            left -= Int64(b.frameLength)
        }
        return out
    }

    /// The silent stretches inside a voice.
    static func quiet(_ s: Spoken, url: URL) -> [Spoken.Piece] {
        var all: [Float] = []
        for p in s.pieces { all += levels(url, from: p.start, length: p.length) }
        guard let loud = all.sorted().dropLast(all.count / 20).last, loud > 0 else { return [] }
        let line = max(0.004, loud * 0.07)
        var out: [Spoken.Piece] = [], from: Int?
        for (i, l) in (all + [1]).enumerated() {
            if l < line { from = from ?? i } else if let f = from { if i - f >= 14 { out.append(.init(Double(f) * 0.02, Double(i - f) * 0.02)) }; from = nil }
        }
        return out
    }

    /// Bars for drawing a recording.
    static func bars(_ url: URL, count: Int) async -> [Float] {
        await Task.detached {
            let l = levels(url, step: 0.03); guard !l.isEmpty else { return [] }
            let top = max(l.max() ?? 1, 0.02)
            return (0..<count).map { i in let a = i * l.count / count, b = max(a + 1, (i + 1) * l.count / count); return min(1, (l[a..<min(b, l.count)].max() ?? 0) / top) }
        }.value
    }
}
