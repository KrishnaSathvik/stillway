import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import StillwayKit

/// A stand-in for the services. Nothing here ever reaches the internet.
final class StandIn: Web, @unchecked Sendable {
    let lock = NSLock()
    var asked: [URLRequest] = [], answers: [(String, Int, String)] = [], looks = 0
    func on(_ part: String, _ code: Int = 200, _ body: String) { answers.append((part, code, body)) }
    func send(_ r: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (code, body): (Int, String) = lock.withLock {
            asked.append(r)
            let u = r.url!.absoluteString
            if u.hasSuffix("/status") { looks += 1; if looks < 3 { return (200, #"{"status":"IN_PROGRESS"}"#) } }
            // The first answer that fits is used up when another one is waiting behind it.
            guard let i = answers.firstIndex(where: { u.contains($0.0) }) else { return (404, "{}") }
            let a = answers[i]; if answers.filter({ $0.0 == a.0 }).count > 1 { answers.remove(at: i) }
            return (a.1, a.2)
        }
        return (Data(body.utf8), HTTPURLResponse(url: r.url!, statusCode: code, httpVersion: nil, headerFields: nil)!)
    }
    func json(_ i: Int) -> [String: Any] { (try? JSONSerialization.jsonObject(with: asked[i].httpBody ?? Data())) as? [String: Any] ?? [:] }
}

@Suite struct ServiceTests {
    func make() -> (Services, StandIn) { let w = StandIn(); return (Services(web: w, wait: 0.001), w) }
    func fal(_ w: StandIn) {
        w.on("initiate", 200, #"{"upload_url":"https://up.test/1","file_url":"https://files.test/1.jpg"}"#); w.on("up.test", 200, "{}")
        w.on("/status", 200, #"{"status":"COMPLETED"}"#)
        w.on("queue.fal.run/x/requests/1", 200, #"{"images":[{"url":"https://v3.fal.media/a.jpg"}],"video":{"url":"https://v3.fal.media/a.mp4"}}"#)
        w.on("queue.fal.run", 200, #"{"request_id":"1","status_url":"https://queue.fal.run/x/requests/1/status","response_url":"https://queue.fal.run/x/requests/1","cancel_url":"https://queue.fal.run/x/requests/1/cancel"}"#)
        w.on("fal.media", 200, "FILE")
    }
    @Test func falPicture() async throws {
        let (s, w) = make(); fal(w)
        #expect(try await s.picture("A tea stall", shape: .tall, from: .fal, key: "k") == Data("FILE".utf8))
        #expect(w.asked[0].url!.absoluteString == "https://queue.fal.run/google/nano-banana-2.1" && w.asked[0].value(forHTTPHeaderField: "Authorization") == "Key k")
        #expect(w.json(0)["aspect_ratio"] as? String == "9:16"); #expect(w.asked.last!.value(forHTTPHeaderField: "Authorization") == nil)
    }
    @Test func falLikeAndMoving() async throws {
        let (s, w) = make(); fal(w)
        _ = try await s.picture("Him, older", shape: .wide, like: [Data("J".utf8)], from: .fal, key: "k")
        #expect(w.asked[1].httpMethod == "PUT" && w.asked[2].url!.path.hasSuffix("/edit")); #expect(w.json(2)["image_urls"] as? [String] == ["https://files.test/1.jpg"])
        let (s2, w2) = make(); fal(w2)
        #expect(try await s2.moving(Data("J".utf8), "He smiles", seconds: 6.4, key: "k") == Data("FILE".utf8))
        #expect(w2.json(2)["duration"] as? String == "7" && w2.json(2)["generate_audio"] as? Bool == false && w2.json(2)["start_image_url"] as? String == "https://files.test/1.jpg")
    }
    @Test func openAI() async throws {
        let (s, w) = make(); w.on("generations", 200, #"{"data":[{"b64_json":"SEk="}]}"#); w.on("edits", 200, #"{"data":[{"b64_json":"SEk="}]}"#)
        #expect(try await s.picture("x", shape: .wide, from: .openAI, key: "k") == Data("HI".utf8)); #expect(w.json(0)["size"] as? String == "1536x864" && w.asked[0].value(forHTTPHeaderField: "Authorization") == "Bearer k")
        _ = try await s.picture("x", shape: .square, like: [Data("a".utf8)], from: .openAI, key: "k"); #expect((w.json(1)["images"] as? [[String: Any]])?.count == 1)
        w.on("responses", 200, #"{"output":[{"type":"reasoning"},{"type":"message","content":[{"type":"output_text","text":"{\"a\":1}"}]}]}"#)
        #expect(try await s.write("x", rules: "y", form: [:], key: "k") == Data(#"{"a":1}"#.utf8))
    }
    @Test func eleven() async throws {
        let (s, w) = make(); w.on("text-to-speech/v%201", 200, "MP3"); w.on("v2/voices", 200, #"{"voices":[{"voice_id":"1","name":"Rachel - calm","labels":{"accent":"american","gender":"female"},"preview_url":"https://a"}]}"#); w.on("voices/add", 200, #"{"voice_id":"n","requires_verification":false}"#)
        #expect(try await s.speak("Hello", voice: "v 1", before: "Before.", key: "k") == Data("MP3".utf8)); #expect(w.json(0)["model_id"] as? String == "eleven_v4" && w.json(0)["previous_text"] as? String == "Before." && w.asked[0].value(forHTTPHeaderField: "xi-api-key") == "k")
        #expect(try await s.voices(key: "k") == [ServiceVoice(id: "1", name: "Rachel", about: "american, female", sample: "https://a")])
        #expect(try await s.copyVoice(name: "Me", recording: Data("REC".utf8), key: "k") == "n"); #expect(String(decoding: w.asked[2].httpBody!, as: UTF8.self).contains("REC"))
    }
    @Test(arguments: [(401, "{}", ServiceTrouble.key(.fal)), (403, #"{"detail":"User is locked. Reason: Exhausted balance."}"#, .money(.fal)), (402, "", .money(.fal)), (429, "", .busy(.fal)), (422, #"{"detail":[{"type":"content_policy_violation"}]}"#, .refused(.fal)), (500, "", .broken(.fal)), (504, "", .slow(.fal))])
    func troubles(_ code: Int, _ body: String, _ want: ServiceTrouble) async {
        let (s, w) = make(); w.on("fal", code, body)
        await #expect(throws: want) { try await s.picture("x", shape: .wide, from: .fal, key: "k") }
    }
    @Test func triesAgain() async throws {
        let (s, w) = make(); w.on("generations", 503, ""); w.on("generations", 200, #"{"data":[{"b64_json":"SEk="}]}"#)
        #expect(try await again(2, wait: 0.001) { try await s.picture("x", shape: .wide, from: .openAI, key: "k") } == Data("HI".utf8)); #expect(w.asked.count == 2)
        let (s2, w2) = make(); w2.on("generations", 401, ""); await #expect(throws: ServiceTrouble.key(.openAI)) { try await again(3, wait: 0.001) { try await s2.picture("x", shape: .wide, from: .openAI, key: "k") } }; #expect(w2.asked.count == 1)
    }
    @Test func stopping() async throws {
        let (s, w) = make(); fal(w); w.answers.removeAll { $0.0 == "/status" }; w.on("/status", 200, #"{"status":"IN_QUEUE"}"#); w.on("/cancel", 200, "{}")
        let t = Task { try await s.picture("x", shape: .wide, from: .fal, key: "k") }
        try await Task.sleep(nanoseconds: 60_000_000); t.cancel()
        do { _ = try await t.value; Issue.record("should stop") } catch { #expect(error as? ServiceTrouble == .cancelled) }
        #expect(w.asked.contains { $0.url!.absoluteString.hasSuffix("/cancel") && $0.httpMethod == "PUT" })
    }
}
