import Foundation

/// What can be bought from a service.
public enum Good: String, Codable, CaseIterable, Sendable {
    case picture, moving, voice, sound, words
    public var name: String { switch self { case .picture: "Picture"; case .moving: "Moving picture"; case .voice: "Voice"; case .sound: "Sound"; case .words: "Words" } }
}

/// What things cost. Read from each service's own price page; fal.ai also tells the current price itself.
public struct PriceBook: Codable, Equatable, Sendable {
    /// Dollars for one unit: a picture, a second of moving picture, a letter, a second of sound, a piece of writing.
    public var units: [String: Double]
    public var checked: String
    public static let current = PriceBook(units: [
        "fal.picture": 0.04, "fal.pictureLike": 0.044, "fal.moving": 0.084,
        "openAI.picture": 0.05, "openAI.pictureLike": 0.07, "openAI.words": 0.005,
        "elevenLabs.voice": 0.08 / 1000, "elevenLabs.sound": 0.12 / 60,
    ], checked: "December 29, 2026")

    public func price(_ good: Good, from service: ServiceID, amount: Double = 1, like: Bool = false) -> Double? {
        guard let unit = units["\(service.rawValue).\(good.rawValue)\(like ? "Like" : "")"] ?? units["\(service.rawValue).\(good.rawValue)"] else { return nil }
        return Self.up(unit * amount)
    }
    /// Rounded up to the next tenth of a cent, so a price shown is never less than the real one.
    static func up(_ d: Double) -> Double { (d * 1000 - 1e-9).rounded(.up) / 1000 }
}

public struct Limits: Codable, Equatable, Sendable {
    /// For one film, one day, one month. Nil means no limit of that kind.
    public var film: Double? = 10
    public var day: Double? = 10
    public var month: Double? = 30
    /// How often something that failed is tried again by itself.
    public var tries = 2
    public init() {}
}

public struct Spend: Codable, Equatable, Identifiable, Sendable {
    public enum State: String, Codable, Sendable { case held, paid }
    public var id = UUID()
    public var date: Date
    public var film: UUID?
    public var filmTitle: String
    public var what: String
    public var good: Good
    public var service: ServiceID
    public var amount: Double
    public var state: State
}

/// Keeps every cent in view. Money is set aside before anything is made, so two things at once can't slip past a limit.
public struct Wallet: Codable, Equatable, Sendable {
    public var limits = Limits()
    public var spends: [Spend] = []
    public init() {}

    public enum Limit: Equatable, Sendable { case film(Double), day(Double), month(Double)
        public var name: String { switch self { case .film: "this film’s limit"; case .day: "today’s limit"; case .month: "this month’s limit" } }
        public var amount: Double { switch self { case .film(let d), .day(let d), .month(let d): d } }
    }
    public enum Verdict: Equatable, Sendable {
        case fine(left: Double?)
        case over(Limit, by: Double, left: Double)
    }

    public func spent(film: UUID) -> Double { sum { $0.film == film } }
    public func spent(day: Date, calendar: Calendar = .current) -> Double { sum { calendar.isDate($0.date, inSameDayAs: day) } }
    public func spent(month: Date, calendar: Calendar = .current) -> Double { sum { calendar.isDate($0.date, equalTo: month, toGranularity: .month) } }
    func sum(_ ok: (Spend) -> Bool) -> Double { (spends.filter(ok).reduce(0) { $0 + $1.amount } * 1000).rounded() / 1000 }

    /// Would this fit? The tightest limit answers.
    public func check(_ amount: Double, film: UUID?, filmLimit: Double?, now: Date = Date(), calendar: Calendar = .current) -> Verdict {
        var room: [(Limit, Double)] = []
        if let film, let l = filmLimit ?? limits.film { room.append((.film(l), l - spent(film: film))) }
        if let l = limits.day { room.append((.day(l), l - spent(day: now, calendar: calendar))) }
        if let l = limits.month { room.append((.month(l), l - spent(month: now, calendar: calendar))) }
        guard let least = room.min(by: { $0.1 < $1.1 }) else { return .fine(left: nil) }
        if amount > least.1 + 0.0001 { return .over(least.0, by: amount - max(0, least.1), left: max(0, least.1)) }
        return .fine(left: least.1 - amount)
    }

    /// Sets the money aside, or refuses.
    public mutating func hold(_ amount: Double, _ good: Good, _ what: String, from service: ServiceID, film: UUID?, title: String, filmLimit: Double?, now: Date = Date(), calendar: Calendar = .current) throws -> Spend.ID {
        if case .over(let l, _, let left) = check(amount, film: film, filmLimit: filmLimit, now: now, calendar: calendar) { throw ServiceTrouble.limit("That would go past \(l.name) of \(Say.money(l.amount)). \(left > 0 ? "\(Say.money(left)) is left." : "Nothing is left.")") }
        let s = Spend(date: now, film: film, filmTitle: title, what: what, good: good, service: service, amount: amount, state: .held)
        spends.append(s)
        return s.id
    }
    public mutating func paid(_ id: Spend.ID, amount: Double? = nil) {
        guard let i = spends.firstIndex(where: { $0.id == id }) else { return }
        spends[i].state = .paid; if let amount { spends[i].amount = amount }
    }
    public mutating func release(_ id: Spend.ID) { spends.removeAll { $0.id == id && $0.state == .held } }

    /// A list a person can open in Numbers or Excel.
    public func table() -> String {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withFullDate]
        func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        return (["Date,Film,What,Service,Dollars"] + spends.filter { $0.state == .paid }.map { "\(f.string(from: $0.date)),\(q($0.filmTitle)),\(q($0.what)),\($0.service.name),\(String(format: "%.3f", $0.amount))" }).joined(separator: "\n") + "\n"
    }
}

/// Everything that can go wrong with a service, in words a person can use.
public enum ServiceTrouble: Error, Equatable, Sendable, LocalizedError {
    case offline, key(ServiceID), money(ServiceID), busy(ServiceID), refused(ServiceID), broken(ServiceID), slow(ServiceID), limit(String), cancelled, notAllowed(ServiceID)
    public var errorDescription: String? {
        switch self {
        case .offline: "You’re offline. Nothing was made and nothing was charged."
        case .key(let s): "\(s.name) doesn’t accept your code any more. Put in a new one in Settings, under AI pictures and voices."
        case .money(let s): "Your \(s.name) account has no money left. Add some on their site, then try again."
        case .busy(let s): "\(s.name) is very busy. Try again in a minute."
        case .refused(let s): "\(s.name) won’t make this one. Describe it differently, or use your own photo."
        case .broken(let s): "Something went wrong at \(s.name). You can try again."
        case .slow(let s): "\(s.name) is taking too long. You can try again."
        case .limit(let t): t
        case .cancelled: "Stopped."
        case .notAllowed(let s): "Stillway needs your OK before anything goes to \(s.name)."
        }
    }
    /// Worth trying again by itself. Not when it was slow: it may still arrive, and nobody should pay twice.
    public var passes: Bool { switch self { case .busy, .broken: true; default: false } }
}
