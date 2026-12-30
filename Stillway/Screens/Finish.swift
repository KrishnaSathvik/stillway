import Photos
import StillwayKit
import SwiftUI

/// From film to file: shape, quality, and where it goes.
struct SaveScreen: View {
    @Environment(Studio.self) private var studio
    let film: Film
    @State private var shape: Shape = .wide
    @State private var state: Stage2 = .ready
    @State private var progress = 0.0
    @State private var job: Task<Void, Never>?
    @State private var file: URL?
    @State private var share = false
    @State private var move = false
    @State private var place = "Photos"
    enum Stage2: Equatable { case ready, saving(Bool), saved, denied, trouble(String) }
    var shown: Film { var f = film; f.shape = shape; return f }
    var quality: FilmMaker.Quality { studio.prefs.quality }
    var size: String { let m = quality.perMinute * Timing(film).length / 60; return m < 10 ? "about \(max(1, Int(m))) MB" : "about \(Int(m / 5) * 5) MB" }

    var body: some View {
        Page("Save", back: { job?.cancel(); studio.path.removeLast() }) {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: head.0, two: head.1, size: .big).padding(.top, 8)
                picture.padding(.top, 22)
                if state == .denied { Denied("Stillway can’t add to your Photos.", "Allow it in the iPhone’s Settings. It only ever adds films. Or share the film, or save it to Files, below.").padding(.top, 20) }
                if case .trouble(let t) = state { Text(t).font(.body2).foregroundStyle(Color.quiet).padding(.top, 18) }
                if state == .saved { after.padding(.top, 14) } else if !saving { choose.padding(.top, 10) }
            }.sides()
        } foot: { foot }
        .onAppear { shape = film.shape; if Demo.saved { state = .saved }; if Demo.denied { state = .denied } }
        .onDisappear { job?.cancel(); UIApplication.shared.isIdleTimerDisabled = false }
        .sheet(isPresented: $share) { if let file { ShareSheet(items: [file]).presentationDetents([.medium, .large]) } }
        .fileMover(isPresented: $move, file: file) { if case .success = $0 { file = nil; place = "Files"; state = .saved } }
    }
    var saving: Bool { if case .saving = state { true } else { false } }
    var head: (String, String) {
        switch state {
        case .ready, .denied: ("Save your film.", "\(Say.length(Timing(film).length).capitalizedFirst), \(size).")
        case .saving: ("Saving.", "Keep Stillway open.")
        case .saved: ("Saved.", "It’s in your \(place).")
        case .trouble: ("That didn’t work.", "Your film is safe.")
        }
    }
    var picture: some View {
        Still(film: shown, at: film.coverAt ?? Timing(film).length * 0.66, most: 300).id(shape)
            .overlay {
                if saving { GeometryReader { g in ZStack(alignment: .leading) { Color.black.opacity(0.28); Rectangle().fill(.black.opacity(0.4)).frame(width: g.size.width * (1 - progress)).offset(x: g.size.width * progress); Rectangle().fill(Color.change).frame(width: 2).offset(x: g.size.width * progress) } }.clipShape(RoundedRectangle(cornerRadius: 8)).animation(.linear(duration: 0.2), value: progress) }
            }
    }
    var choose: some View {
        @Bindable var studio = studio
        return VStack(alignment: .leading, spacing: 0) {
            Section2("Shape").padding(.top, -10)
            HStack(spacing: 0) {
                ForEach(Shape.allCases) { s in Button { shape = s; UISelectionFeedbackGenerator().selectionChanged() } label: { VStack(spacing: 7) { ShapeMark(shape: s, on: shape == s).frame(width: 38, height: 38); Text(s.name).font(shape == s ? .smallStrong : .small).foregroundStyle(shape == s ? Color.ink : Color.quiet); Dot(.here, 5).opacity(shape == s ? 1 : 0) }.frame(maxWidth: .infinity).contentShape(Rectangle()) }.buttonStyle(Bare()).accessibilityLabel("\(s.name), for \(s.good)").accessibilityAddTraits(shape == s ? .isSelected : []).accessibilityIdentifier("save-\(s.rawValue)") }
            }.padding(.vertical, 8)
            Section2("Quality")
            Three(FilmMaker.Quality.allCases, name: \.name, on: $studio.prefs.quality).padding(.top, 4)
            Aside("\(quality.about)").padding(.top, 2)
            let n = Checker.look(film).count
            if n > 0 { Row("Quick check", Say.number(n, "thing") + " to look at") { studio.go(.check(film.id)) }.padding(.top, 14) }
        }
    }
    var after: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) { Dot(.done); Text("\(film.title), \(shape.name.lowercased())").font(.body2) }.padding(.bottom, 12)
            Row("Share it") { get { share = true } }
            Row("Make a shorter version") { studio.go(.cut(film.id, nil)) }
            Row("Cover and description") { studio.go(.post(film.id)) }
            Row("Save it in another shape") { state = .ready }
        }
    }
    @ViewBuilder var foot: some View {
        switch state {
        case .saving: Button("Stop") { job?.cancel(); state = .ready }.buttonStyle(Soft(wide: true)).accessibilityIdentifier("stop-saving")
        case .saved: Button("Done") { studio.path = [] }.buttonStyle(Lamp(wide: true)).accessibilityIdentifier("saved-done")
        default:
            VStack(spacing: 2) {
                if state == .denied { Button("Open the iPhone’s Settings") { Denied.settings() }.buttonStyle(Lamp(wide: true)) }
                else { Button("Save to Photos") { photos() }.buttonStyle(Lamp(wide: true)).accessibilityIdentifier("save-photos") }
                HStack(spacing: 30) { Button("Share") { get { share = true } }.accessibilityIdentifier("share"); Button("Save to Files") { get { move = true } } }.buttonStyle(Words(color: .quiet))
            }
        }
    }

    func write(_ then: @escaping (URL) async throws -> Void) {
        progress = 0; state = .saving(true); UIApplication.shared.isIdleTimerDisabled = true
        let f = shown, q = quality, shelf = studio.shelf
        job = Task {
            defer { UIApplication.shared.isIdleTimerDisabled = false }
            let safe = f.title.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: " ").trimmed
            let u = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe.isEmpty ? "Film" : String(safe.prefix(60))).mp4")
            do { try await FilmMaker.save(f, shelf: shelf, quality: q, to: u) { p in Task { @MainActor in if saving { progress = p } } }; file = u; try await then(u) }
            catch is CancellationError { state = .ready } catch { if !Task.isCancelled { state = .trouble(error.localizedDescription) } }
        }
    }
    func photos() {
        Task {
            let ok = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard ok == .authorized || ok == .limited, !Demo.denied else { state = .denied; return }
            write { u in try await PHPhotoLibrary.shared().performChanges { PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: u, options: nil) }; place = "Photos"; state = .saved; UINotificationFeedbackGenerator().notificationOccurred(.success) }
        }
    }
    func get(_ then: @escaping () -> Void) { if state == .saved, file != nil { then(); return }; write { _ in state = .ready; then() } }
}
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ v: UIActivityViewController, context: Context) {}
}

/// A shorter film from this one. The light shows which scenes come along.
struct CutScreen: View {
    @Environment(Studio.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var still
    let film: Film
    @State var length: Double
    @State private var shape: Shape = .tall
    @State private var grown: CGFloat = 0
    @State private var width: CGFloat = UIScreen.main.bounds.width
    var cut: Film { Shortener.cut(film, to: length, shape: shape) }
    var body: some View {
        let c = cut, kept = Set(c.scenes.map(\.id)), strip = Strip(timing: Timing(film), width: width - 40)
        Page("Shorter version") {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: "\(Say.count(c.scenes.count, "", "").trimmed) of \(Say.count(film.scenes.count, "scene").lowercasedFirst).", two: "\(Say.length(Timing(c).length).capitalizedFirst), \(shape.name.lowercased()).", size: .big).padding(.top, 8)
                ZStack(alignment: .topLeading) {
                    ForEach(Array(film.scenes.enumerated()), id: \.element.id) { i, s in SceneCard(scene: s, film: film, most: 300, corner: 4, plus: false).frame(width: strip.frames[i].width, height: 62).opacity(kept.contains(s.id) ? 1 : 0.25).offset(x: strip.frames[i].minX) }
                    Rays(from: CGPoint(x: (width - 40) / 2, y: 136), to: c.scenes.compactMap { strip.frame($0.id) }.map { CGPoint(x: $0.midX, y: 74) }, up: true, grown: grown, spread: 60)
                }.frame(height: 136, alignment: .top).padding(.top, 24)
                Still(film: c, at: Timing(c).length * 0.6, most: 250)
                Section2("How long"); Ruler(value: $length, range: 10...max(15, min(90, Timing(film).length - 2)), step: 1, ends: ("10 seconds", Say.length(max(15, min(90, Timing(film).length - 2)))), name: "Length", say: Say.length)
                Section2("Shape"); Three(Shape.allCases, name: \.name, on: $shape)
                Aside("Your long film stays as it is. Only whole scenes come along, so nobody is cut off in the middle of a sentence.").padding(.top, 12)
            }.sides()
        } foot: { Button("Make the shorter one") { var f = c; f.stage = .made; studio.flush(); let from = studio.shelf.folder(film.id), to = studio.shelf.folder(f.id); try? FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true); try? FileManager.default.copyItem(at: from, to: to); try? FileManager.default.removeItem(at: to.appendingPathComponent("versions.json")); studio.add(f); studio.path = [.film(f.id)] }.buttonStyle(Lamp(wide: true)).accessibilityIdentifier("make-short") }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onAppear { shape = film.shape == .tall ? .tall : .tall; length = min(length, max(12, Timing(film).length - 2)); withAnimation(still ? nil : .smooth(duration: 0.7)) { grown = 1 } }
    }
}

/// The picture people see first, and words to post it with.
struct PostScreen: View {
    @Environment(Studio.self) private var studio
    let film: Film
    @State private var at = 0.0
    @State private var title = ""
    @State private var text = ""
    @State private var writing = false
    @State private var saved = false
    var body: some View {
        Page("Cover and description") {
            VStack(alignment: .leading, spacing: 0) {
                Still(film: film, at: at).padding(.top, 6)
                Section2("Pick the moment")
                Ruler(value: $at, range: 0...max(1, Timing(film).length - 0.6), step: 0.2, ends: ("0:00", Say.clock(Timing(film).length)), name: "Moment", say: Say.clock) { let a = at; studio.change(film.id, "Change the cover") { $0.coverAt = a } }
                Button(saved ? "The cover is in your Photos" : "Save the cover as a photo") { cover() }.buttonStyle(Words()).disabled(saved)
                Section2("Title"); WriteBox(text: $title, hint: "Title", lines: 1...3)
                Section2("Description"); WriteBox(text: $text, hint: "A few sentences about the film", lines: 3...10, font: .body2)
                HStack(spacing: 22) {
                    Button("Copy both") { UIPasteboard.general.string = title.trimmed + "\n\n" + text.trimmed; studio.note = .init(text: "Copied.") }.buttonStyle(Words())
                    if Author.isHere { Button(writing ? "Writing…" : "Write it for me") { writing = true; Task { defer { writing = false }; if let p = try? await Author.post(film) { title = p.0; text = p.1 } } }.buttonStyle(Words(color: .quiet)).disabled(writing) }
                }.padding(.top, 6)
                if film.scenes.contains(where: \.hasWords) { Row("Share the captions as a text file") { let u = FileManager.default.temporaryDirectory.appendingPathComponent("Captions.srt"); try? CaptionMaker.file(for: film).write(to: u, atomically: true, encoding: .utf8); srt = u }.padding(.top, 14) }
            }.sides()
        }.onAppear { at = film.coverAt ?? Timing(film).length * 0.66; title = film.title; text = film.story }
        .sheet(item: $srt) { ShareSheet(items: [$0]).presentationDetents([.medium]) }
    }
    @State private var srt: URL?
    func cover() { Task { guard let i = try? await FilmMaker.still(film, shelf: studio.shelf, at: at, short: 1080), await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { studio.note = .init(text: "Stillway can’t add to your Photos. Allow it in the iPhone’s Settings."); return }; try? await PHPhotoLibrary.shared().performChanges { PHAssetCreationRequest.creationRequestForAsset(from: i) }; saved = true } }
}
extension URL: @retroactive Identifiable { public var id: String { absoluteString } }
