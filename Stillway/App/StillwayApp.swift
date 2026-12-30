import AVFoundation
import Network
import StillwayKit
import SwiftUI

// SwiftUI has its own Scene, Shape and Tab. In this app the film's own words win.
typealias Scene = StillwayKit.Scene
typealias Shape = StillwayKit.Shape

@main struct StillwayApp: App {
    @State private var studio: Studio
    @Environment(\.scenePhase) private var phase
    init() { _studio = State(initialValue: Setup.studio()); try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback) }
    var body: some SwiftUI.Scene {
        WindowGroup {
            Root().environment(studio).preferredColorScheme(studio.prefs.dark == 1 ? .light : studio.prefs.dark == 2 ? .dark : nil)
                .tint(.ink).dynamicTypeSize(...DynamicTypeSize.accessibility2)
        }.onChange(of: phase) { if $1 != .active { studio.flush() } }
    }
}

struct Root: View {
    @Environment(Studio.self) private var studio
    @State private var net = NWPathMonitor()
    var body: some View {
        @Bindable var studio = studio
        ZStack {
            if studio.prefs.welcomed {
                NavigationStack(path: $studio.path) {
                    Tabs().toolbar(.hidden, for: .navigationBar).navigationDestination(for: Route.self) { Go(route: $0) }
                }.transition(.opacity)
            } else { Welcome().transition(.opacity) }
        }
        .background(Color.paper)
        .overlay(alignment: .bottom) { Toast() }
        .task { net.pathUpdateHandler = { p in Task { @MainActor in if !Setup.offline { studio.online = p.status == .satisfied } } }; net.start(queue: .global()) }
        .animation(.easeInOut(duration: 0.35), value: studio.prefs.welcomed)
    }
}

/// From a route to its screen. A film that's gone leads back instead of to an empty page.
struct Go: View {
    @Environment(Studio.self) private var studio
    let route: Route
    var body: some View {
        switch route {
        case .script: ScriptStart()
        case .photos: PicturesStart(clips: false)
        case .clips: PicturesStart(clips: true)
        case .voice: VoiceStart()
        case .ideas: Ideas()
        case .plan(let id): film(id) { PlanScreen(film: $0) }
        case .answer(let id, let i): film(id) { AnswerScreen(film: $0, start: i) }
        case .order(let id): film(id) { OrderScreen(film: $0) }
        case .making(let id): film(id) { MakingScreen(film: $0, making: studio.making(id)) }
        case .film(let id): film(id) { FilmScreen(film: $0) }
        case .scene(let id, let s): film(id) { f in if f[s] != nil { SceneScreen(film: f, start: s) } else { Gone() } }
        case .versions(let id): film(id) { VersionsScreen(film: $0) }
        case .check(let id): film(id) { CheckScreen(film: $0) }
        case .narrator(let id): film(id) { VoiceScreen(film: $0) }
        case .record(let id, let s): film(id) { RecordScreen(film: $0, only: s) }
        case .words(let id): film(id) { WordsScreen(film: $0) }
        case .music(let id): film(id) { MusicScreen(film: $0) }
        case .captions(let id): film(id) { CaptionsScreen(film: $0) }
        case .colors(let id): film(id) { ColorsScreen(film: $0) }
        case .titles(let id): film(id) { TitlesScreen(film: $0) }
        case .save(let id): film(id) { SaveScreen(film: $0) }
        case .cut(let id, let l): film(id) { CutScreen(film: $0, length: l ?? 30) }
        case .post(let id): film(id) { PostScreen(film: $0) }
        case .films: AllFilms()
        case .series(let id): SeriesScreen(id: id)
        case .person(let id): CardScreen(kind: .person, id: id)
        case .place(let id): CardScreen(kind: .place, id: id)
        case .trash: TrashScreen()
        case .settings: SettingsScreen()
        case .spending: SpendingScreen()
        case .services: ServicesScreen()
        case .service(let s): ServiceScreen(service: s)
        case .privacy: PrivacyScreen()
        case .about: AboutScreen()
        case .copyVoice: CopyVoiceScreen()
        }
    }
    @ViewBuilder func film<V: View>(_ id: Film.ID, @ViewBuilder _ v: (Film) -> V) -> some View { if let f = studio[id] { v(f) } else { Gone() } }
}
struct Gone: View {
    @Environment(Studio.self) private var studio
    var body: some View { Page("Stillway") { Nothing(one: "This isn’t here any more.", two: "It was deleted.", button: "Go home") { studio.path = [] }.sides() } }
}

/// The four places in the app. A blue dot shows where you are.
struct Tabs: View {
    @Environment(Studio.self) private var studio
    @State private var typing = false
    var body: some View {
        Group {
            switch studio.tab {
            case .films: Home()
            case .people: Cards(kind: .person)
            case .places: Cards(kind: .place)
            case .search: SearchScreen()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !typing {
                HStack(spacing: 0) {
                    ForEach(Tab.allCases, id: \.self) { t in
                        Button { studio.tab = t } label: {
                            VStack(spacing: 5) { Text(t.rawValue).font(studio.tab == t ? .smallStrong : .small).foregroundStyle(studio.tab == t ? Color.ink : Color.quiet); Dot(.here, 5).opacity(studio.tab == t ? 1 : 0) }
                                .frame(maxWidth: .infinity, minHeight: 50).contentShape(Rectangle())
                        }.buttonStyle(Bare()).accessibilityAddTraits(studio.tab == t ? .isSelected : []).accessibilityIdentifier("tab-\(t.rawValue)")
                    }
                }.padding(.horizontal, 10).padding(.top, 4).background(Color.paper.ignoresSafeArea()).hair(.top)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
    }
}

/// One line at the bottom that says what just happened, with a way to take it back.
struct Toast: View {
    @Environment(Studio.self) private var studio
    var body: some View {
        ZStack {
            if let n = studio.note {
                HStack(spacing: 14) {
                    Text(n.text).font(.small).foregroundStyle(Color.paper).lineLimit(2)
                    if let a = n.action { Button(a) { act(n) }.font(.smallStrong).foregroundStyle(Color.paper).underline().frame(minHeight: 44).accessibilityIdentifier("toast-action") }
                }.padding(.horizontal, 20).padding(.vertical, n.action == nil ? 13 : 2).background(Color.ink, in: Capsule()).padding(.horizontal, 20).padding(.bottom, 74)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: n.id) { try? await Task.sleep(for: .seconds(4)); if studio.note?.id == n.id { studio.note = nil } }
            }
        }.animation(.smooth(duration: 0.3), value: studio.note)
    }
    func act(_ n: Studio.Note) {
        if let f = n.film { if n.action == "Put back" { studio.putBack(f) } else if n.action == "Undo" { studio.undo(f) } }
        studio.note = nil
    }
}
