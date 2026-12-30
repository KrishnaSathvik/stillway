import XCTest

/// Walks through the app the way a new person would. Nothing here needs an account, a key or the internet.
final class WalkTests: XCTestCase {
    var app: XCUIApplication!
    override func setUp() { continueAfterFailure = false }
    func open(_ more: String...) { app = XCUIApplication(); app.launchArguments = ["-swRoot", "walk", "-swReset", "YES", "-swNoWriter", "YES", "-swPretend", "YES", "-swQuick", "YES", "-AppleLanguages", "(en-US)", "-AppleLocale", "en_US"] + more; app.launch() }
    func it(_ id: String, _ wait: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement { let e = app.descendants(matching: .any).matching(identifier: id).firstMatch; XCTAssertTrue(e.waitForExistence(timeout: wait), "no \(id)", file: file, line: line); return e }
    func says(_ t: String, _ wait: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) { XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", t)).firstMatch.waitForExistence(timeout: wait), "nothing says “\(t)”", file: file, line: line) }
    func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) { let e = it(id, file: file, line: line); var n = 0; while !e.isHittable, n < 6 { app.swipeUp(velocity: .slow); n += 1 }; e.tap() }
    func write(_ id: String, _ t: String) { let e = it(id); e.tap(); e.typeText(t) }
    func hide() { if app.keyboards.firstMatch.exists { app.swipeDown() } }

    /// From one sentence to a saved film.
    func test1_fromASentenceToASavedFilm() {
        open("-swOpen", "welcome")
        tap("start"); tap("from-idea"); write("idea", "A film about my grandfather’s radio shop"); tap("plan")
        it("plan-headline"); tap("more-choices"); tap("choose-length"); app.buttons["15 seconds"].tap()
        tap("tell"); write("answer", "He could fix anything with a piece of wire."); let n = app.buttons["next"]; while n.waitForExistence(timeout: 2) { n.tap() }
        it("add-photos"); tap("no-photos"); tap("words-only"); tap("make")
        it("strip", 60); says("of")
        tap("save"); tap("save-photos")
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard"); let ok = ask.buttons.matching(NSPredicate(format: "label IN {'Allow', 'OK', 'Add Photos Only', 'Allow Add Photos Only'}")).firstMatch; if ok.waitForExistence(timeout: 6) { ok.tap() }
        says("in your Photos", 170); tap("saved-done"); says("grandfather")
    }
    /// A change shows which scenes it touches, and can be taken back.
    func test2_askForAChangeAndTakeItBack() {
        open("-swOpen", "film"); it("strip", 20)
        write("ask", "make the college memories warmer"); says("scenes"); tap("change")
        it("see-before", 30).tap(); says("Before"); tap("undo"); says("Taken back")
        write("ask", "make everyone fly"); says("didn’t understand")
    }
    func test3_shorterAndTall() {
        open("-swOpen", "film"); write("ask", "make it 30 seconds"); it("change").tap()
        if app.descendants(matching: .any)["make-short"].waitForExistence(timeout: 6) { tap("make-short"); it("strip", 20) }
    }
    func test4_script() {
        open("-swOpen", "script"); write("script", "The shop opened at six.\n\nHe fixed radios for the whole street.\n\nWhen he died, forty people brought one.")
        tap("see-plan"); it("plan-headline"); says("Read or change it")
    }
    func test5_ownVoice() {
        open("-swOpen", "record"); tap("record"); sleep(3); tap("stop"); tap("use"); says("Morning, alone")
    }
    func test6_changeOneScene() {
        open("-swOpen", "scene:9"); tap("scene-name"); let f = it("name-field"); f.tap(); f.typeText(" now"); tap("name-done"); says("now")
        tap("movement"); tap("move-still"); tap("close"); tap("screen-words"); write("screen-text", "2014"); tap("screen-text-done")
    }
    func test7_musicCaptionsTitles() {
        open("-swOpen", "music"); tap("use-Kitchen light"); says("In use"); tap("back"); it("strip", 20)
        app.terminate(); open("-swOpen", "captions"); tap("captions-box"); tap("captions-on"); tap("back"); it("strip", 20)
        app.terminate(); open("-swOpen", "titles"); write("title-open", " again"); tap("back"); it("strip", 20)
    }
    func test8_trashAndBack() {
        open("-swOpen", "film"); tap("more"); app.buttons["Move to trash"].tap(); it("toast-action").tap()
        says("The One With the Camera")
    }
    func test9_peopleSearchSettings() {
        open("-swOpen", "settings"); tap("people"); tap("add-person"); write("name-field", "Amma"); tap("name-done"); says("Amma"); tap("back"); tap("back"); tap("back")
        tap("all-films"); tap("search"); write("search-field", "tea stall"); says("The tea stall")
        app.terminate(); open("-swOpen", "scene:9"); tap("more-choices"); tap("who-where"); tap("see-everyone"); says("Use them in any film")
        app.terminate(); open("-swOpen", "settings"); tap("privacy"); says("Nothing leaves this iPhone"); tap("delete-everything"); app.buttons["Delete everything"].firstMatch.tap(); it("start")
    }
}
/// The paid services, played against a stand-in on this Mac. No real service is ever asked.
final class ServiceWalkTests: XCTestCase {
    var app: XCUIApplication!
    let at = "http://127.0.0.1:8787"
    override func setUp() async throws { continueAfterFailure = false; _ = try await URLSession.shared.data(from: URL(string: at + "/forget")!) }
    func log() async throws -> [[String: Any]] { try JSONSerialization.jsonObject(with: try await URLSession.shared.data(from: URL(string: at + "/log")!).0) as? [[String: Any]] ?? [] }
    @MainActor func open(_ more: String...) { app = XCUIApplication(); app.launchArguments = ["-swRoot", "pay", "-swReset", "YES", "-swQuick", "YES", "-swNoWriter", "YES", "-swStandIn", at, "-AppleLanguages", "(en-US)", "-AppleLocale", "en_US"] + more; app.launch() }
    @MainActor func it(_ id: String, _ wait: TimeInterval = 10) -> XCUIElement { let e = app.descendants(matching: .any).matching(identifier: id).firstMatch; XCTAssertTrue(e.waitForExistence(timeout: wait), "no \(id)"); return e }
    @MainActor func says(_ t: String, _ wait: TimeInterval = 10) { XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", t)).firstMatch.waitForExistence(timeout: wait), "nothing says “\(t)”") }

    @MainActor func testWrongKeyThenRightKey() async throws {
        open("-swOpen", "service:fal"); let k = it("key"); k.tap(); k.typeText("bad-one"); it("connect").tap(); says("doesn’t know this code")
        k.tap(); k.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12) + "good-one"); it("connect").tap(); says("Connected")
    }
    /// Nothing is sent before the price was shown and accepted.
    @MainActor func testPicturesAreMadeOnlyAfterYes() async throws {
        open("-swOpen", "plan:new", "-swDemo", "keys,told"); it("no-photos").tap(); it("make-missing").tap(); it("make").tap(); let send = it("send")
        var l = try await log(); XCTAssertFalse(l.contains { ($0["path"] as? String ?? "").hasPrefix("/fal/") }, "something was sent before the yes")
        says("fal.ai gets"); send.tap(); _ = it("strip", 90)
        l = try await log(); XCTAssertTrue(l.contains { ($0["path"] as? String ?? "") == "/fal/google/nano-banana-2.1" })
    }
}
