"""Says in a few lines why the app stopped in the simulator, from the reports macOS keeps. Used on the test Macs."""
import glob, json, os, sys, time
time.sleep(int(sys.argv[1]) if len(sys.argv) > 1 else 0)
seen = set()
for f in sorted(glob.glob(os.path.expanduser("~/Library/Logs/DiagnosticReports/**/Stillway*.ips"), recursive=True), key=os.path.getmtime)[-12:]:
    try:
        r = json.loads(open(f).read().split("\n", 1)[1])
        t = next((t for t in r["threads"] if t.get("triggered")), r["threads"][0])
        images = r.get("usedImages", [])
        frames = [f'{images[x["imageIndex"]].get("name", "?")}: {x.get("symbol", "?")} {x.get("sourceFile", "")}:{x.get("sourceLine", "")}' for x in t["frames"][:22]]
        why = json.dumps(r.get("asi", {})) + " " + json.dumps(r.get("exception", {})) + " " + json.dumps(r.get("termination", {}))
        key = why[:200] + frames[min(4, len(frames) - 1)]
        if key in seen: continue
        seen.add(key)
        print("::error title=The app stopped::" + (why[:900] + " | " + " < ".join(frames))[:3500].replace("\n", " "))
        last = r.get("lastExceptionBacktrace")
        if last: print("::error title=Exception from::" + " < ".join(f'{x.get("symbol", "?")}' for x in last[:22])[:2500])
    except Exception as e: print("could not read", f, e)
if not seen: print("No report that the app stopped.")
