import StillwayKit
import SwiftUI

struct SettingsScreen: View {
    @Environment(Studio.self) private var studio
    @State private var sheet: Ask?
    enum Ask: Identifiable { case look, quality; var id: Self { self } }
    var body: some View {
        let now = studio.wallet.spent(month: Date())
        Page("Settings") {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: "All set.", two: "Everything works without changing any of this.", size: .big).padding(.top, 8).padding(.bottom, 14)
                Row("Light or dark", ["Like the phone", "Light", "Dark"][studio.prefs.dark]) { sheet = .look }.accessibilityIdentifier("appearance")
                Row("Quality of saved films", studio.prefs.quality.name) { sheet = .quality }
                Section2("If you ever want AI pictures or voices")
                Row("AI pictures and voices", studio.connected.isEmpty ? "Off" : Say.list(studio.connected.map(\.name))) { studio.go(.services) }.accessibilityIdentifier("services")
                Row("Spending", now > 0 ? "\(Say.money(now)) this month" : "Nothing yet") { studio.go(.spending) }.accessibilityIdentifier("spending")
                Section2("Your things")
                Row("People and places", studio.people.isEmpty && studio.places.isEmpty ? "None yet" : "\(studio.people.count + studio.places.count)") { studio.go(.people) }.accessibilityIdentifier("people")
                Row("Privacy") { studio.go(.privacy) }.accessibilityIdentifier("privacy")
                Row("Trash", studio.trashed.isEmpty ? "Empty" : Say.count(studio.trashed.count, "film")) { studio.go(.trash) }
                Row("About Stillway") { studio.go(.about) }.accessibilityIdentifier("about")
            }.sides()
        }.sheet(item: $sheet) { w in
            switch w {
            case .look: LightSheet()
            case .quality: QualitySheet()
            }
        }
    }
}
struct LightSheet: View {
    @Environment(Studio.self) private var studio
    var body: some View { Sheet("Light or dark?") { ForEach(0..<3) { i in Pick(["Like the phone", "Light", "Dark"][i], on: studio.prefs.dark == i) { studio.prefs.dark = i } } } }
}
struct QualitySheet: View {
    @Environment(Studio.self) private var studio
    var body: some View { Sheet("How good should saved films be?", "You can choose again each time.") { ForEach(FilmMaker.Quality.allCases) { q in Pick(q.name, q.about, on: studio.prefs.quality == q) { studio.prefs.quality = q } } } }
}

// MARK: Services

extension ServiceID {
    var does: String { switch self { case .fal: "Makes pictures, and makes your photos move"; case .openAI: "Makes pictures"; case .elevenLabs: "Reads your words, in many voices or a copy of yours" } }
    var site: URL { URL(string: { switch self { case .fal: "https://fal.ai/dashboard/keys"; case .openAI: "https://platform.openai.com/api-keys"; case .elevenLabs: "https://elevenlabs.io/app/settings/api-keys" } }())! }
    var policy: URL { URL(string: { switch self { case .fal: "https://fal.ai/privacy"; case .openAI: "https://openai.com/policies/privacy-policy/"; case .elevenLabs: "https://elevenlabs.io/privacy-policy" } }())! }
    var gets: String { switch self { case .fal: "the description of each picture you order, and the photos you ask it to make move, or of people it should look like"; case .openAI: "the description of each picture you order, and photos of people it should look like"; case .elevenLabs: "the words it reads, and a recording of your voice if you ask for a copy" } }
}

struct ServicesScreen: View {
    @Environment(Studio.self) private var studio
    var body: some View {
        Page("AI pictures and voices") {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: "Missing a photo?", two: "AI can make one, for money.", size: .big).padding(.top, 8)
                Aside("You don’t need this. Your own photos and the iPhone’s voices are free. These are separate companies: you make an account with one and pay it directly. Stillway takes nothing.").padding(.top, 12).padding(.bottom, 12)
                ForEach(ServiceID.allCases) { s in
                    Button { studio.go(.service(s)) } label: {
                        HStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 8) { Text(s.name).font(.lead).tracking(-0.3).foregroundStyle(Color.ink); if studio.keys[s] != nil { Dot(.done, 6); Text("Connected").font(.small).foregroundStyle(Color.quiet) } }
                                Text(s.does).font(.small).foregroundStyle(Color.quiet).multilineTextAlignment(.leading)
                                Text(price(s)).font(.small).foregroundStyle(Color.quiet)
                            }
                            Spacer(); Icon("chevron.right", 12, .medium).foregroundStyle(Color.faint)
                        }.padding(.vertical, 15).hair().contentShape(Rectangle())
                    }.buttonStyle(Bare()).accessibilityIdentifier("service-\(s.rawValue)")
                }
            }.sides()
        }
    }
    func price(_ s: ServiceID) -> String {
        let b = studio.book
        return switch s {
        case .fal: "About \(Say.money(b.price(.picture, from: .fal) ?? 0)) a picture, \(Say.money((b.price(.moving, from: .fal) ?? 0) * 5)) for five seconds that move"
        case .openAI: "About \(Say.money(b.price(.picture, from: .openAI) ?? 0)) a picture"
        case .elevenLabs: "About \(Say.money(b.price(.voice, from: .elevenLabs, amount: 900) ?? 0)) for a minute of voice"
        }
    }
}

struct ServiceScreen: View {
    @Environment(Studio.self) private var studio
    let service: ServiceID
    @State private var key = ""
    @State private var checking = false
    @State private var trouble: String?
    @State private var asking = false
    @FocusState private var on: Bool
    var body: some View {
        Page(service.name) {
            VStack(alignment: .leading, spacing: 0) {
                if studio.keys[service] != nil {
                    Headline(one: "Connected.", two: service.does + ".", size: .big).padding(.top, 8)
                    HStack(spacing: 8) { Dot(.done); Text("Nothing is ordered until you see the price and say yes.").font(.small).foregroundStyle(Color.quiet) }.padding(.top, 12)
                    Section2("What it may get")
                    Aside(service.gets.capitalizedFirst + ". \(studio.prefs.words[service.rawValue] == nil ? "You haven’t said yes to anything yet; you’ll be asked the first time." : "You said yes on \(studio.prefs.words[service.rawValue]!.formatted(date: .long, time: .omitted)).")").padding(.top, 6)
                    if service == .elevenLabs { Row("Copy your own voice", studio.prefs.copiedVoice == nil ? nil : "Done") { studio.go(.copyVoice) }.padding(.top, 14).accessibilityIdentifier("copy-voice") }
                    Row("Spending") { studio.go(.spending) }.padding(.top, service == .elevenLabs ? 0 : 14)
                    Row("Its privacy policy") { UIApplication.shared.open(service.policy) }
                    Button("Disconnect") { asking = true }.buttonStyle(Words()).padding(.top, 16).accessibilityIdentifier("disconnect")
                } else {
                    Headline(one: "Use your own \(service.name) account.", two: service.does + ".", size: .big).padding(.top, 8)
                    VStack(alignment: .leading, spacing: 16) {
                        step(1, "On \(service.name)’s site, make an account and add a little money.")
                        step(2, "Make an “API key” there. That’s a long code that lets Stillway order from your account.")
                        step(3, "Copy that code and paste it here.")
                    }.padding(.top, 24)
                    Button("Open \(service.name)’s site") { UIApplication.shared.open(service.site) }.buttonStyle(Words()).padding(.top, 8)
                    SecureField("", text: $key, prompt: Text("Paste the code here").foregroundStyle(Color.faint)).font(.lead).focused($on).textInputAutocapitalization(.never).autocorrectionDisabled().tint(.change).padding(.horizontal, 18).frame(minHeight: 56).overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(on ? Color.quiet : Color.line, lineWidth: 1)).padding(.top, 14).accessibilityLabel("The code from \(service.name)").accessibilityIdentifier("key")
                    if let trouble { HStack(alignment: .top, spacing: 8) { Dot(.change).padding(.top, 6); Text(trouble).font(.small).foregroundStyle(Color.ink) }.padding(.top, 12) }
                    Aside("It’s kept where this iPhone keeps your passwords, and only ever goes to \(service.name).").padding(.top, 14)
                }
            }.sides()
        } foot: {
            if studio.keys[service] == nil { Button(checking ? "Checking" : "Connect") { connect() }.buttonStyle(Lamp(wide: true)).disabled(key.trimmed.isEmpty || checking).accessibilityIdentifier("connect") }
        }
        .confirmationDialog("Disconnect \(service.name)? What it made stays in your films.", isPresented: $asking, titleVisibility: .visible) { Button("Disconnect", role: .destructive) { studio.keys[service] = nil; studio.prefs.words[service.rawValue] = nil; studio.prefs.photos[service.rawValue] = nil } }
    }
    func step(_ n: Int, _ t: String) -> some View { HStack(alignment: .firstTextBaseline, spacing: 14) { Text("\(n)").font(.small).foregroundStyle(Color.quiet).frame(width: 12, alignment: .leading); Text(t).font(.body2).lineSpacing(3).fixedSize(horizontal: false, vertical: true) } }
    func connect() {
        on = false; trouble = nil
        guard studio.online else { trouble = "You’re offline. Connect to the internet to check the code."; return }
        checking = true; let k = key.trimmed
        Task {
            defer { checking = false }
            do {
                try await studio.services.check(service, key: k)
                studio.keys[service] = k; key = ""
                if service == .fal, let p = try? await studio.services.falPrices(key: k) { for (n, v) in p { studio.book.units[n] = v }; if !p.isEmpty { studio.book.checked = Date().formatted(date: .long, time: .omitted) } }
            } catch { trouble = (error as? ServiceTrouble) == .key(service) ? "\(service.name) doesn’t know this code. Copy it again, all of it." : error.localizedDescription }
        }
    }
}

struct SpendingScreen: View {
    @Environment(Studio.self) private var studio
    @State private var which: Which?
    @State private var file: URL?
    enum Which: Identifiable { case film, day, month; var id: Self { self }; var title: String { switch self { case .film: "For one film"; case .day: "In one day"; case .month: "In one month" } } }
    var body: some View {
        let l = studio.wallet.limits, month = studio.wallet.spent(month: Date()), paid = studio.wallet.spends.filter { $0.state == .paid }.sorted { $0.date > $1.date }
        Page("Spending") {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: month > 0 ? "\(Say.money(month)) this month." : "Nothing spent.", two: l.month.map { "You’re allowed \(Say.money($0)) a month." } ?? "There’s no monthly limit.", size: .big).padding(.top, 8)
                if let m = l.month, month > 0 { GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(Color.line); Capsule().fill(Color.ink).frame(width: max(4, g.size.width * min(1, month / m))) } }.frame(height: 3).padding(.top, 20).accessibilityHidden(true) }
                Section2("Never more than")
                Row("For one film", l.film.map(Say.money) ?? "No limit") { which = .film }.accessibilityIdentifier("limit-film")
                Row("In one day", l.day.map(Say.money) ?? "No limit") { which = .day }
                Row("In one month", l.month.map(Say.money) ?? "No limit") { which = .month }.accessibilityIdentifier("limit-month")
                Aside("Stillway stops before a limit, never after. These are Stillway’s own counts; the exact bill is on each company’s site.").padding(.top, 14)
                if !paid.isEmpty {
                    Section2("Lately")
                    ForEach(paid.prefix(80)) { s in HStack { VStack(alignment: .leading, spacing: 2) { Text(s.what).font(.body2).lineLimit(1); Text("\(s.filmTitle), \(s.service.name), \(s.date.formatted(.dateTime.month().day()))").font(.small).foregroundStyle(Color.quiet).lineLimit(1) }; Spacer(minLength: 8); Text(Say.money(s.amount)).font(.body2).monospacedDigit() }.padding(.vertical, 11).hair() }
                    Button("Save this list as a file") { let u = FileManager.default.temporaryDirectory.appendingPathComponent("Stillway spending.csv"); try? studio.wallet.table().write(to: u, atomically: true, encoding: .utf8); file = u }.buttonStyle(Words()).padding(.top, 8)
                }
            }.sides()
        }
        .sheet(item: $which) { w in
            Sheet(w.title + ", at most?") {
                ForEach([1.0, 5, 10, 30, 100], id: \.self) { v in Pick(Say.money(v), on: get(w) == v) { set(w, v) } }
                Pick("No limit", on: get(w) == nil) { set(w, nil) }
            }
        }
        .sheet(item: $file) { ShareSheet(items: [$0]).presentationDetents([.medium]) }
    }
    func get(_ w: Which) -> Double? { switch w { case .film: studio.wallet.limits.film; case .day: studio.wallet.limits.day; case .month: studio.wallet.limits.month } }
    func set(_ w: Which, _ v: Double?) { switch w { case .film: studio.wallet.limits.film = v; case .day: studio.wallet.limits.day = v; case .month: studio.wallet.limits.month = v }; which = nil }
}

// MARK: Privacy, about

struct PrivacyScreen: View {
    @Environment(Studio.self) private var studio
    @State private var size: Int64?
    @State private var asking = false
    var body: some View {
        let ok = ServiceID.allCases.filter { studio.prefs.words[$0.rawValue] != nil }
        Page("Privacy") {
            VStack(alignment: .leading, spacing: 0) {
                Headline(one: ok.isEmpty ? "It stays on your iPhone." : "You choose what leaves.", two: ok.isEmpty ? "Your photos, your voice, your films." : "Everything else stays on your iPhone.", size: .big).padding(.top, 8)
                Text("There’s no account, and nobody is counting what you do. Stillway has no server of its own. Photos you add are copied without the place they were taken.").font(.body2).lineSpacing(4).foregroundStyle(Color.quiet).padding(.top, 14)
                if ok.isEmpty { HStack(spacing: 8) { Dot(.done); Text("Nothing leaves this iPhone.").font(.body2) }.padding(.top, 20) }
                else {
                    Section2("You said yes to")
                    ForEach(ok) { s in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(s.name).font(.strong); Text("Gets \(s.gets).").font(.small).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
                            Button("Take it back") { studio.prefs.words[s.rawValue] = nil; studio.prefs.photos[s.rawValue] = nil; studio.note = .init(text: "\(s.name) gets nothing more.") }.buttonStyle(Words()).accessibilityIdentifier("take-back-\(s.rawValue)")
                        }.padding(.top, 12).hair()
                    }
                    Aside("What a company already has follows its own rules. You can ask them to delete it on their site.").padding(.top, 12)
                }
                Section2("On this iPhone")
                Row("Films take up", size.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "")
                Button("Delete everything") { asking = true }.font(.body2).foregroundStyle(Color.change).frame(minHeight: 56).buttonStyle(Bare()).accessibilityIdentifier("delete-everything")
            }.sides()
        }
        .task { let s = studio.shelf; size = await Task.detached { s.size(s.root) }.value }
        .confirmationDialog("Delete every film, photo, voice, person and place in Stillway, and disconnect everything? You can’t get them back. Films you saved to Photos stay there.", isPresented: $asking, titleVisibility: .visible) { Button("Delete everything", role: .destructive) { studio.eraseEverything() } }
    }
}

struct AboutScreen: View {
    @Environment(Studio.self) private var studio
    @Environment(\.openURL) private var open
    static let photos: [(String, Int)] = [("Michael Solo", 30577910), ("Ketut Subiyanto", 4307852), ("Guillermo Gallegos", 32839772), ("Ketut Subiyanto", 4307656), ("Simranpreet Singh", 32909865), ("GOWTHAM AGM", 18413481), ("LensWitzRaj", 36575254), ("Yash Bakode", 31968811), ("K. M. Sadik", 40319380), ("Ketut Subiyanto", 4307853), ("Ketut Subiyanto", 4307855), ("Jyothish Atheendran", 41395396)]
    var body: some View {
        Page("About") {
            VStack(alignment: .leading, spacing: 0) {
                Mark(size: 40).padding(.top, 14)
                Headline(one: "Stillway.", two: "Turns your photos into a short film.", size: .big).padding(.top, 14)
                Aside("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")").padding(.top, 10)
                Row("Put the example film back") { studio.putExample(); studio.note = .init(text: "“The One With the Camera” is back, as it was.") }.padding(.top, 20)
                if let w = Author.whyNot { Section2("Help with the words"); Aside(w).padding(.top, 6) }
                Section2("The photos in the example film, from Pexels")
                ForEach(Array(Self.photos.enumerated()), id: \.offset) { i, p in Row(p.0, "Scene \(i + 1)") { if let u = URL(string: "https://www.pexels.com/photo/\(p.1)/") { open(u) } } }
                Section2("Also in Stillway")
                Aside("The people in the example film are models. Its story is made up, and its voice was made with Kokoro (Apache 2.0). The music and the sounds of rain, wind and waves were made for Stillway. The letters are Inter Tight (SIL Open Font License).").padding(.top, 6)
            }.sides()
        }
    }
}

/// A copy of your own voice, made by ElevenLabs. Your word first, then the recording, then one clear yes.
struct CopyVoiceScreen: View {
    @Environment(Studio.self) private var studio
    @State private var mine = false
    @State private var rec = Recorder()
    @State private var working = false
    @State private var trouble: String?
    @State private var asking = false
    let read = "I’m reading this so my films can speak in my voice. When I was small, evenings were slow. Someone was always cooking, the radio was always on, and nobody was ever in a hurry. I didn’t know I would miss it. Now I live far away, and I want to tell those stories the way I would tell them at the table: quietly, with a few jokes, and without rushing the good parts. That’s all. Thank you for listening."
    var body: some View {
        Page("Copy your voice", back: { rec.forget(); studio.path.removeLast() }) {
            VStack(alignment: .leading, spacing: 0) {
                if studio.prefs.copiedVoice != nil {
                    Headline(one: "Your voice is copied.", two: "Choose it under Voice in any film.", size: .big).padding(.top, 8)
                    if let trouble { Text(trouble).font(.small).padding(.top, 14) }
                    Button(working ? "Deleting" : "Delete the copy at ElevenLabs") { asking = true }.buttonStyle(Words()).padding(.top, 16).disabled(working)
                } else if studio.keys[.elevenLabs] == nil {
                    Nothing(one: "This needs ElevenLabs.", two: "That’s the company that makes the copy.", button: "Set it up") { studio.path.removeLast(); studio.go(.service(.elevenLabs)) }
                } else {
                    Headline(one: "Read this aloud.", two: "About half a minute is enough.", size: .big).padding(.top, 8)
                    Text(read).font(.lead).lineSpacing(6).padding(.top, 18).fixedSize(horizontal: false, vertical: true)
                    if rec.state != .denied { RecordFace(rec: rec).padding(.top, 20) }
                    if rec.state == .denied { Denied("The microphone is off.", "Stillway can’t record you without it. Turn it on in the iPhone’s Settings.").padding(.top, 14) }
                    if rec.state == .done, rec.length < 20 { Aside("That’s a little short. Read at least half of it.").padding(.top, 14) }
                    if let trouble { Text(trouble).font(.small).padding(.top, 14) }
                    Switch("This is my own voice", "You may only copy your own. It’s against the law in many places to copy someone else’s.", on: $mine).padding(.top, 16).accessibilityIdentifier("own-voice")
                }
            }.sides()
        } foot: {
            if studio.prefs.copiedVoice == nil, studio.keys[.elevenLabs] != nil {
                if working { HStack(spacing: 10) { ProgressView(); Text("Making the copy").font(.body2) }.frame(minHeight: 52) }
                else { RecordFoot(rec: rec, use: "Continue") { if !mine { trouble = "First say that it’s your own voice." } else if rec.length < 20 { trouble = "Read a little more, at least 20 seconds." } else { asking = true } } }
            }
        }
        .confirmationDialog(studio.prefs.copiedVoice == nil ? "Send this recording to ElevenLabs? It makes a copy of your voice and keeps both in your account there. Your plan with them decides what it costs." : "Delete the copy of your voice? Films it already read keep their sound.", isPresented: $asking, titleVisibility: .visible) {
            if studio.prefs.copiedVoice == nil { Button("Send and copy my voice") { send() } } else { Button("Delete the copy", role: .destructive) { delete() } }
        }
    }
    func send() {
        guard let k = studio.keys[.elevenLabs], let u = rec.url, let d = try? Data(contentsOf: u) else { return }
        trouble = nil; working = true; studio.prefs.words[ServiceID.elevenLabs.rawValue] = studio.prefs.words[ServiceID.elevenLabs.rawValue] ?? Date()
        Task { defer { working = false }; do { studio.prefs.copiedVoice = try await studio.services.copyVoice(name: "My voice", recording: d, key: k); rec.forget() } catch { trouble = error.localizedDescription } }
    }
    func delete() {
        guard let k = studio.keys[.elevenLabs], let v = studio.prefs.copiedVoice else { return }
        working = true; Task { defer { working = false }; do { try await studio.services.deleteVoice(v, key: k); studio.prefs.copiedVoice = nil } catch { trouble = error.localizedDescription } }
    }
}
