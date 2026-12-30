# What isn't in the iPhone app, and why

Everything here was in the full feature list. Nothing in the app points to any of it: no grey buttons, no "coming soon".

## Doesn't fit a phone, or needs a server
- **Sharing work between devices, team spaces, public project links, outside access for other programs.** These need accounts and a server. Films stay on the iPhone; a finished film goes anywhere through Share.
- **Making things overnight or on a schedule.** iOS doesn't let an app work for hours in the background.
- **Picture inside a picture, masks, green screen, several video tracks, keyframes.** Desktop editing tools. On a phone they would bury the parts people use.
- **WebM, GIF, MOV, bit rate and frame rate settings.** Films are saved as MP4, which plays everywhere, in three qualities up to 4K. Captions can be saved as an SRT file.
- **21:9 and 4:3.** Wide, tall, square and 4:5 are there.

## Needs a paid service that isn't connected to Stillway yet
- **PixVerse, Seedance, Veo** and choosing between models. One good choice per job: fal.ai for pictures and motion, OpenAI for pictures, ElevenLabs for voices. More can be added in `Services.swift` without changing the screens.
- **People who talk with moving lips, turning a real film into a cartoon, translated voices, music made to order, 3D and character sheets.** They cost much more per minute and need their own checks before anyone should pay for them.
- **Taking noise and echo out of a recording, steadying shaky clips, removing or replacing things in a photo.** The Photos app does most of this already.

- **Words written by OpenAI on iPhones without Apple's own writer, and sounds made from a description.** The connection is written and tested against the stand-in, but no screen uses it yet.

## Can't be promised
- **Finding every wrong hand, face or prop in made pictures.** "Check it over" looks for what can be known for certain: empty scenes, a voice that rushes, clips that end too soon, the same photo twice, missing captions, the wrong length.

## Left for later because the first version is clearer without it
- Charts, maps and counters. Speakers told apart in one recording. Slide decks (scripts from PDF, Word and text files work; anything else can be pasted). A shared library of all photos across films (search finds scenes in every film). Folders (there are series and stars).
