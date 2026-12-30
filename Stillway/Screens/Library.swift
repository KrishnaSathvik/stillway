import PhotosUI
import StillwayKit
import SwiftUI

// MARK: Films

struct AllFilms: View {
    @Environment(Studio.self) private var studio
    @State private var show: Show = .all
    @State private var naming = false
    enum Show: String, CaseIterable, Identifiable { case all = "All", going = "Not finished", ready = "Ready", starred = "Starred"; var id: Self { self } }
    var films: [Film] { studio.live.filter { switch show { case .all: true; case .going: $0.stage == .plan; case .ready: $0.stage == .made; case .starred: $0.starred } } }
    var body: some View {
        Page("All films") {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: Say.count(studio.live.count, "film") + ".", two: "The newest first.", size: .big).padding(.top, 8)
                ScrollView(.horizontal) {
                    HStack(spacing: 22) { ForEach(Show.allCases) { s in Button { show = s } label: { VStack(spacing: 5) { Text(s.rawValue).font(show == s ? .strong : .body2).foregroundStyle(show == s ? Color.ink : Color.quiet); Dot(.here, 5).opacity(show == s ? 1 : 0) }.frame(minHeight: 48) }.buttonStyle(Bare()).accessibilityAddTraits(show == s ? .isSelected : []) } }
                }.scrollIndicators(.hidden).padding(.top, 10)
                if films.isEmpty { Nothing(one: show == .starred ? "No stars yet." : "Nothing here.", two: show == .starred ? "Hold a film to star it." : show == .going ? "Every film is finished." : "Films you’ve made show up here.") }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())], alignment: .leading, spacing: 24) { ForEach(films) { FilmTile(film: $0) } }.padding(.top, 8)
                if show == .all {
                    Section2("Series").padding(.top, 10)
                    ForEach(studio.series) { s in Row(s.name, Say.count(studio.live.filter { $0.series == s.id }.count, "film")) { studio.go(.series(s.id)) } }
                    Row("Start a series") { naming = true }.accessibilityIdentifier("new-series")
                    if !studio.trashed.isEmpty { Row("Trash", Say.count(studio.trashed.count, "film")) { studio.go(.trash) }.padding(.top, 26).accessibilityIdentifier("trash") }
                }
            }.sides()
        }.sheet(isPresented: $naming) { NameSheet(title: "What’s the series called?", text: "", hint: "Amma’s recipes") { let s = Series(name: $0); studio.series.append(s); studio.go(.series(s.id)) } }
    }
}

/// A film in a list: its picture, its name and what state it's in. Hold it for more.
struct FilmTile: View {
    @Environment(Studio.self) private var studio
    let film: Film
    @State private var naming = false
    var body: some View {
        Button { studio.go(film.stage == .made ? .film(film.id) : .plan(film.id)) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Cover(film: film).aspectRatio(1.18, contentMode: .fit).overlay(alignment: .topTrailing) { if film.starred { Icon("star.fill", 12).foregroundStyle(.white).shadow(radius: 3).padding(9) } }
                VStack(alignment: .leading, spacing: 2) {
                    Text(film.title).font(.smallStrong).foregroundStyle(Color.ink).lineLimit(1)
                    HStack(spacing: 6) { Dot(film.stage == .made ? .done : .change, 5); Text("\(film.isExample ? "Example" : film.stage == .made ? "Ready" : "Not finished"), \(Say.clock(Timing(film).length))").font(.tiny).monospacedDigit().foregroundStyle(Color.quiet).lineLimit(1) }
                }
            }.contentShape(Rectangle())
        }.buttonStyle(Bare()).accessibilityElement(children: .ignore).accessibilityLabel("\(film.title). \(Caption.state(film))").accessibilityAddTraits(.isButton)
        .contextMenu {
            Button(film.starred ? "Take the star off" : "Star") { var f = film; f.starred.toggle(); studio.put(f) }
            Button("Rename") { naming = true }
            Button("Make a copy") { if studio.copy(film.id) != nil { studio.note = .init(text: "Copied.") } }
            if !studio.series.isEmpty { Menu("Put in a series") { ForEach(studio.series) { s in Button(s.name) { var f = film; f.series = film.series == s.id ? nil : s.id; f.episode = (studio.films.filter { $0.series == s.id }.compactMap(\.episode).max() ?? 0) + 1; studio.put(f) } }; if film.series != nil { Button("Take it out") { var f = film; f.series = nil; f.episode = nil; studio.put(f) } } } }
            Button("Move to trash", role: .destructive) { studio.trash(film.id) }
        }
        .sheet(isPresented: $naming) { NameSheet(title: "What’s it called?", text: film.title) { n in studio.change(film.id, "Rename the film") { $0.title = n } } }
    }
}

/// Films that belong together. The next one starts with the same voice, music and look.
struct SeriesScreen: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State private var next = false
    @State private var naming = false
    @State private var asking = false
    var s: Series? { studio.series.first { $0.id == id } }
    var films: [Film] { studio.live.filter { $0.series == id }.sorted { ($0.episode ?? 0, $0.created) < ($1.episode ?? 0, $1.created) } }
    var body: some View {
        if let s {
            Page(s.name) {
                VStack(alignment: .leading, spacing: 0) {
                    Headline(one: s.name + ".", two: films.isEmpty ? "No films yet." : Say.count(films.count, "film") + " so far.", size: .big).padding(.top, 8)
                    if !s.about.isEmpty { Text(s.about).font(.body2).foregroundStyle(Color.quiet).padding(.top, 10) }
                    VStack(spacing: 0) { ForEach(films) { f in
                        Button { studio.go(f.stage == .made ? .film(f.id) : .plan(f.id)) } label: {
                            HStack(spacing: 16) { Cover(film: f, corner: 5).frame(width: 104, height: 66); VStack(alignment: .leading, spacing: 2) { if let e = f.episode { Text("Part \(e)").font(.tiny).foregroundStyle(Color.quiet) }; Text(f.title).font(.strong).lineLimit(2).multilineTextAlignment(.leading); HStack(spacing: 6) { Dot(f.stage == .made ? .done : .change, 5); Text(f.stage == .made ? Say.length(Timing(f).length) : "Not finished").font(.small).foregroundStyle(Color.quiet) } }; Spacer() }.foregroundStyle(Color.ink).padding(.vertical, 13).hair().contentShape(Rectangle())
                        }.buttonStyle(Bare())
                    } }.padding(.top, 12)
                    if films.isEmpty { Aside("Put films in this series by holding them in All films, or start the first one here.").padding(.top, 4) }
                }.sides()
            } trail: {
                Menu { Button("Name and description") { naming = true }; Button("Delete the series", role: .destructive) { asking = true } } label: { Icon("ellipsis", 18).frame(width: 44, height: 44) }.accessibilityLabel("More")
            } foot: { Button(films.isEmpty ? "Make the first one" : "Make the next one") { next = true }.buttonStyle(Lamp(wide: true)).accessibilityIdentifier("next-episode") }
            .sheet(isPresented: $next) { NextSheet(series: s, last: films.last) }
            .sheet(isPresented: $naming) { AboutSheet(title: "The series", name: s.name, about: s.about, hint: "What stays the same each time?") { n, a in if let i = studio.series.firstIndex(where: { $0.id == id }) { studio.series[i].name = n; studio.series[i].about = a } } }
            .confirmationDialog("Delete “\(s.name)”? Its films stay.", isPresented: $asking, titleVisibility: .visible) { Button("Delete the series", role: .destructive) { for f in studio.films where f.series == id { var g = f; g.series = nil; g.episode = nil; studio.put(g) }; dismiss(); studio.series.removeAll { $0.id == id } } }
        } else { Gone() }
    }
}
struct NextSheet: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let series: Series, last: Film?
    @State private var text = ""
    @State private var writing = false
    var body: some View {
        Sheet("What happens in this one?", last == nil ? nil : "It gets the same voice, music, colors and shape.") {
            WriteBox(text: $text, hint: "Amma makes her mango pickle", lines: 2...5).accessibilityIdentifier("next-idea")
            Button(writing ? "Writing the plan" : "See the plan") { go() }.buttonStyle(Lamp(wide: true)).disabled(text.trimmed.isEmpty || writing).padding(.top, 18).accessibilityIdentifier("next-plan")
        }
    }
    func go() {
        writing = true
        let idea = text.trimmed + (series.about.isEmpty ? "" : " (\(series.about))"), wish = PlanMaker.Wish(length: last.map { Timing($0).length.rounded() } ?? 60, shape: last?.shape ?? studio.prefs.shape)
        Task {
            var f: Film
            if Author.isHere, let w = try? await Author.film(idea: idea, wish: wish) { f = w } else { f = PlanMaker.film(idea: text.trimmed, wish: wish) }
            f.idea = text.trimmed; f.series = series.id; f.episode = (last?.episode ?? 0) + 1
            if let l = last { f.narrator = l.narrator; f.music = l.music; f.look = l.look; f.lookAmount = l.lookAmount; f.captions = l.captions; f.join = l.join; f.style = l.style; f.sayings = l.sayings }
            studio.add(f); dismiss(); studio.path = [.plan(f.id)]
        }
    }
}
/// A name and a few words about it.
struct AboutSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String; @State var name: String; @State var about: String; let hint: String; let done: (String, String) -> Void
    var body: some View {
        Sheet(title) {
            WriteBox(text: $name, hint: "Name", lines: 1...2).accessibilityIdentifier("name-field")
            WriteBox(text: $about, hint: hint, lines: 2...6, font: .body2).padding(.top, 10)
            Button("Done") { done(name.trimmed, about.trimmed); dismiss() }.buttonStyle(Lamp(wide: true)).disabled(name.trimmed.isEmpty).padding(.top, 18).accessibilityIdentifier("name-done")
        }
    }
}

struct TrashScreen: View {
    @Environment(Studio.self) private var studio
    @State private var asking: Film?
    @State private var all = false
    var body: some View {
        Page("Trash") {
            VStack(alignment: .leading, spacing: 0) {
                if studio.trashed.isEmpty { Nothing(one: "The trash is empty.", two: "Films you throw away wait here for 30 days.") }
                else {
                    Headline(one: Say.count(studio.trashed.count, "film") + ".", two: "Gone for good after 30 days.", size: .big).padding(.top, 8).padding(.bottom, 12)
                    ForEach(studio.trashed) { f in
                        HStack(spacing: 14) {
                            Cover(film: f, corner: 5).frame(width: 78, height: 54).opacity(0.6)
                            VStack(alignment: .leading, spacing: 2) { Text(f.title).font(.strong).lineLimit(1); Text(left(f)).font(.small).foregroundStyle(Color.quiet) }
                            Spacer(minLength: 4)
                            Menu { Button("Put back") { studio.putBack(f.id) }; Button("Delete now", role: .destructive) { asking = f } } label: { Icon("ellipsis", 17).foregroundStyle(Color.quiet).frame(width: 44, height: 44) }.accessibilityLabel("What to do with \(f.title)")
                        }.padding(.vertical, 11).hair()
                    }
                }
            }.sides()
        } trail: { if !studio.trashed.isEmpty { Button("Empty") { all = true }.buttonStyle(Words()) } }
        .confirmationDialog("Delete “\(asking?.title ?? "")”? You can’t get it back.", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), titleVisibility: .visible, presenting: asking) { f in Button("Delete now", role: .destructive) { studio.erase(f.id) } }
        .confirmationDialog("Delete everything in the trash? You can’t get it back.", isPresented: $all, titleVisibility: .visible) { Button("Empty the trash", role: .destructive) { for f in studio.trashed { studio.erase(f.id) } } }
    }
    func left(_ f: Film) -> String { let d = 30 - Int(Date().timeIntervalSince(f.trashed ?? Date()) / 86400); return d <= 1 ? "Deleted tomorrow" : "\(d) days left" }
}

struct SearchScreen: View {
    @Environment(Studio.self) private var studio
    @State private var text = ""
    @FocusState private var on: Bool
    var hits: [Finder.Hit] { Finder.search(text, films: studio.live) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: "Find a moment.", two: "A film, a name, a word you remember.").padding(.top, 34)
                HStack(spacing: 10) {
                    Icon("magnifyingglass", 17).foregroundStyle(Color.quiet)
                    TextField("", text: $text, prompt: Text("Snow").foregroundStyle(Color.faint)).font(.lead).tracking(-0.3).tint(.change).focused($on).submitLabel(.search).autocorrectionDisabled().accessibilityLabel("Search").accessibilityIdentifier("search-field")
                    if !text.isEmpty { Button { text = "" } label: { Icon("xmark", 13).foregroundStyle(Color.quiet).frame(width: 44, height: 44) }.buttonStyle(Bare()).accessibilityLabel("Clear") }
                }.padding(.leading, 18).padding(.trailing, 6).frame(minHeight: 56).overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(on ? Color.quiet : Color.line, lineWidth: 1)).padding(.top, 20)
                if text.trimmed.isEmpty { Aside("Stillway looks through your films’ names, the words that are said and what’s in each scene.").padding(.top, 16) }
                else if hits.isEmpty { Nothing(one: "Nothing with “\(text.trimmed)”.", two: "Try one word instead of several.") }
                else {
                    VStack(spacing: 0) { ForEach(hits.prefix(60)) { h in
                        Button { if let s = h.scene { studio.go(.scene(h.film.id, s.id)) } else { studio.go(h.film.stage == .made ? .film(h.film.id) : .plan(h.film.id)) } } label: {
                            HStack(alignment: .top, spacing: 14) {
                                Group { if let s = h.scene { SceneCard(scene: s, film: h.film, most: 300, corner: 5, plus: false) } else { Cover(film: h.film, corner: 5) } }.frame(width: 84, height: 56)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(h.scene?.name ?? h.film.title).font(.strong).foregroundStyle(Color.ink).lineLimit(1)
                                    Text(marked(around(h.line))).font(.small).foregroundStyle(Color.quiet).lineLimit(2).multilineTextAlignment(.leading)
                                    if h.scene != nil { Text(h.film.title).font(.tiny).foregroundStyle(Color.quiet).padding(.top, 1) }
                                }
                                Spacer(minLength: 0)
                            }.padding(.vertical, 13).hair().contentShape(Rectangle())
                        }.buttonStyle(Bare())
                    } }.padding(.top, 8)
                }
            }.sides().padding(.bottom, 30)
        }.scrollDismissesKeyboard(.immediately).background(Color.paper).onAppear { if text.isEmpty { text = Demo.searched } }
    }
    /// A long line starts a little before the word you looked for.
    func around(_ s: String) -> String {
        guard let r = text.split(whereSeparator: \.isWhitespace).compactMap({ s.range(of: String($0), options: [.caseInsensitive, .diacriticInsensitive]) }).first, s.distance(from: s.startIndex, to: r.lowerBound) > 46 else { return s }
        let from = s.index(r.lowerBound, offsetBy: -26), space = s[from...].firstIndex(of: " ") ?? from
        return "…" + s[s.index(after: space)...]
    }
    /// The word you looked for, in ink.
    func marked(_ s: String) -> AttributedString {
        var a = AttributedString(s)
        for w in text.split(whereSeparator: \.isWhitespace) { if let r = a.range(of: String(w), options: [.caseInsensitive, .diacriticInsensitive]) { a[r].foregroundColor = Color.ink } }
        return a
    }
}

// MARK: People and places

enum CardKind: String, Identifiable { case person, place; var id: Self { self } }

/// The people, or the places, that come back from film to film.
struct Cards: View {
    @Environment(Studio.self) private var studio
    let kind: CardKind
    @State private var naming = false
    struct Item: Identifiable { let id: UUID, name: String, about: String, photo: String? }
    var items: [Item] { kind == .person ? studio.people.map { .init(id: $0.id, name: $0.name, about: $0.about, photo: $0.photos.first) } : studio.places.map { .init(id: $0.id, name: $0.name, about: $0.about, photo: $0.photos.first) } }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: kind == .person ? "The people in your films." : "Where it all happens.", two: kind == .person ? "Name them once." : "Name a place once.").padding(.top, 34)
                if items.isEmpty { Aside(kind == .person ? "Add someone, then say who is in a scene. After that you can write “make the scenes with Amma warmer”." : "Add a place, then say which scenes happen there. After that you can change all of them at once.").padding(.top, 14) }
                VStack(spacing: 0) { ForEach(items) { p in
                    Button { studio.go(kind == .person ? .person(p.id) : .place(p.id)) } label: {
                        HStack(spacing: 16) {
                            CardPhoto(name: p.photo, kind: kind, id: p.id).frame(width: kind == .person ? 64 : 96, height: 64)
                            VStack(alignment: .leading, spacing: 2) { Text(p.name).font(.lead).tracking(-0.3).foregroundStyle(Color.ink); Text(p.about.isEmpty ? CardScreen.where(kind, p.id, studio) : p.about).font(.small).foregroundStyle(Color.quiet).lineLimit(2).multilineTextAlignment(.leading) }
                            Spacer(minLength: 0)
                        }.padding(.vertical, 13).hair().contentShape(Rectangle())
                    }.buttonStyle(Bare()).accessibilityIdentifier("card-\(p.name)")
                } }.padding(.top, 14)
                Button(kind == .person ? "Add a person" : "Add a place") { naming = true }.buttonStyle(Lamp()).padding(.top, 26).accessibilityIdentifier("add-card")
            }.sides().padding(.bottom, 30)
        }.background(Color.paper).id(kind)
        .sheet(isPresented: $naming) {
            NameSheet(title: kind == .person ? "Who is it?" : "Which place?", text: "", hint: kind == .person ? "Amma" : "The old kitchen") { n in
                if kind == .person { let p = Person(name: n); studio.people.append(p); studio.go(.person(p.id)) } else { let p = Place(name: n); studio.places.append(p); studio.go(.place(p.id)) }
            }
        }
    }
}
/// Their own photo, or one from a scene they're in.
struct CardPhoto: View {
    @Environment(Studio.self) private var studio
    let name: String?, kind: CardKind, id: UUID; var corner: CGFloat = 6
    @State private var image: UIImage?
    var scene: (Film, Scene)? { for f in studio.live { let all = f.scenes.filter { $0.picture != nil && (kind == .person ? $0.people.contains(id) : $0.place == id) }; if !all.isEmpty { return (f, all[kind == .person ? 0 : all.count / 2]) } }; return nil }
    var body: some View {
        if let name { GeometryReader { g in if let image { Image(uiImage: image).resizable().scaledToFill().frame(width: g.size.width, height: g.size.height).clipped() } else { Color.wash } }.clipShape(RoundedRectangle(cornerRadius: corner)).task(id: name) { let u = studio.shelf.root.appendingPathComponent("Cards/\(name)"); image = await Task.detached { Images.load(u, most: 900).map { UIImage(cgImage: $0) } }.value }.accessibilityHidden(true) }
        else if let (f, s) = scene { Photo(picture: s.picture, film: f.id, look: s.look ?? f.look, most: 500, corner: corner) }
        else { RoundedRectangle(cornerRadius: corner).strokeBorder(Color.line, lineWidth: 1).overlay { Icon(kind == .person ? "person" : "house", 18, .light).foregroundStyle(Color.faint) } }
    }
}

struct CardScreen: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let kind: CardKind, id: UUID
    @State private var picked: [PhotosPickerItem] = []
    @State private var picking = false
    @State private var naming = false
    @State private var asking = false
    @State private var failed = false
    var name: String? { kind == .person ? studio.people.first { $0.id == id }?.name : studio.places.first { $0.id == id }?.name }
    var about: String { (kind == .person ? studio.people.first { $0.id == id }?.about : studio.places.first { $0.id == id }?.about) ?? "" }
    var photos: [String] { (kind == .person ? studio.people.first { $0.id == id }?.photos : studio.places.first { $0.id == id }?.photos) ?? [] }
    static func `in`(_ k: CardKind, _ id: UUID, _ studio: Studio) -> [(Film, [Scene])] { studio.live.compactMap { f in let s = f.scenes.filter { k == .person ? $0.people.contains(id) : $0.place == id }; return s.isEmpty ? nil : (f, s) } }
    static func `where`(_ k: CardKind, _ id: UUID, _ studio: Studio) -> String { let n = Self.in(k, id, studio).reduce(0) { $0 + $1.1.count }; return n == 0 ? "Not in a scene yet" : "In \(Say.number(n, "scene"))" }
    var body: some View {
        if let name {
            Page(name) {
                VStack(alignment: .leading, spacing: 0) {
                    Headline(one: name + ".", two: about.isEmpty ? Self.where(kind, id, studio) + "." : about.last.map { ".!?…".contains($0) } == true ? about : about + ".", size: .big).padding(.top, 8)
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(photos, id: \.self) { p in CardPhoto(name: p, kind: kind, id: id).frame(width: kind == .person ? 118 : 200, height: 150).contextMenu { Button("Take this photo out", role: .destructive) { remove(p) } }.accessibilityHidden(false).accessibilityLabel("Photo of \(name)") }
                            Button { picking = true } label: { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.line, lineWidth: 1).overlay { VStack(spacing: 7) { Icon("plus", 18, .light); Text(photos.isEmpty ? "Add photos" : "Add more").font(.small) }.foregroundStyle(Color.quiet) }.frame(width: photos.isEmpty ? 170 : 118, height: 150) }.buttonStyle(Bare()).accessibilityIdentifier("card-photos")
                        }.sides()
                    }.scrollIndicators(.hidden).padding(.horizontal, -20).padding(.top, 20)
                    Aside(photos.isEmpty ? "Photos are only used if a service makes pictures for you, so \(kind == .person ? "they look like themselves" : "it stays the same place"). You’re asked before any photo is sent." : "Hold a photo to take it out.").padding(.top, 12)
                    let films = Self.in(kind, id, studio)
                    ForEach(films, id: \.0.id) { f, scenes in
                        Section2(f.title)
                        ForEach(scenes) { s in Button { studio.go(.scene(f.id, s.id)) } label: { HStack(spacing: 14) { SceneCard(scene: s, film: f, most: 260, corner: 4, plus: false).frame(width: 62, height: 42); Text(s.name).font(.body2).foregroundStyle(Color.ink); Spacer(); Icon("chevron.right", 12, .medium).foregroundStyle(Color.faint) }.padding(.vertical, 9).hair().contentShape(Rectangle()) }.buttonStyle(Bare()) }
                    }
                    if films.isEmpty { Aside("To put \(name) in a scene, open the scene and choose Who and where.").padding(.top, 22) }
                }.sides()
            } trail: {
                Menu { Button("Name and description") { naming = true }; Button("Delete \(name)", role: .destructive) { asking = true } } label: { Icon("ellipsis", 18).frame(width: 44, height: 44) }.accessibilityLabel("More").accessibilityIdentifier("more")
            }
            .photosPicker(isPresented: $picking, selection: $picked, maxSelectionCount: 4, matching: .images)
            .onChange(of: picked) { if !$1.isEmpty { take($1) } }
            .sheet(isPresented: $naming) { AboutSheet(title: kind == .person ? "About them" : "About this place", name: name, about: about, hint: kind == .person ? "My grandmother. Grey hair, red saree." : "A small kitchen with blue walls.") { set($0, $1) } }
            .confirmationDialog("Delete \(name)? Your films stay as they are.", isPresented: $asking, titleVisibility: .visible) { Button("Delete \(name)", role: .destructive) { delete() } }
            .alert("That photo couldn’t be opened.", isPresented: $failed) { Button("OK") {} }
        } else { Gone() }
    }
    func set(_ n: String, _ a: String) {
        if kind == .person, let i = studio.people.firstIndex(where: { $0.id == id }) { studio.people[i].name = n; studio.people[i].about = a }
        if kind == .place, let i = studio.places.firstIndex(where: { $0.id == id }) { studio.places[i].name = n; studio.places[i].about = a }
    }
    func put(_ p: [String]) {
        if kind == .person, let i = studio.people.firstIndex(where: { $0.id == id }) { studio.people[i].photos = p }
        if kind == .place, let i = studio.places.firstIndex(where: { $0.id == id }) { studio.places[i].photos = p }
    }
    func remove(_ p: String) { put(photos.filter { $0 != p }); try? FileManager.default.removeItem(at: studio.shelf.root.appendingPathComponent("Cards/\(p)")) }
    func take(_ items: [PhotosPickerItem]) {
        picked = []; let dir = studio.shelf.root.appendingPathComponent("Cards", isDirectory: true)
        Task {
            for i in items {
                guard let d = try? await i.loadTransferable(type: Data.self), let g = Images.load(d, most: 1600), let j = UIImage(cgImage: g).jpegData(compressionQuality: 0.88) else { failed = true; continue }
                let n = "card-\(UUID().uuidString.prefix(8)).jpg"
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                if (try? j.write(to: dir.appendingPathComponent(n))) != nil { put(photos + [n]) }
            }
        }
    }
    func delete() {
        for p in photos { try? FileManager.default.removeItem(at: studio.shelf.root.appendingPathComponent("Cards/\(p)")) }
        for f in studio.films where f.scenes.contains(where: { $0.people.contains(id) || $0.place == id }) { var g = f; for i in g.scenes.indices { g.scenes[i].people.removeAll { $0 == id }; if g.scenes[i].place == id { g.scenes[i].place = nil } }; studio.put(g) }
        dismiss()
        if kind == .person { studio.people.removeAll { $0.id == id } } else { studio.places.removeAll { $0.id == id } }
    }
}
