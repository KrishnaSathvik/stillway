#!/usr/bin/env python3
"""A stand-in for fal.ai, OpenAI and ElevenLabs, for tests. It answers in the form their documentation describes,
never reaches the internet and costs nothing. Usage: standin.py [port]

Keys that start with "bad" are refused, "poor" has no money left, "busy" is answered with "too many requests"
twice and then works, "broken" fails every time. Everything asked is listed at /log, so tests can see what left the app."""
import base64, http.server, json, os, sys, threading, time
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/Demo"
LOG, JOBS, TRIES, LOCK = [], {}, {}, threading.Lock()
def file(n): return open(os.path.join(HERE, n), "rb").read()
PRICES = {"google/nano-banana-2.1": (0.04, "image"), "google/nano-banana-2.1/edit": (0.044, "image"), "fal-ai/kling-video/v3/standard/image-to-video": (0.084, "second")}
class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def say(self, code, body, kind="application/json"):
        d = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(code); self.send_header("Content-Type", kind); self.send_header("Content-Length", str(len(d))); self.end_headers(); self.wfile.write(d)
    def go(self):
        n = int(self.headers.get("Content-Length") or 0); raw = self.rfile.read(n) if n else b""
        path, _, q = self.path.partition("?"); base = f"http://{self.headers['Host']}"
        if path == "/log": return self.say(200, LOG)
        if path == "/forget": LOG.clear(); TRIES.clear(); return self.say(200, {})
        if path.startswith("/file/"): return self.say(200, file(path[6:]), "application/octet-stream")
        try: j = json.loads(raw) if raw[:1] == b"{" else {}
        except ValueError: j = {}
        with LOCK: LOG.append({"how": self.command, "path": self.path, "bytes": n, "json": {k: (v if len(str(v)) < 900 else "long") for k, v in j.items()}})
        if path == "/upload": return self.say(200, {})
        key = (self.headers.get("Authorization") or self.headers.get("xi-api-key") or "").split(" ")[-1]
        eleven = path.startswith("/eleven")
        if not key or key.startswith("bad"): return self.say(401, {"detail": {"status": "invalid_api_key", "message": "Invalid API key"}} if eleven else {"detail": "No user found for Key ID and Secret"})
        work = self.command == "POST" and "initiate" not in path
        if work and key.startswith("poor"): return self.say(402 if not path.startswith("/openai") else 429, {"detail": {"status": "quota_exceeded"}} if eleven else {"error": {"code": "insufficient_quota"}} if path.startswith("/openai") else {"detail": "User is locked. Reason: Exhausted balance."})
        if work and key.startswith("busy"):
            with LOCK: TRIES[path] = TRIES.get(path, 0) + 1; k = TRIES[path]
            if k <= 2: return self.say(429, {"detail": "Too many requests"})
        if work and key.startswith("broken"): return self.say(500, {"detail": "Internal error"})
        if path == "/falprices/v1/models/pricing":
            i = q.split("endpoint_id=")[-1].replace("%2F", "/"); p = PRICES.get(i)
            return self.say(200, {"prices": [{"endpoint_id": i, "unit_price": p[0], "unit": p[1], "currency": "USD"}] if p else []})
        if path.startswith("/falfiles/storage/upload/initiate"): return self.say(200, {"upload_url": base + "/upload", "file_url": base + "/file/lake.jpg"})
        if path.startswith("/fal/requests/"):
            i = path.split("/")[3]; job = JOBS.get(i)
            if not job: return self.say(404, {"detail": "not found"})
            if path.endswith("/cancel"): job["until"] = 1e12; return self.say(202, {"status": "CANCELLATION_REQUESTED"})
            if path.endswith("/status"): return self.say(200, {"status": "COMPLETED" if time.time() > job["until"] else "IN_PROGRESS", "request_id": i})
            return self.say(200, {"video": {"url": base + "/file/clip.mp4"}} if job["moving"] else {"images": [{"url": base + "/file/" + job["pic"], "content_type": "image/jpeg"}]})
        if path.startswith("/fal/"):
            i = f"r{len(JOBS) + 1}"; JOBS[i] = {"until": time.time() + 0.8, "moving": "video" in path, "pic": ["lake.jpg", "amma.jpg", "mug.jpg"][len(JOBS) % 3]}
            u = f"{base}/fal/requests/{i}"; return self.say(200, {"request_id": i, "status": "IN_QUEUE", "status_url": u + "/status", "response_url": u, "cancel_url": u + "/cancel"})
        if path == "/openai/v1/models": return self.say(200, {"data": []})
        if path.startswith("/openai/v1/images/"): time.sleep(0.5); return self.say(200, {"data": [{"b64_json": base64.b64encode(file("amma.jpg")).decode()}]})
        if path == "/eleven/v2/voices": return self.say(200, {"voices": [{"voice_id": f"v{k}", "name": n, "labels": {"accent": a, "gender": g, "age": "middle_aged"}, "preview_url": base + "/file/voice.mp3"} for k, (n, a, g) in enumerate([("Asha - Calm", "indian", "female"), ("Daniel - Steady", "british", "male"), ("Mei - Warm", "american", "female")])]})
        if path.startswith("/eleven/v1/text-to-speech/"): time.sleep(0.2); return self.say(200, file("voice.mp3"), "audio/mpeg")
        if path == "/eleven/v1/sound-generation": return self.say(200, file("voice.mp3"), "audio/mpeg")
        if path == "/eleven/v1/voices/add": time.sleep(0.6); return self.say(200, {"voice_id": "mine", "requires_verification": False})
        if path.startswith("/eleven/v1/voices/"): return self.say(200, {"status": "ok"})
        self.say(404, {"detail": "the stand-in doesn’t know " + path})
    do_GET = do_POST = do_PUT = do_DELETE = go
http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1]) if len(sys.argv) > 1 else 8787), H).serve_forever()
