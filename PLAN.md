# Stillway for iPhone: the plan

Stillway turns a sentence, a script, photos, clips or a voice recording into a finished film you can still change.
Everything in this first version works on the phone, with no account and nothing to pay.

## The one idea in the design
The black button is a projector. Light runs from it to exactly what pressing it will make or change.
Orange marks what will change, blue is where you are, green means finished. Nothing else has a color; the photos do the rest.

## The journey
1. **First open.** One screen: what Stillway does, a finished example to watch, one button. No sign-up, no permission questions.
2. **Home.** One box: "What's your next film?" A sentence is enough. Script, Photos, Voice and Clips are other ways in. Length and shape sit under the box.
3. **The plan.** Every scene with a name, its words and its length. Free, and nothing is made yet. The button always names the next step: *Add photos*, then *Make the film*.
4. **Making.** The light moves from scene to scene. Each one turns green. It can be stopped, and a scene that fails says why and offers a way on.
5. **The film.** It plays. Under it all scenes at once, and one box: "Ask for a change." The scenes that would change light up before anything happens. Undo is always there.
6. **Save.** To Photos, to Files or straight to someone. Wide, tall, square, or a shorter cut.

## Screens
Start: first open, home, length and shape, ideas, script, photos, voice, clips.
Plan: plan, story, answer in your own words, order of scenes, one scene, movement, framing, trim, words on screen.
Making: progress, stopped, something went wrong.
Film: film page, a change before it happens, before and after, earlier versions, voice, record, say it right, words, music, captions, colors, titles, joins, check.
Finish: save, saving, saved, shorter cut, cover and description.
Library: all films, a series, next episode, people, one person, places, one place, search, trash.
Settings: settings, spending limits, what was spent, services, one service, permission to send, privacy, delete everything, copy your voice, about and credits.

## What runs on the phone
| Part | How |
|---|---|
| Story and scenes from a sentence | Apple's own language model on iPhone 15 Pro and later. On other iPhones, Stillway lays out the scenes and asks a few questions; your answers become the words. |
| A script into scenes | Built in. The words are kept exactly as written. |
| Speech into words | Apple's on-phone speech recognition |
| Reading the words aloud | The iPhone's voices, or your own recording |
| Changes in plain words | Built in. Apple's language model helps with unusual wording where the phone has it. |
| Movement on photos, joins, colors, titles, captions, music that steps back for the voice | Built in |
| Music | Made for Stillway by its own code. Files of your own work too. |

Needs iOS 26, because Apple's language model and the new speech recognition start there. iOS 26 runs on iPhone 11 and later.

## What needs a paid service
Pictures, moving pictures and voices made by AI. A person connects their own service in Settings: fal.ai, OpenAI or ElevenLabs.
The key stays in the iPhone's Keychain. The price shows before anything is made, limits stop it, and Stillway asks once per service before a photo or any words leave the phone (App Review rule 5.1.2).
Until a service is connected, scenes simply ask for a photo or a clip.

## Left out, and why
See `docs/LEFT-OUT.md`.

## How it is built
- `Packages/StillwayKit`: films, plans, timing, the change box, prices and limits, the services. No screens. Tested on Linux and Mac.
- `Stillway/Engine`: the film maker (pictures, movement, sound, captions) and the phone's voices, speech and photos.
- `Stillway/Screens`, `Stillway/Design`: SwiftUI.
- The film you watch and the film you save come from the same code, so they can't differ.
