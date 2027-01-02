# Stillway: where it stands and how to work on it

For Krishna and any coding agent working on this app. Written January 2, 2027. The app code is the version in `81ec8a3`.
When you finish something listed here, change its line in the same commit.

Stillway is an iPhone app that turns photos or an idea into a short film with a voice, music and captions. iOS 26, Swift and SwiftUI, no outside libraries, no account needed. `PLAN.md` says what was decided, `docs/LEFT-OUT.md` what was left out on purpose.

## 1. Where it stands

**Done:** every screen in `PLAN.md`, light and dark, and five ways to begin: photos, an idea, something you wrote, your voice, videos. A film can be made, changed by asking, and saved.

### Tested, all in the iPhone simulator on GitHub's Macs

| Version | What passed |
|---|---|
| `5645736` | Seven journeys of a new person: iPhone 17 light and dark, smallest iPhone (SE, 3rd generation) light. Nine walks through the tools. Two walks for the paid services, against a stand-in. Ten tests that make films and look inside the file. Pictures of 81 screens in light and dark, 12 of them also with large text |
| `53acaa0` | The same ten film tests, now also checking that a film doesn't start in the dark. The first journey (photos to a saved film), iPhone 17 light. The Mac's time ran out before the other journeys |
| `81ec8a3` | Only the 63 tests of `StillwayKit`, on Linux |
| `a14d0cd` | The last build for a real iPhone, unsigned. Much has changed since |

### Ten fixes made after `5645736`

| # | Fix | File | State |
|---|---|---|---|
| 1 | A saved film starts on its first picture, not in the dark | `Engine/Stage.swift` | Tested in `53acaa0` |
| 2 | Videos added to a plan start at their best moment | `Screens/Plan.swift` | Built in `53acaa0`, not tested |
| 3 | A photo film with a video in it says "Five scenes", not "Five photos" | `Screens/Plan.swift` | Built in `53acaa0`, not tested |
| 4 | Darker foot under "Free, no account" on the first screen | `Screens/Welcome.swift` | **Never built** |
| 5 | The next empty scene slides into view after adding photos | `Screens/Plan.swift` | **Never built** |
| 6 | One line less on the question page of the smallest iPhones, so nothing is cut off | `Screens/Plan.swift` | **Never built** |
| 7 | "Continue" instead of "Go on", and "Skip the rest" | `Screens/Home.swift`, `Plan.swift`, `Starts.swift`, `Settings.swift` | **Never built** |
| 8 | "Something you wrote" instead of "A text" | `Screens/Home.swift` | **Never built** |
| 9 | "Photo 1 of 5" while a film is made | `App/Making.swift`, and `place(of:)` in the Kit's `Film.swift` | **Never built**; the Kit part is tested |
| 10 | Cards keep their picture while a change is worked out | `Design/Beam.swift`, `Engine/Pictures.swift` | **Never built** |

The files are in `Stillway/`. Fixes 4 to 6 came in `daeec84`, 7 to 10 in `81ec8a3`. They were only checked for correct syntax, so the first build may show an error.

### Never tried
- A real iPhone: microphone, Apple's own writer (Apple Intelligence), speed, heat, battery.
- A real paid service (fal.ai, OpenAI, ElevenLabs). Only the stand-in was ever asked.
- Listening. The music, the sounds and the example's voice were never checked by ear; only their loudness was measured.
- The journeys on the smallest iPhone in dark.

## 2. Working on it on your Mac

### Open and run
```
git clone https://github.com/KrishnaSathvik/stillway.git
cd stillway && open Stillway.xcodeproj
```
1. Use Xcode 26 with an iOS 26 simulator installed.
2. For a real iPhone (iOS 26): target **Stillway** > **Signing & Capabilities** > pick your team. If Xcode says the name `com.krishnasathvik.stillway` is taken, change it there.
3. Choose a simulator or your iPhone and press Run.

Picking a team writes its ID into `project.pbxproj`. The repository is public, so leave that line out of commits if you don't want it there.

**Open one screen directly** (Debug only): Product > Scheme > Edit Scheme > Run > Arguments, for example `-swRoot try -swReset YES -swOpen film`. All names are in `scripts/screens.txt`.
**Never use `-swReset` without `-swRoot`:** it deletes the films and the saved service codes in that copy of the app.

### Test
Nobody has run these on a local Mac yet. They come from the scripts that ran on GitHub's Macs. `python3` is needed for the walks, film tests and services.

The thinking part, seconds, no simulator:
```
swift test --package-path Packages/StillwayKit
```

Everything else needs one build first. Make a simulator only for tests, because the journeys erase it:
```
SIM=$(xcrun simctl create "Stillway tests" "iPhone 17")
xcodebuild build-for-testing -project Stillway.xcodeproj -scheme Stillway -destination "id=$SIM" \
  -derivedDataPath build ENABLE_DEBUG_DYLIB=NO CODE_SIGNING_ALLOWED=NO
```
Build again after every change. Then:
```
SIM=$SIM scripts/tests.sh films      # makes real films; took about 48 minutes on GitHub's slowest Mac
SIM=$SIM scripts/tests.sh walks      # nine walks through the tools
SIM=$SIM scripts/tests.sh services   # paid services, against the stand-in
```
The seven journeys, with a picture of every screen in `build/ways-light`:
```
xcrun simctl shutdown "$SIM"; xcrun simctl erase "$SIM"; xcrun simctl bootstatus "$SIM" -b
xcrun simctl ui "$SIM" appearance light
xcrun simctl addmedia "$SIM" Demo/geyser.jpg Demo/lake.jpg Stillway/Resources/Example/scene-{01,02,11,12,06,05,07,08,09}.jpg
xcrun simctl spawn "$SIM" defaults write com.apple.Preferences DidShowContinuousPathIntroduction -bool true
TEST_RUNNER_SNAPS=$PWD/build/ways-light TEST_RUNNER_LOOK=light xcodebuild test-without-building \
  -project Stillway.xcodeproj -scheme Stillway -destination "id=$SIM" -derivedDataPath build \
  -only-testing:StillwayUITests/JourneyTests -parallel-testing-enabled NO
```
Erase before each run: the tests tap the newest photos, and a film saved last time would be among them. For dark, write `dark` in all three places. For the smallest iPhone, create a second simulator with `"iPhone SE (3rd generation)"` and use its ID for the same build and steps.

Pictures of all 81 screens (close to half an hour on GitHub):
```
scripts/screenshots.sh build/Build/Products/Debug-iphonesimulator/Stillway.app build/shots "$SIM"
```
The scripts leave `shots/`, `result/` and `*.log` in the folder. Don't commit them. Running all tests with Cmd-U also starts the service walks, which fail unless `python3 scripts/standin.py 8787` is running and the app may reach it; `scripts/tests.sh` takes care of both.

### Only for GitHub's Macs
- `scripts/bench.sh` and `scripts/hand.sh`. Don't run them on your Mac.
- `scripts/tests.sh ways`: it erases the simulator, tries to hand its pictures to GitHub and then deletes them. Use the commands above.

### Where things are

| To change | Go to |
|---|---|
| Words on a screen | That screen's file in `Stillway/Screens`. Search `StillwayUITests` for the same words; the tests look for some of them |
| First screen, Home | `Screens/Welcome.swift`, `Screens/Home.swift` |
| The steps story, photos, film, and the making page | `Screens/Plan.swift`, `App/Making.swift`; their order is in the Kit's `Film.swift` |
| Script, photos or voice as a start | `Screens/Starts.swift` |
| The film page; one scene | `Screens/FilmPage.swift`; `Screens/ScenePage.swift` |
| Voice, words, music, captions, colors, titles | `Screens/Tools.swift` |
| Saving and sharing | `Screens/Finish.swift`, `Engine/FilmMaker.swift` |
| All films, people, places, search, trash | `Screens/Library.swift` |
| Settings, paid services, spending | `Screens/Settings.swift` |
| Colors, letters, buttons, rows | `Design/Look.swift` |
| The light from the black button, photo cards | `Design/Beam.swift` |
| What a film looks like: movement, captions, titles | `Engine/Stage.swift`; it draws both the film you watch and the one you save |
| Voices, recording, bringing photos in | `Engine/Speaker.swift`, `Listener.swift`, `PhotosIn.swift` |
| What "make it warmer" and other typed changes do | Kit: `Asker.swift` |
| The questions and scenes for an idea | Kit: `StoryShapes.swift`, `IdeaReader.swift`, `PlanMaker.swift` |
| Timing and caption lines | Kit: `Timing.swift` |
| Paid services; prices and limits | Kit: `Services.swift`; `Wallet.swift`, `Quote.swift` |
| A new screen | `Route` in `App/Studio.swift`, `Go` in `App/StillwayApp.swift`, its view in `Screens`, a line in `scripts/screens.txt` |

"Kit" is `Packages/StillwayKit/Sources/StillwayKit`: the thinking, without screens. Put rules there and test them there. New files in the app's folders join the Xcode project by themselves.

## 3. Rules

**Words and flow**
- No jargon. Show only words a person needs, and write them the way people talk. The app says "code", not "API key".
- Someone who has never seen the app knows on every screen what it is and what to do next.
- One clear next step per screen: the black button. Extras sit under *More choices* or *More ways to start*.
- Say what will happen before it happens. A film without words says so before it's made.

**Look** (approved by Krishna)
- White, near-black and greys. Light headlines with a grey second line, thin lines, small dots, black pill buttons. The photos bring the color.
- Orange: this will change. Blue: you are here. Green: finished. No other use, no other colors, no purple.
- The black button is a projector: its light falls on exactly what pressing it will make or change.
- Use the colors and letters in `Look.swift`. Check light, dark, the smallest iPhone and large text.

**Money and privacy**
- Nothing is bought or sent to a paid service without the person's press, after they see the price.
- The app keeps working without any account.
- No keys, passwords or private data in this repository. It is public.
- Tests use the stand-in, never a real service.
- The people in the example photos are real models. Never change their faces or bodies.

**GitHub's Macs are off** since December 30, 2026, until Krishna says to go on. Both files in `.github/workflows` have `if: false &&` on their Mac job; leave it there. Pushing is safe: only the Linux test of the Kit runs. When Krishna says so: take out `false &&` in both files and push a commit with `[bench] [build] [everything]` in its first line.

## 4. What to do next, in order
1. Build in Xcode and fix any error from fixes 4 to 10.
2. Run all tests above. If a test fails on words, check fixes 7 to 9 first.
3. Look at the places the fixes touched: the first screen; Home with an unfinished film; *More ways to start*; adding a few photos to an idea; adding a video; a question with a photo on the smallest iPhone; the making page; *Warmer colors* on the film page in dark.
4. Run the journeys on the smallest iPhone in dark, and read every screen.
5. Run it on a real iPhone: make a film from your own photos, record your voice, try Apple's writer, save to Photos. Build the Release version too.
6. Listen to the music, the sounds and the example's voice, with headphones and without.
7. Check the license of each photo in the example film (`CREDITS.md`) before anyone else gets the app.
8. Try one paid service with your own account and a small limit, if you want that in the first version.
9. Prepare the App Store: team and app name, screenshots, description, a privacy policy page and a support page (neither exists yet), and the privacy answers.
