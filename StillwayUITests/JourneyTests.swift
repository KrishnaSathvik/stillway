import XCTest

/// Six ways through the app, from the first screen to the end, exactly as a new person would tap them.
/// Every screen on the way is kept as a picture when SNAPS says where.
final class JourneyTests: XCTestCase {
    var app: XCUIApplication!, name0 = "", n = 0
    let phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    override func setUp() { continueAfterFailure = false }
    override func record(_ issue: XCTIssue) { print("ISSUE", issue.type.rawValue, issue.compactDescription); guard [.assertionFailure, .thrownError, .uncaughtException].contains(issue.type) else { super.record(issue); return }; snap("stuck"); print("STUCK", app?.debugDescription.prefix(9000) ?? ""); super.record(issue) }
    func open(_ name: String, _ more: String..., again: Bool = false) {
        if !again { name0 = name; n = 0 }
        app = XCUIApplication(); app.launchArguments = ["-swRoot", "way-\(name)", "-swQuick", "YES", "-AppleLanguages", "(en-US)", "-AppleLocale", "en_US"] + (again ? [] : ["-swReset", "YES"]) + (more.contains("-swWriter") ? [] : ["-swNoWriter", "YES"]) + more
        if !again { app.resetAuthorizationStatus(for: .photos); app.resetAuthorizationStatus(for: .microphone) }
        app.launch()
    }
    func snap(_ what: String) {
        n += 1; guard let d = ProcessInfo.processInfo.environment["SNAPS"] else { return }
        Thread.sleep(forTimeInterval: 0.9)
        try? FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(d)/\(name0)-\(String(format: "%02d", n))-\(what)-\(ProcessInfo.processInfo.environment["LOOK"] ?? "light").png"))
    }
    func any(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    @discardableResult func it(_ id: String, _ wait: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement { let e = any(id); XCTAssertTrue(e.waitForExistence(timeout: wait), "no \(id)", file: file, line: line); return e }
    func says(_ t: String, _ wait: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) { XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", t)).firstMatch.waitForExistence(timeout: wait), "nothing says “\(t)”", file: file, line: line) }
    func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) { let e = it(id, file: file, line: line); var k = 0; while !e.isHittable, k < 6 { app.swipeUp(velocity: .slow); k += 1 }; e.tap() }
    /// On the first screenful, without scrolling: what a new person must see at once.
    func inView(_ ids: String..., file: StaticString = #filePath, line: UInt = #line) { let f = app.frame; for i in ids { let e = it(i, file: file, line: line); XCTAssertTrue(e.isHittable && e.frame.maxY <= f.maxY + 1 && e.frame.minX >= -1 && e.frame.maxX <= f.maxX + 1, "\(i) isn’t in view: \(e.frame) of \(f)", file: file, line: line) } }
    func write(_ id: String, _ t: String) { let e = it(id); if !(e.value(forKey: "hasKeyboardFocus") as? Bool ?? false) { e.tap() }; e.typeText(t) }
    /// The phone's own picker. It belongs to the system and doesn't always tell what's in it, so its pictures are tapped where they are.
    func pick(_ many: Int, _ picture: String? = nil) {
        let full = app.frame, bottom = full.maxY - 130
        // One look at everything on the screen, instead of asking piece by piece while the pictures are still coming in.
        func look() -> [XCUIElementSnapshot] { var all: [XCUIElementSnapshot] = [], todo: [XCUIElementSnapshot] = (try? app.snapshot()).map { [$0] } ?? []; while let e = todo.popLast() { all.append(e); todo += e.children }; return all }
        var all = look(); for _ in 0..<12 { if all.contains(where: { $0.identifier == "PXGGridLayout-Info" }) { break }; Thread.sleep(forTimeInterval: 1.5); all = look() }
        Thread.sleep(forTimeInterval: 1.5); all = look()
        let seen = all.filter { $0.identifier == "PXGGridLayout-Info" }.map(\.frame).filter { $0.midY > 170 && $0.midY < bottom && $0.width > 40 }.sorted { ($0.midY, $0.midX) < ($1.midY, $1.midX) }
        print("PICKER", seen.count, all.filter { $0.elementType == .button }.suffix(8).map(\.label))
        let c = full.width / 3
        let spots = seen.count >= many ? seen.suffix(many).map { CGPoint(x: $0.midX, y: $0.midY) } : (0..<many).map { CGPoint(x: c * (CGFloat($0 % 3) + 0.5), y: bottom - c * (0.6 + CGFloat($0 / 3))) }
        for p in spots { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y)).tap(); Thread.sleep(forTimeInterval: 0.4) }
        if let picture { snap(picture) }
        let add = look().last { $0.elementType == .button && $0.isEnabled && $0.frame.minY < 260 && $0.frame.midX > full.midX && ($0.label.hasPrefix("Add") || $0.label.hasPrefix("Done") || $0.label.hasPrefix("Select")) }
        let at = add.map { CGPoint(x: $0.frame.midX, y: $0.frame.midY) } ?? CGPoint(x: full.maxX - 40, y: 144 - (full.height < 700 ? 36 : 0))
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: at.x, dy: at.y)).tap()
    }
    func answer(_ yes: Bool) {
        let b = phone.buttons.matching(yes ? NSPredicate(format: "label IN {'Allow', 'OK', 'Add Photos Only', 'Allow Add Photos Only', 'Allow Full Access'}") : NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch
        if b.waitForExistence(timeout: 8) { b.tap() }
    }
    func made(_ what: String) { XCTAssertTrue(any("strip").waitForExistence(timeout: 120), "the film never came"); Thread.sleep(forTimeInterval: 2.5); snap(what) }

    func testA_photosToASavedFilm() {
        open("A-photos", "-swOpen", "welcome"); inView("start", "example"); says("Turn your photos"); snap("first-screen")
        tap("start"); inView("from-photos", "from-idea", "all-films", "more-ways"); snap("home")
        tap("from-photos"); pick(5, "pick-photos")
        it("tell", 60); inView("tell", "skip-story"); says("tell the story"); snap("five-photos")
        tap("tell"); it("answer"); inView("next", "answer"); snap("question")
        write("answer", "We were four friends and one old camera."); snap("answered"); tap("next"); write("answer", "Nobody wanted to go home."); tap("finish-story")
        it("make"); inView("make"); XCTAssertFalse(any("no-words-yet").exists, "it has words"); snap("ready")
        tap("make"); Thread.sleep(forTimeInterval: 0.8); snap("being-made"); made("film")
        inView("save", "ask", "tool-Words", "tool-Voice", "tool-Music", "tool-Captions", "tool-Colors", "tool-Titles", "try-Warmer colors")
        tap("save"); inView("save-photos"); Thread.sleep(forTimeInterval: 1.5); snap("save")
        tap("save-photos"); Thread.sleep(forTimeInterval: 1.5); snap("may-it"); answer(true)
        says("in your Photos", 420); snap("saved"); tap("saved-done"); it("from-photos"); snap("home-after")
    }
    func testB_ideaToASavedFilm() {
        open("B-idea", "-swOpen", "home"); snap("home"); tap("from-idea"); inView("plan"); snap("what-about")
        write("idea", "My grandfather’s radio shop. He could fix anything."); snap("typed"); tap("plan")
        it("tell"); inView("tell"); snap("story-first"); tap("tell"); snap("question")
        for t in ["Everyone brought him their radios.", "One room, with the door always open.", "He opened at six."] { write("answer", t); tap("next") }
        snap("next-question"); tap("finish-story")
        it("add-photos"); inView("add-photos", "no-photos"); snap("then-photos"); tap("add-photos"); pick(4)
        says("to go", 60); snap("four-are-missing"); tap("no-photos"); it("reuse-photos"); snap("not-enough"); tap("reuse-photos")
        it("make"); snap("ready"); tap("make"); made("film")
        tap("try-Warmer colors"); it("change"); snap("change-shown"); tap("change"); it("see-before", 60); snap("changed")
        tap("save"); tap("save-photos"); answer(true); says("in your Photos", 420); snap("saved")
    }
    func testC_noPhotosAtAll() {
        open("C-no-photos", "-swOpen", "home"); tap("from-idea"); tap("idea-Someone you love"); snap("take-an-idea"); tap("plan"); snap("story-first")
        tap("tell"); write("answer", "She raised five children and never raised her voice."); tap("next"); write("answer", "I see her in the kitchen, early."); tap("finish-story")
        snap("then-photos"); tap("no-photos"); it("words-only"); snap("other-ways"); tap("words-only")
        it("make"); snap("words-only"); tap("make"); made("film")
    }
    /// Pictures without words are fine, but nobody gets there by accident.
    func testD_noWordsIsSaidBefore() {
        open("D-no-words", "-swOpen", "home"); tap("from-photos"); pick(5); it("tell", 60); snap("five-photos"); tap("skip-story"); it("make"); it("no-words-yet"); inView("no-words-yet", "story-row"); snap("nobody-speaks")
        tap("make"); made("film"); XCTAssertFalse(any("try-Slower voice").exists)
    }
    func testE_thePhoneWritesTheStory() {
        open("E-written", "-swOpen", "home", "-swWriter", "YES"); tap("from-idea"); write("idea", "My grandfather’s radio shop"); tap("plan")
        it("tell", 20); says("Read it, then continue"); snap("story-written"); tap("tell"); it("story-right"); snap("read-it"); tap("story-right"); it("add-photos"); snap("then-photos")
    }
    func testF_permissionRefused() {
        open("F-refused", "-swOpen", "home"); tap("more-ways"); it("from-Voice"); snap("more-ways"); tap("from-Voice"); it("record"); snap("your-voice"); tap("record"); Thread.sleep(forTimeInterval: 1.5); snap("may-it-listen"); answer(false)
        says("microphone is off"); inView("open-recording"); snap("refused"); tap("back")
        app.terminate(); open("F-refused", "-swOpen", "save", again: true); tap("save-photos"); answer(false); says("can’t add to your Photos"); inView("share"); snap("photos-refused")
        tap("share"); XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 420) || app.navigationBars["UIActivityContentView"].waitForExistence(timeout: 5), "no way to share"); snap("share-instead")
    }
    func testG_comingBackToAnUnfinishedFilm() {
        open("G-coming-back", "-swOpen", "home"); tap("from-idea"); write("idea", "Our weekend at the lake"); tap("plan"); tap("tell"); write("answer", "We left at five in the morning."); tap("next"); snap("stops-here"); tap("back")
        XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 2); app.terminate()
        open("G-coming-back", again: true); it("film-newest"); says("Next: finish the story"); snap("home-next-day")
        tap("film-newest"); it("tell"); snap("where-it-was"); tap("tell"); it("answer"); says("2 of"); snap("next-question")
    }
}
