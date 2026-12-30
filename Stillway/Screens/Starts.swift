import AVFoundation
import PhotosUI
import StillwayKit
import SwiftUI
import UniformTypeIdentifiers

/// Someone has a script: paste it, type it or open it. Not a word is changed.
struct ScriptStart: View {
    @Environment(Studio.self) private var studio
    @State private var text = ""
    @State private var files = false
    @State private var trouble = false
    @FocusState private var typing: Bool
    var plan: Film { PlanMaker.film(script: text, wish: .init(shape: studio.prefs.shape)) }
    var body: some View {
        Page("From a script") {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: "Put your script here.", two: "Every word stays yours.", size: .big).padding(.top, 8)
                WriteBox(text: $text, hint: "My grandfather opened the shop at six every morning…", lines: 8...18, font: .body2).focused($typing).padding(.top, 20).accessibilityIdentifier("script")
                HStack(spacing: 22) {
                    PasteButton(payloadType: String.self) { s in if let x = s.first { text = x } }.labelStyle(.titleOnly).buttonBorderShape(.capsule).tint(.ink)
                    Button("Open a file") { files = true }.buttonStyle(Words(color: .quiet)).accessibilityIdentifier("open-file")
                    Spacer()
                    if !text.isEmpty { Button("Clear") { text = "" }.buttonStyle(Words(color: .quiet)) }
                }.padding(.top, 10)
                if !text.trimmed.isEmpty { let f = plan; Aside("\(Say.count(f.scenes.count, "scene")), \(Say.length(Timing(f).length)) when read aloud. Lines in [brackets] describe pictures and aren’t read.").padding(.top, 12) }
            }.sides()
        } foot: { Button("See the plan") { typing = false; let f = plan; studio.add(f); studio.path = [.plan(f.id)] }.buttonStyle(Lamp(wide: true)).disabled(text.trimmed.count < 3).accessibilityIdentifier("see-plan") }
        .fileImporter(isPresented: $files, allowedContentTypes: [.plainText, .rtf, .pdf, .init(filenameExtension: "docx") ?? .data, .init(filenameExtension: "md") ?? .plainText]) { r in if case .success(let u) = r { if let t = TextIn.read(u) { text = t } else { trouble = true } } }
        .alert("That file couldn’t be read.", isPresented: $trouble) { Button("OK") {} } message: { Text("Text, PDF and Word files work. You can also copy the words and paste them here.") }
    }
}
import PDFKit
enum TextIn {
    static func read(_ u: URL) -> String? {
        let open = u.startAccessingSecurityScopedResource(); defer { if open { u.stopAccessingSecurityScopedResource() } }
        let t: String?
        switch u.pathExtension.lowercased() {
        case "pdf": t = PDFDocument(url: u)?.string
        case "docx": t = (try? Data(contentsOf: u)).flatMap(Word.text)
        case "rtf": t = (try? Data(contentsOf: u)).flatMap { try? NSAttributedString(data: $0, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil).string }
        default: t = try? String(contentsOf: u, encoding: .utf8)
        }
        return t.flatMap { $0.trimmed.isEmpty ? nil : String($0.trimmed.prefix(60000)) }
    }
}
import Compression
/// Just enough of a Word file to get its words: a zip with one page of text in it.
enum Word {
    static func text(_ d: Data) -> String? {
        let b = [UInt8](d)
        func n(_ i: Int, _ c: Int) -> Int { i + c <= b.count ? (0..<c).reduce(0) { $0 | Int(b[i + $1]) << (8 * $1) } : 0 }
        guard b.count > 22, let end = stride(from: b.count - 22, through: max(0, b.count - 66000), by: -1).first(where: { n($0, 4) == 0x06054b50 }) else { return nil }
        var at = n(end + 16, 4)
        for _ in 0..<n(end + 10, 2) {
            guard at + 46 <= b.count, n(at, 4) == 0x02014b50 else { return nil }
            let size = n(at + 20, 4), full = n(at + 24, 4), nl = n(at + 28, 2), name = String(decoding: b[(at + 46)..<min(b.count, at + 46 + nl)], as: UTF8.self)
            if name == "word/document.xml" {
                let h = n(at + 42, 4), s = h + 30 + n(h + 26, 2) + n(h + 28, 2)
                guard s + size <= b.count, full > 0, full < 40_000_000 else { return nil }
                var out = [UInt8](repeating: 0, count: full)
                if n(at + 10, 2) == 0 { out = Array(b[s..<(s + size)]) } else { let got = b[s..<(s + size)].withUnsafeBufferPointer { compression_decode_buffer(&out, full, $0.baseAddress!, size, nil, COMPRESSION_ZLIB) }; guard got > 0 else { return nil } }
                return String(decoding: out, as: UTF8.self).replacingOccurrences(of: "</w:p>", with: "\n").replacingOccurrences(of: "<w:br[^>]*>", with: "\n", options: .regularExpression).replacingOccurrences(of: "<w:tab[^>]*>", with: " ", options: .regularExpression).replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                    .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&apos;", with: "'")
            }
            at += 46 + nl + n(at + 30, 2) + n(at + 32, 2)
        }
        return nil
    }
}

/// Photos or clips first. The phone's own picker, so no permission is needed.
struct PicturesStart: View {
    @Environment(Studio.self) private var studio
    let clips: Bool
    @State private var picking = false
    @State private var items: [PhotosPickerItem] = []
    @State private var bringing: (Int, Int)?
    @State private var none = false
    @State private var files = false
    var body: some View {
        Page(clips ? "From clips" : "From photos") {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: clips ? "Pick your clips." : "Pick your photos.", two: clips ? "Stillway finds the best part of each." : "The order you tap is the order they play.", size: .big).padding(.top, 8)
                Aside(clips ? "Long clips are cut to their liveliest moment. You can choose another part later, and nothing changes in your Photos." : "From 3 to about 60 works well. You only share the ones you pick. The rest of your library stays closed to Stillway.").padding(.top, 14)
            }.sides()
        } foot: {
            VStack(spacing: 0) {
                Button { picking = true } label: { fan }.buttonStyle(Bare()).accessibilityHidden(true).disabled(bringing != nil)
                if let b = bringing { Button {} label: { HStack(spacing: 10) { ProgressView().tint(.quiet); Text("\(b.0) of \(b.1)") } }.buttonStyle(Lamp(wide: true)).disabled(true) }
                else { Button(clips ? "Choose clips" : "Choose photos") { picking = true }.buttonStyle(Lamp(wide: true)).accessibilityIdentifier("choose") }
                Button("From Files instead") { files = true }.buttonStyle(Words(color: .quiet)).disabled(bringing != nil).padding(.top, 2)
            }
        }
        .photosPicker(isPresented: $picking, selection: $items, maxSelectionCount: clips ? 30 : 100, selectionBehavior: .ordered, matching: clips ? .videos : .any(of: [.images, .videos]))
        .onChange(of: items) { if !$1.isEmpty { let l = $1; items = []; make(l.count) { f, step in await PhotosIn.bring(l, into: f, shelf: studio.shelf, each: step).got } } }
        .fileImporter(isPresented: $files, allowedContentTypes: clips ? [.movie] : [.image, .movie], allowsMultipleSelection: true) { r in
            if case .success(let u) = r, !u.isEmpty { make(u.count) { f, step in var out: [PlanMaker.Brought] = []; for (i, x) in u.enumerated() { if let b = await PhotosIn.file(x, into: f, shelf: studio.shelf) { out.append(b) }; step(i + 1) }; return out } }
        }
        .alert("None of those could be read.", isPresented: $none) { Button("OK") {} } message: { Text("They may still be in iCloud. Open them in Photos first, then try again.") }
    }
    /// Three empty frames above the lamp: where the pictures will go.
    var fan: some View {
        GeometryReader { g in
            let w = g.size.width, xs = [w * 0.15, w * 0.5, w * 0.85], hs: [CGFloat] = [140, 176, 140]
            ZStack(alignment: .topLeading) {
                Rays(from: CGPoint(x: w / 2, y: 252), to: xs.map { CGPoint(x: $0, y: 188) }, up: true, spread: 70)
                ForEach(0..<3, id: \.self) { i in RoundedRectangle(cornerRadius: 6).strokeBorder(Color.line, lineWidth: 1).frame(width: w * 0.3, height: hs[i]).overlay { Icon(clips ? "play" : "plus", 18, .light).foregroundStyle(Color.quiet) }.offset(x: xs[i] - w * 0.15, y: 176 - hs[i]) }
            }
        }.frame(height: 252)
    }
    func make(_ n: Int, _ get: @escaping (Film.ID, @escaping @MainActor (Int) -> Void) async -> [PlanMaker.Brought]) {
        bringing = (0, n); let id = UUID()
        Task {
            var got = await get(id) { bringing = ($0, n) }
            guard !got.isEmpty else { bringing = nil; none = true; try? studio.shelf.delete(id); return }
            var f = PlanMaker.film(pictures: got, wish: .init(shape: studio.prefs.shape), origin: clips ? .clips : .photos)
            f.id = id; got = []
            for i in f.scenes.indices { if let p = f.scenes[i].picture, p.kind == .clip, let l = p.clipLength, let u = Files(shelf: studio.shelf, film: id).url(p.file) { let want = min(l, 6); f.scenes[i].clipStart = await PhotosIn.bestMoment(u, length: l, want: want); f.scenes[i].length = want; f.scenes[i].keepsClipSound = true } }
            if clips { f.music?.volume = 0.35 }
            studio.add(f); bringing = nil; studio.path = [.plan(id)]
        }
    }
}

/// Talk, and the film is built around it.
struct VoiceStart: View {
    @Environment(Studio.self) private var studio
    @State private var rec = Recorder()
    @State private var files = false
    @State private var working: String?
    @State private var trouble: String?
    var body: some View {
        Page("From your voice", back: { rec.forget(); studio.path.removeLast() }) {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: head.0, two: head.1, size: .big).padding(.top, 8)
                if rec.state != .denied { RecordFace(rec: rec).padding(.top, 40) }
                if rec.state == .denied { Denied(what: "the microphone", why: "Without it Stillway can’t hear you. You can still open a recording you already have.").padding(.top, 20) }
                if case .trouble(let t) = rec.state { Aside(t).padding(.top, 20) }
            }.sides()
        } foot: {
            if let working { Button {} label: { HStack(spacing: 10) { ProgressView().tint(.quiet); Text(working) } }.buttonStyle(Lamp(wide: true)).disabled(true) }
            else {
                VStack(spacing: 2) {
                    RecordFoot(rec: rec, use: "Use this") { if let u = rec.url { build(u) } }
                    if rec.state == .ready || rec.state == .denied { Button("Open a recording") { files = true }.buttonStyle(Words(color: .quiet)).accessibilityIdentifier("open-recording") }
                }
            }
        }
        .fileImporter(isPresented: $files, allowedContentTypes: [.audio, .movie]) { r in if case .success(let u) = r { Task { if let c = await Sounds.audio(from: u) { build(c) } else { trouble = "That file has no sound Stillway can read." } } } }
        .alert(trouble ?? "", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) { Button("OK") {} }
    }
    var head: (String, String) { switch rec.state { case .recording: ("Listening.", "Take your time."); case .paused: ("Paused.", "Go on when you’re ready."); case .done: ("\(Say.length(rec.length).capitalizedFirst).", "Listen, or start over."); default: ("Tell it out loud.", "Your voice becomes the film.") } }
    func build(_ u: URL) {
        working = "Writing down your words"
        Task {
            let id = UUID(), n = "recording.\(u.pathExtension)", to = studio.shelf.file(n, in: id)
            try? FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard (try? FileManager.default.copyItem(at: u, to: to)) != nil, let l = try? await AVURLAsset(url: to).load(.duration).seconds, l > 0.5 else { working = nil; trouble = "That recording couldn’t be opened."; return }
            let words = (try? await Listener.words(in: to)) ?? []
            var f = PlanMaker.film(voice: n, length: l, words: words, wish: .init(shape: studio.prefs.shape)); f.id = id
            studio.add(f); working = nil; rec.forget(); studio.path = [.plan(id)]
            if words.isEmpty { studio.note = .init(text: "The words couldn’t be written down. Your recording is safe, and you can type captions yourself.") }
        }
    }
}
enum Sounds {
    /// The sound of a clip, or a copy of a sound file.
    static func audio(from u: URL) async -> URL? {
        let open = u.startAccessingSecurityScopedResource(); defer { if open { u.stopAccessingSecurityScopedResource() } }
        let a = AVURLAsset(url: u); guard let t = try? await a.loadTracks(withMediaType: .audio), !t.isEmpty else { return nil }
        let to = FileManager.default.temporaryDirectory.appendingPathComponent("voice-\(UUID().uuidString).m4a")
        guard let s = AVAssetExportSession(asset: a, presetName: AVAssetExportPresetAppleM4A) else { return nil }
        let b = UncheckedBox(s); do { try await b.value.export(to: to, as: .m4a); return to } catch { return nil }
    }
}
/// The voice as fine lines.
struct RecordFace: View {
    let rec: Recorder
    var body: some View {
        VStack(spacing: 18) {
            Canvas { c, s in
                let n = Int(s.width / 5), l = Array(rec.levels.suffix(n)), pad = n - l.count
                for i in 0..<n {
                    let v = i < pad ? 0.02 : CGFloat(l[i - pad]), h = max(3, v * s.height)
                    c.fill(Path(roundedRect: CGRect(x: CGFloat(i) * 5, y: (s.height - h) / 2, width: 2, height: h), cornerRadius: 1), with: .color(i < pad ? .line : rec.state == .recording && i > n - 3 ? .change : .ink))
                }
            }.frame(height: 130).accessibilityHidden(true)
            Text(Say.clock(rec.length)).font(.title).monospacedDigit().foregroundStyle(rec.length > 0 ? Color.ink : Color.faint)
        }
    }
}
struct RecordFoot: View {
    let rec: Recorder; let use: String; let done: () -> Void
    @State private var play: AVAudioPlayer?
    var body: some View {
        switch rec.state {
        case .recording: HStack(spacing: 10) { Button("Pause") { rec.pause() }.buttonStyle(Soft()); Button("Stop") { rec.stop() }.buttonStyle(Lamp(wide: true)).accessibilityIdentifier("stop") }
        case .paused: HStack(spacing: 10) { Button("Stop") { rec.stop() }.buttonStyle(Soft()); Button("Go on") { Task { await rec.start() } }.buttonStyle(Lamp(wide: true)) }
        case .done: HStack(spacing: 10) { Button("Again") { play?.stop(); rec.forget() }.buttonStyle(Soft()); Button("Listen") { if let u = rec.url { play = try? AVAudioPlayer(contentsOf: u); play?.play() } }.buttonStyle(Soft()); Button(use) { play?.stop(); done() }.buttonStyle(Lamp(wide: true)).accessibilityIdentifier("use") }
        case .denied: Button("Open the iPhone’s Settings") { Denied.settings() }.buttonStyle(Lamp(wide: true))
        default: Button { Task { await rec.start() } } label: { HStack(spacing: 10) { Dot(.change, 9); Text("Record") } }.buttonStyle(Lamp(wide: true)).accessibilityIdentifier("record")
        }
    }
}
/// The person said no, and that's fine. Says what still works and where to change it.
struct Denied: View {
    let what: String, why: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Stillway may not use \(what).").titled()
            Text(why).font(.body2).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
        }
    }
    static func settings() { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
}

struct Ideas: View {
    @Environment(Studio.self) private var studio
    var body: some View {
        Page("Ideas") {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: "Start with one of these.", two: "Then make it yours.", size: .big).padding(.top, 8).padding(.bottom, 14)
                ForEach(Starters.all) { s in
                    Button { let f = PlanMaker.film(idea: s.line, wish: .init(length: s.length, shape: s.shape)); studio.add(f); studio.path = [.plan(f.id)] } label: {
                        HStack(spacing: 18) {
                            // A film that doesn't exist yet, in the shape it will have.
                            Glow().aspectRatio(s.shape.ratio, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 5)).frame(width: 68, height: 68)
                            VStack(alignment: .leading, spacing: 5) { Text(s.line).font(.lead).tracking(-0.35).foregroundStyle(Color.ink).multilineTextAlignment(.leading); Text("\(s.name), \(Say.length(s.length))").font(.small).foregroundStyle(Color.quiet) }
                            Spacer(minLength: 0)
                        }.padding(.vertical, 13).hair().contentShape(Rectangle())
                    }.buttonStyle(Bare()).accessibilityIdentifier("idea-\(s.name)")
                }
            }.sides()
        }
    }
}
