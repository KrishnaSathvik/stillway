import Foundation

/// The finished film that comes with Stillway, so there is something to watch and change from the first minute.
public enum Example {
    public static let id = UUID(uuidString: "57111A7A-0000-4000-8000-000000000001")!
    public static let college = Place(id: "57111A7A-0000-4000-8000-0000000000C1", name: "College", about: "Where they met")
    public static let desk = Place(id: "57111A7A-0000-4000-8000-0000000000C2", name: "The apartment", about: "Where he lives now")
    public static let him = Person(id: "57111A7A-0000-4000-8000-0000000000D1", name: "Arjun", about: "He took all the photos, so he’s in none of them")

    struct Line { let name, words, see, file: String; let ratio: Double; let focus: Point; let move: Move.Kind; let place: Place?; let him: Bool }
    static let lines: [Line] = [
        .init(name: "Snow outside", words: "It snowed again last night. Back home, nobody has ever seen it do that.", see: "A snowy street at night", file: "01", ratio: 1.935, focus: .init(0.78, 0.5), move: .closer, place: desk, him: false),
        .init(name: "Morning, alone", words: "I make one cup of tea. I still make too much.", see: "One man, one cup", file: "02", ratio: 1.935, focus: .init(0.79, 0.4), move: .right, place: desk, him: true),
        .init(name: "Train to work", words: "Same train, same seat. Nobody talks to anybody.", see: "A train passing tall buildings", file: "03", ratio: 1.935, focus: .init(0.4, 0.6), move: .left, place: nil, him: false),
        .init(name: "Rohit’s message", words: "Then Rohit writes. Three words. Remember this one?", see: "His face when he reads it", file: "04", ratio: 2.051, focus: .init(0.25, 0.45), move: .closer, place: desk, him: true),
        .init(name: "The first trip", words: "Our first trip together. Nineteen hours on a bus. I took forty photos before lunch.", see: "Mountains and a lake", file: "05", ratio: 1.935, focus: .init(0.6, 0.5), move: .away, place: college, him: false),
        .init(name: "The tea stall", words: "Every evening, the tea stall. He never once let us pay on a Friday.", see: "The man who made the tea", file: "06", ratio: 1.935, focus: .init(0.33, 0.45), move: .closer, place: college, him: false),
        .init(name: "Holi, second year", words: "Holi, second year. That shirt never came clean.", see: "Color everywhere", file: "07", ratio: 1.935, focus: .init(0.4, 0.4), move: .up, place: college, him: false),
        .init(name: "Signing shirts", words: "On the last day we signed each other’s shirts, and promised we would call every week.", see: "All of them, laughing", file: "08", ratio: 1.935, focus: .init(0.5, 0.35), move: .away, place: college, him: false),
        .init(name: "Goodbye", words: "I have four hundred photos from those years. I’m not in one of them. Nobody asked who was holding the camera.", see: "Two friends, holding on", file: "09", ratio: 1.588, focus: .init(0.5, 0.25), move: .closer, place: college, him: false),
        .init(name: "Back at the desk", words: "I start to type an answer. I delete it.", see: "His back, at the desk", file: "10", ratio: 1.935, focus: .init(0.5, 0.4), move: .still, place: desk, him: true),
        .init(name: "He calls", words: "So I call. And it’s like no time has passed. He says, come home in December. We’ll take a new one. With you in it.", see: "On the phone, laughing", file: "11", ratio: 1.935, focus: .init(0.34, 0.4), move: .closer, place: desk, him: true),
        .init(name: "Flight home", words: "This time, I’m giving someone else the camera.", see: "The wing at sunset", file: "12", ratio: 1.935, focus: .init(0.66, 0.5), move: .right, place: nil, him: false),
    ]
    public static let people: [Person] = [him]
    public static let places: [Place] = [college, desk]

    public static func film() -> Film {
        var f = Film(title: "The One With the Camera", idea: "A short film about an Indian man living in America who misses his college friends. Nostalgic memories, a calm voice and a hopeful ending.",
                     story: "He lives in America and misses his college friends. He’s in none of the old photos, because he was always holding the camera.", origin: .example)
        f.id = id
        f.stage = .made
        f.scenes = lines.enumerated().map { i, l in
            var s = Scene(name: l.name, words: l.words, see: l.see)
            s.id = UUID(uuidString: String(format: "57111A7A-0000-4000-8000-0000000001%02d", i + 1))!
            var p = Picture(kind: .photo, file: "scene-\(l.file).jpg", source: .example, ratio: l.ratio, focus: l.focus)
            p.id = UUID(uuidString: String(format: "57111A7A-0000-4000-8000-0000000002%02d", i + 1))!
            s.use(p)
            s.move = Move(l.move, amount: 0.4)
            s.place = l.place?.id
            s.people = l.him ? [him.id] : []
            return s
        }
        f.scenes[0].sound = Sound(.place("wind"), volume: 0.35)
        f.scenes[2].sound = Sound(.place("train"), volume: 0.4)
        f.scenes[4].join = .light
        f.scenes[9].join = .dark
        f.music = Music(.tune("window"), volume: 0.6)
        f.opening = TitleCard("The One With the Camera", length: 3)
        f.closing = TitleCard("For whoever took the photo", overPicture: false, length: 3)
        f.coverAt = nil
        return f
    }
}
extension Place { init(id: String, name: String, about: String) { self.init(name: name, about: about); self.id = UUID(uuidString: id)! } }
extension Person { init(id: String, name: String, about: String) { self.init(name: name, about: about); self.id = UUID(uuidString: id)! } }
