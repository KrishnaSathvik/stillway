# Stillway

An iPhone app that turns an idea, a script, photos, clips or a voice into a finished short film you can change by asking.

- **iOS 26 or later**, iPhone, portrait. Swift and SwiftUI, no libraries from outside.
- Everything works on the phone, without an account or a key. Pictures and voices made by a service are extra and need the person's own account there.

## Open it
Open `Stillway.xcodeproj` in Xcode 26, pick a team under Signing, press Run.

## Where things are
| | |
|---|---|
| `Packages/StillwayKit` | The thinking: films, plans, timing, captions, the change box, prices and limits, the services. No screens. `swift test` runs on a Mac or Linux |
| `Stillway/Engine` | Makes the film: pictures, movement, captions, voice, music, saving |
| `Stillway/Screens`, `Design`, `App` | What you see |
| `StillwayTests` | Makes real films and looks inside the files |
| `StillwayUITests` | Walks through the app as a new person would |
| `scripts` | Screenshots, tests, the stand-in for paid services, and how the music, letters and example were made |
| `PLAN.md`, `docs/LEFT-OUT.md` | What was decided, and what isn't on the phone |

## Tests
A commit message with `[tests]`, `[pictures]`, `[build]` or `[release]` starts that on GitHub's Macs. The paid services are only ever tested against `scripts/standin.py`; no real service is asked.

## What was checked, December 30, 2026
- The thinking part: 52 tests. Making films: 10 tests that open the saved file and look at its length, size, every scene, captions, movement, clips, music and voice. Walking through the app: 9 walks, one from a single sentence to a film in Photos. Paid services: 2 walks against the stand-in. All on an iPhone 17 simulator with iOS 26. It also builds for a real iPhone, unsigned, 25 MB.
- The whole set ran on `d2e20d8`. After that came small touch-ups (caption shading, file size, greys in the dark, rows with large text); they were built and looked at, and the file size has its own test, but the whole set hasn't run on them yet. `[tests]` in a commit message does that.
- Not checked: a real iPhone, so also not a real microphone, Apple's own writer, speed, heat or battery. No real paid service was ever asked. Nobody has listened to the music, the sounds and the example's voice yet; only their loudness was measured.
- Before it goes to other people: check the license of each photo in the example film (CREDITS.md), and pick a team for signing.
