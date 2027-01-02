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
| `StillwayUITests` | Walks through the app as a new person would. `JourneyTests` keeps a picture of every screen on the way, on a normal and a small iPhone |
| `scripts` | Screenshots, tests, the stand-in for paid services, and how the music, letters and example were made |
| `PLAN.md`, `docs/LEFT-OUT.md` | What was decided, and what isn't on the phone |

## Where it stands, and how to work on it
See `AGENTS.md`: what is done, what was tested on which version, what wasn't, how to run the tests on a Mac, the rules for the design and the words, and what comes next.

The tests can also run on GitHub's Macs, started by words in a commit message. That is on hold since December 30, 2026; `AGENTS.md` says how to go on. The paid services are only ever tested against `scripts/standin.py`; no real service is asked.
