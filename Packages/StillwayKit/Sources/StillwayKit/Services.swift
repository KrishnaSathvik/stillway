import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The one door to the outside. Tests put a stand-in here.
public protocol Web: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct LiveWeb: Web {
    public init() {}
    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (d, r) = try await URLSession.shared.data(for: request)
            guard let h = r as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            return (d, h)
        } catch let e as URLError {
            switch e.code {
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .dnsLookupFailed, .dataNotAllowed: throw ServiceTrouble.offline
            case .cancelled: throw ServiceTrouble.cancelled
            default: throw e
            }
        }
    }
}

/// Where the services live. Only tests change this.
public struct Addresses: Sendable {
    public var falQueue = "https://queue.fal.run", falFiles = "https://rest.fal.ai", falPrices = "https://api.fal.ai", openAI = "https://api.openai.com", eleven = "https://api.elevenlabs.io"
    public init() {}
    public init(standIn: String) { falQueue = standIn + "/fal"; falFiles = standIn + "/falfiles"; falPrices = standIn + "/falprices"; openAI = standIn + "/openai"; eleven = standIn + "/eleven" }
}

public struct ServiceVoice: Codable, Equatable, Identifiable, Sendable, Hashable {
    public var id: String, name: String, about: String, sample: String?
    public init(id: String, name: String, about: String, sample: String?) { self.id = id; self.name = name; self.about = about; self.sample = sample }
}

/// Talks to fal.ai, OpenAI and ElevenLabs. Written from their own documentation (read Dec 29 and 30, 2026).
public struct Services: Sendable {
    public var web: any Web
    public var at: Addresses
    /// Waits between two looks at a job. Tests make this short.
    public var wait: Double = 2
    public var patience: Double = 600
    public init(web: any Web = LiveWeb(), at: Addresses = .init(), wait: Double = 2) { self.web = web; self.at = at; self.wait = wait }

    // MARK: Asking

    func call(_ service: ServiceID, _ address: String, by method: String = "POST", key: String, json: [String: Any]? = nil, body: Data? = nil, type: String? = nil, timeout: Double = 120) async throws -> Data {
        guard let url = URL(string: address) else { throw ServiceTrouble.broken(service) }
        var r = URLRequest(url: url, timeoutInterval: timeout)
        r.httpMethod = method
        switch service {
        case .fal: r.setValue("Key \(key)", forHTTPHeaderField: "Authorization")
        case .openAI: r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        case .elevenLabs: r.setValue(key, forHTTPHeaderField: "xi-api-key")
        }
        if let json { r.httpBody = try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]); r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let body { r.httpBody = body; r.setValue(type, forHTTPHeaderField: "Content-Type") }
        let (d, h): (Data, HTTPURLResponse)
        do { (d, h) = try await web.send(r) }
        catch let e as ServiceTrouble { throw e }
        catch is CancellationError { throw ServiceTrouble.cancelled }
        catch let e as URLError where e.code == .timedOut { throw ServiceTrouble.slow(service) }
        catch { throw ServiceTrouble.broken(service) }
        guard (200..<300).contains(h.statusCode) else { throw Self.trouble(service, h.statusCode, d) }
        return d
    }

    static func trouble(_ s: ServiceID, _ code: Int, _ data: Data) -> ServiceTrouble {
        let text = String(decoding: data.prefix(2000), as: UTF8.self).lowercased()
        let money = ["exhausted balance", "insufficient", "quota_exceeded", "billing", "payment", "top up", "out of credit"].contains { text.contains($0) }
        let rules = ["content_policy", "moderation", "safety", "nsfw", "content policy", "policy violation"].contains { text.contains($0) }
        switch code {
        case 402: return .money(s)
        case 401, 403: return money ? .money(s) : .key(s)
        case 429: return money ? .money(s) : .busy(s)
        case 400, 422: return money ? .money(s) : rules ? .refused(s) : .broken(s)
        case 408, 504: return .slow(s)
        default: return .broken(s)
        }
    }

    static func object(_ d: Data, _ s: ServiceID) throws -> [String: Any] {
        guard let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { throw ServiceTrouble.broken(s) }
        return o
    }

    func fetch(_ address: String, _ s: ServiceID) async throws -> Data {
        guard let url = URL(string: address), url.scheme == "https" || at.falQueue.hasPrefix("http://127") else { throw ServiceTrouble.broken(s) }
        // It's already paid for, so losing it to one bad moment on the network would be a waste.
        for n in 0..<4 {
            if let (d, h) = try? await web.send(URLRequest(url: url, timeoutInterval: 180)), h.statusCode == 200, !d.isEmpty { return d }
            try await Task.sleep(nanoseconds: UInt64(wait * Double(n + 1) * 1_000_000_000))
        }
        throw ServiceTrouble.broken(s)
    }

    // MARK: Is the key right?

    /// Asks for something free that needs the key.
    public func check(_ service: ServiceID, key: String) async throws {
        switch service {
        case .fal: _ = try await call(.fal, at.falPrices + "/v1/models/pricing?endpoint_id=" + Self.pictures, by: "GET", key: key)
        case .openAI: _ = try await call(.openAI, at.openAI + "/v1/models", by: "GET", key: key)
        case .elevenLabs: _ = try await call(.elevenLabs, at.eleven + "/v2/voices?page_size=1", by: "GET", key: key)
        }
    }

    // MARK: fal.ai

    static let pictures = "google/nano-banana-2.1", moving = "fal-ai/kling-video/v3/standard/image-to-video"

    /// Today's prices for this account, straight from fal.ai.
    public func falPrices(key: String) async throws -> [String: Double] {
        var out: [String: Double] = [:]
        for (id, name) in [(Self.pictures, "fal.picture"), (Self.pictures + "/edit", "fal.pictureLike"), (Self.moving, "fal.moving")] {
            guard let d = try? await call(.fal, at.falPrices + "/v1/models/pricing?endpoint_id=" + id, by: "GET", key: key), let o = try? Self.object(d, .fal), let p = (o["prices"] as? [[String: Any]])?.first,
                  let price = p["unit_price"] as? Double, (p["currency"] as? String ?? "USD") == "USD", let unit = p["unit"] as? String else { continue }
            // Only units Stillway counts in. Anything else keeps the price from the book.
            if name == "fal.moving" ? unit.contains("second") : unit.contains("image") { out[name] = price }
        }
        return out
    }

    /// A job at fal.ai: sent once, then looked at until it is done. The ticket survives closing the app.
    public struct Ticket: Codable, Equatable, Sendable { public var status: String, result: String, cancel: String }

    func send(_ model: String, _ input: [String: Any], key: String) async throws -> Ticket {
        let o = try Self.object(await call(.fal, at.falQueue + "/" + model, key: key, json: input), .fal)
        guard let s = o["status_url"] as? String, let r = o["response_url"] as? String else { throw ServiceTrouble.broken(.fal) }
        return Ticket(status: s, result: r, cancel: o["cancel_url"] as? String ?? "")
    }

    public func result(of t: Ticket, key: String) async throws -> [String: Any] {
        var waited = 0.0
        while true {
            try Task.checkCancellation()
            let o = try Self.object(await call(.fal, t.status, by: "GET", key: key), .fal)
            if o["status"] as? String == "COMPLETED" {
                if let e = o["error"] as? String { throw Self.trouble(.fal, 422, Data((e + " " + (o["error_type"] as? String ?? "")).utf8)) }
                return try Self.object(await call(.fal, t.result, by: "GET", key: key), .fal)
            }
            if waited > patience { await cancel(t, key: key); throw ServiceTrouble.slow(.fal) }
            try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)); waited += wait
        }
    }
    public func cancel(_ t: Ticket, key: String) async { if !t.cancel.isEmpty { _ = try? await call(.fal, t.cancel, by: "PUT", key: key) } }

    /// Puts a photo where fal.ai can read it. It is asked to delete the photo after an hour.
    func lend(_ photo: Data, key: String) async throws -> String {
        guard let url = URL(string: at.falFiles + "/storage/upload/initiate?storage_type=fal-cdn-v3") else { throw ServiceTrouble.broken(.fal) }
        var r = URLRequest(url: url); r.httpMethod = "POST"
        r.setValue("Key \(key)", forHTTPHeaderField: "Authorization"); r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue(#"{"expiration_duration_seconds":3600}"#, forHTTPHeaderField: "X-Fal-Object-Lifecycle")
        r.httpBody = try JSONSerialization.data(withJSONObject: ["content_type": "image/jpeg", "file_name": "photo.jpg"], options: [.sortedKeys])
        let (d, h) = try await web.send(r)
        guard h.statusCode == 200, let o = try? Self.object(d, .fal), let up = (o["upload_url"] as? String).flatMap(URL.init), let file = o["file_url"] as? String else { throw Self.trouble(.fal, h.statusCode == 200 ? 500 : h.statusCode, d) }
        var p = URLRequest(url: up, timeoutInterval: 180); p.httpMethod = "PUT"; p.httpBody = photo; p.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        let (_, g) = try await web.send(p)
        guard (200..<300).contains(g.statusCode) else { throw ServiceTrouble.broken(.fal) }
        return file
    }

    // MARK: Pictures

    /// Makes a picture. `like` are photos it should resemble: the same person, the same place.
    public func picture(_ ask: String, shape: Shape, like: [Data] = [], from service: ServiceID, key: String) async throws -> Data {
        switch service {
        case .fal:
            var input: [String: Any] = ["prompt": ask, "num_images": 1, "output_format": "jpeg", "aspect_ratio": ["wide": "16:9", "tall": "9:16", "square": "1:1", "portrait": "4:5"][shape.rawValue]!]
            if !like.isEmpty { var urls: [String] = []; for p in like.prefix(6) { urls.append(try await lend(p, key: key)) }; input["image_urls"] = urls }
            let t = try await send(Self.pictures + (like.isEmpty ? "" : "/edit"), input, key: key)
            let o = try await withCancel(t, key)
            guard let u = (o["images"] as? [[String: Any]])?.first?["url"] as? String else { throw ServiceTrouble.broken(.fal) }
            return try await fetch(u, .fal)
        case .openAI:
            let size = ["wide": "1536x864", "tall": "864x1536", "square": "1024x1024", "portrait": "1024x1280"][shape.rawValue]!
            let d: Data
            if like.isEmpty {
                d = try await call(.openAI, at.openAI + "/v1/images/generations", key: key, json: ["model": "gpt-image-2.6-flare", "prompt": ask, "n": 1, "size": size, "quality": "medium", "output_format": "jpeg"], timeout: 240)
            } else {
                d = try await call(.openAI, at.openAI + "/v1/images/edits", key: key, json: ["model": "gpt-image-2.6-flare", "prompt": ask, "n": 1, "size": size, "quality": "medium", "output_format": "jpeg", "images": like.prefix(6).map { ["image_url": "data:image/jpeg;base64," + $0.base64EncodedString()] }], timeout: 240)
            }
            guard let b = (try Self.object(d, .openAI)["data"] as? [[String: Any]])?.first?["b64_json"] as? String, let image = Data(base64Encoded: b) else { throw ServiceTrouble.broken(.openAI) }
            return image
        case .elevenLabs: throw ServiceTrouble.broken(service)
        }
    }

    /// Makes a picture move for a few seconds.
    public func moving(_ photo: Data, _ ask: String, seconds: Double, key: String, ticket: (@Sendable (Ticket) async -> Void)? = nil) async throws -> Data {
        let s = min(15, max(3, Int(seconds.rounded(.up))))
        let url = try await lend(photo, key: key)
        let t = try await send(Self.moving, ["start_image_url": url, "prompt": ask, "duration": "\(s)", "generate_audio": false], key: key)
        await ticket?(t)
        return try await movingResult(t, key: key)
    }
    public func movingResult(_ t: Ticket, key: String) async throws -> Data {
        guard let u = (try await withCancel(t, key)["video"] as? [String: Any])?["url"] as? String else { throw ServiceTrouble.broken(.fal) }
        return try await fetch(u, .fal)
    }
    func withCancel(_ t: Ticket, _ key: String) async throws -> [String: Any] {
        do { return try await result(of: t, key: key) }
        catch is CancellationError { await Task { await cancel(t, key: key) }.value; throw ServiceTrouble.cancelled }
        catch ServiceTrouble.cancelled { await Task { await cancel(t, key: key) }.value; throw ServiceTrouble.cancelled }
    }

    // MARK: Voices and sounds

    public func voices(key: String) async throws -> [ServiceVoice] {
        let o = try Self.object(await call(.elevenLabs, at.eleven + "/v2/voices?page_size=100", by: "GET", key: key), .elevenLabs)
        return (o["voices"] as? [[String: Any]] ?? []).compactMap { v in
            guard let id = v["voice_id"] as? String, let name = v["name"] as? String else { return nil }
            let l = v["labels"] as? [String: String] ?? [:]
            return ServiceVoice(id: id, name: name.components(separatedBy: " - ")[0], about: [l["accent"], l["gender"], l["age"]].compactMap { $0?.replacingOccurrences(of: "_", with: " ") }.joined(separator: ", "), sample: v["preview_url"] as? String)
        }
    }

    public func speak(_ words: String, voice: String, before: String? = nil, after: String? = nil, key: String) async throws -> Data {
        var j: [String: Any] = ["text": words, "model_id": "eleven_v4"]
        if let before, !before.isEmpty { j["previous_text"] = before }; if let after, !after.isEmpty { j["next_text"] = after }
        let v = voice.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? voice
        return try await call(.elevenLabs, at.eleven + "/v1/text-to-speech/\(v)?output_format=mp3_44100_128", key: key, json: j)
    }

    public func sound(_ ask: String, seconds: Double, key: String) async throws -> Data {
        try await call(.elevenLabs, at.eleven + "/v1/sound-generation?output_format=mp3_44100_128", key: key, json: ["text": ask, "duration_seconds": min(30, max(0.5, seconds)), "model_id": "eleven_text_to_sound_v3"])
    }

    /// Copies the person's own voice, from a recording in which they say that they agree.
    public func copyVoice(name: String, recording: Data, key: String) async throws -> String {
        let b = "stillway-" + UUID().uuidString
        var body = Data()
        func add(_ s: String) { body.append(Data(s.utf8)) }
        add("--\(b)\r\nContent-Disposition: form-data; name=\"name\"\r\n\r\n\(name.replacingOccurrences(of: "\r\n", with: " "))\r\n")
        add("--\(b)\r\nContent-Disposition: form-data; name=\"files[]\"; filename=\"voice.m4a\"\r\nContent-Type: audio/mp4\r\n\r\n"); body.append(recording); add("\r\n--\(b)--\r\n")
        let o = try Self.object(await call(.elevenLabs, at.eleven + "/v1/voices/add", key: key, body: body, type: "multipart/form-data; boundary=\(b)"), .elevenLabs)
        guard let id = o["voice_id"] as? String else { throw ServiceTrouble.broken(.elevenLabs) }
        return id
    }
    public func deleteVoice(_ id: String, key: String) async throws { _ = try await call(.elevenLabs, at.eleven + "/v1/voices/\(id)", by: "DELETE", key: key) }

    // MARK: Words

    /// Writes with a fixed form, so the answer always fits.
    public func write(_ ask: String, rules: String, form: [String: Any], key: String) async throws -> Data {
        let d = try await call(.openAI, at.openAI + "/v1/responses", key: key, json: ["model": "gpt-6-luna", "instructions": rules, "input": ask, "store": false, "text": ["format": ["type": "json_schema", "name": "film", "strict": true, "schema": form]]])
        let parts = (try Self.object(d, .openAI)["output"] as? [[String: Any]] ?? []).filter { $0["type"] as? String == "message" }.flatMap { $0["content"] as? [[String: Any]] ?? [] }
        if parts.contains(where: { $0["type"] as? String == "refusal" }) { throw ServiceTrouble.refused(.openAI) }
        guard let t = parts.first(where: { $0["type"] as? String == "output_text" })?["text"] as? String else { throw ServiceTrouble.broken(.openAI) }
        return Data(t.utf8)
    }
}

/// Tries again by itself when that makes sense, with a longer wait each time.
public func again<T>(_ tries: Int, wait: Double = 2, _ work: () async throws -> T) async throws -> T {
    var n = 0
    while true {
        do { return try await work() }
        catch let e as ServiceTrouble where e.passes && n < tries { n += 1; try await Task.sleep(nanoseconds: UInt64(wait * pow(2, Double(n - 1)) * 1_000_000_000)) }
    }
}
