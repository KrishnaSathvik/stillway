import Foundation
import Testing
@testable import StillwayKit

@Suite struct MoneyTests {
    let film = UUID(), day = Date(timeIntervalSince1970: 1_798_000_000)
    @Test func tightestLimitAnswers() throws {
        var w = Wallet(); w.limits.film = 5; w.limits.day = 3; w.limits.month = 30
        #expect(w.check(2, film: film, filmLimit: nil, now: day) == .fine(left: 1))
        guard case .over(.day(3), let by, let left) = w.check(4, film: film, filmLimit: nil, now: day) else { Issue.record("day"); return }
        #expect(by == 1 && left == 3)
        guard case .over(.film(1), _, _) = w.check(2, film: film, filmLimit: 1, now: day) else { Issue.record("film"); return }
    }
    @Test func heldMoneyCounts() throws {
        var w = Wallet(); w.limits.film = 1
        let a = try w.hold(0.6, .picture, "Goodbye", from: .fal, film: film, title: "x", filmLimit: nil, now: day)
        #expect(throws: ServiceTrouble.self) { try w.hold(0.6, .picture, "Two", from: .fal, film: film, title: "x", filmLimit: nil, now: day) }
        w.release(a); #expect(w.spent(film: film) == 0)
        let b = try w.hold(0.6, .picture, "Two", from: .fal, film: film, title: "x", filmLimit: nil, now: day)
        w.paid(b, amount: 0.5); w.release(b); #expect(w.spent(film: film) == 0.5)
        #expect(w.table().contains("fal.ai,0.500"))
    }
    @Test func daysAndMonths() throws {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
        var w = Wallet(); w.limits.film = nil; w.limits.day = 1; w.limits.month = 1.5
        let d1 = c.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 12))!, d2 = c.date(byAdding: .day, value: 1, to: d1)!, d3 = c.date(byAdding: .day, value: 2, to: d1)!
        _ = try w.hold(1, .picture, "a", from: .fal, film: film, title: "", filmLimit: nil, now: d1, calendar: c)
        #expect(w.check(0.1, film: film, filmLimit: nil, now: d1, calendar: c) != .fine(left: 0.4))
        #expect(w.check(0.5, film: film, filmLimit: nil, now: d2, calendar: c) == .fine(left: 0))
        if case .over(.month, _, _) = w.check(0.6, film: film, filmLimit: nil, now: d2, calendar: c) {} else { Issue.record("month") }
        if case .fine = w.check(1, film: film, filmLimit: nil, now: d3, calendar: c) {} else { Issue.record("new month") }
    }
    @Test func prices() {
        let b = PriceBook.current
        #expect(b.price(.moving, from: .fal, amount: 5) == 0.42); #expect(b.price(.picture, from: .fal) == 0.04); #expect(b.price(.voice, from: .elevenLabs, amount: 1000) == 0.08)
        #expect(b.price(.voice, from: .fal) == nil); #expect(b.price(.picture, from: .fal, like: true)! > b.price(.picture, from: .fal)!)
    }
}

@Suite struct ShelfTests {
    let shelf = Shelf(root: FileManager.default.temporaryDirectory.appendingPathComponent("shelf-\(UUID())"))
    @Test func roundTrip() throws {
        let f = Example.film(); try shelf.save(f)
        let g = shelf.films(); #expect(g.count == 1 && g[0].scenes == f.scenes && g[0].music == f.music)
        let c = try shelf.copy(f, title: "Mine"); #expect(c.id != f.id && shelf.films().count == 2 && !c.isExample)
        try "x".write(to: shelf.file("old.jpg", in: c.id), atomically: true, encoding: .utf8)
        shelf.sweep(c, History()); #expect(!FileManager.default.fileExists(atPath: shelf.file("old.jpg", in: c.id).path))
        try shelf.delete(f.id); #expect(shelf.films().map(\.title) == ["Mine"]); try shelf.deleteEverything(); #expect(shelf.films().isEmpty)
    }
    @Test func undoAndRedo() {
        var h = History(), f = Example.film(); let first = f
        h.keep(f, before: "Make it warmer", now: Date(timeIntervalSince1970: 0)); f.look = .warm
        h.keep(f, before: "Take out scene 3", now: Date(timeIntervalSince1970: 10)); f.scenes.remove(at: 2)
        let (g, what) = h.undo(f)!; #expect(what == "Take out scene 3" && g.scenes.count == 12 && g.look == .warm)
        #expect(h.redo(g)!.0.scenes.count == 11); _ = h.undo(f); #expect(h.undo(g)!.0 == first); #expect(h.undo(first) == nil)
        for i in 0..<100 { h.keep(f, before: "\(i)", now: Date(timeIntervalSince1970: Double(i * 10))) }; #expect(h.steps.count == History.most)
        h.keep(f, before: "slide", now: Date(timeIntervalSince1970: 5000)); let n = h.steps.count; h.keep(f, before: "slide", now: Date(timeIntervalSince1970: 5001)); #expect(h.steps.count == n)
    }
    @Test func finding() {
        let f = Example.film(); #expect(Finder.search("camera", films: [f]).first?.scene == nil); #expect(Finder.search("tea friday", films: [f]).first?.scene?.name == "The tea stall"); #expect(Finder.search("zebra", films: [f]).isEmpty); #expect(Finder.search("  ", films: [f]).isEmpty)
    }
    @Test func checking() {
        #expect(Checker.look(Example.film()).isEmpty, "\(Checker.look(Example.film()))")
        var f = Example.film(); f.scenes[1].pictures = []; f.captions.on = false; #expect(Checker.look(f).count == 2)
        #expect(PlanMaker.film(idea: "my dog").emptyScenes.count == Checker.look(PlanMaker.film(idea: "my dog")).count)
    }
    @Test func shorter() {
        for g in [15.0, 30, 45] { let s = Shortener.cut(Example.film(), to: g, shape: .tall); let l = Timing(s).length; #expect(l <= g + 1.5 && l > g * 0.6, "\(g) \(l)"); #expect(s.scenes.count >= 2 && s.shape == .tall && s.cutFrom == Example.id) }
        let p = Shortener.cut(PlanMaker.film(idea: "our trip to the lake", wish: .init(length: 120)), to: 20); #expect(abs(Timing(p).length - 20) < 1)
    }
}
