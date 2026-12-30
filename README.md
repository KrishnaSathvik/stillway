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

## Tests
A commit message with `[tests]`, `[ways]`, `[pictures]`, `[build]` or `[release]` starts that on GitHub's Macs. The paid services are only ever tested against `scripts/standin.py`; no real service is asked.

## What was checked, December 30, 2026
- The thinking part: 62 tests. Making films: 11 tests that open the saved file and look at its length, size, every scene, captions, movement, clips, music and voice. Seven journeys of a new person, on an iPhone 17 and on the smallest iPhone, light and dark: photos to a saved film, an idea to a saved film, no photos, no story, the phone writes the story, permission refused, coming back to an unfinished film. Nine walks through every tool. Paid services: 2 walks against the stand-in. All in the simulator with iOS 26. It also builds for a real iPhone, unsigned.
- All of that passed on `5645736`, except the journeys on the small iPhone in dark, which never ran. After it came fixes: a saved film starts on its first picture instead of in the dark, videos added to a plan start at their best moment (both built, in `53acaa0`), a darker foot under the words on the first screen, the next empty scene comes into view after adding photos, one line less on the question page of the smallest iPhone, plainer words ("Continue", "Skip the rest", "Something you wrote"), "Photo 1 of 5" while a film is made, and pictures that stay on their cards while a change is worked out (not built yet). Nothing of this was tested in the app. The Macs are on hold; when they may start again, take out the `false &&` in both workflows and push a commit with `[bench] [build] [everything]`.
- Not checked: a real iPhone, so also not a real microphone, Apple's own writer, speed, heat or battery. No real paid service was ever asked. Nobody has listened to the music, the sounds and the example's voice yet; only their loudness was measured.
- Before it goes to other people: check the license of each photo in the example film (CREDITS.md), and pick a team for signing.
