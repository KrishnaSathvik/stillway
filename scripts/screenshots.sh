#!/bin/bash
# Opens the built app in the iPhone simulator and takes a picture of each screen in scripts/screens.txt, light and dark.
# Usage: scripts/screenshots.sh <Stillway.app> <output folder> <simulator id>
set -euo pipefail
app="$1"; out="$2"; sim="$3"; id=com.krishnasathvik.stillway; here=$(cd "$(dirname "$0")/.." && pwd)
only=$(sed -nE 's/.*\[only ([^]]+)\].*/\1/p' <<< "${MESSAGE:-}" | head -1 || true)
mkdir -p "$out"
# On GitHub's Mac each part is handed over as soon as it's there.
give() { [ -n "${GITHUB_ACTIONS:-}" ] || return 0; for f in "$out"/*.png; do [ -f "$f" ] && sips -s format jpeg -s formatOptions 82 "$f" --out "${f%.png}.jpg" > /dev/null && rm "$f"; done; mkdir -p "given"; "$here/scripts/hand.sh" "$out" "HANDED $1" || true; mv "$out"/*.jpg given/ 2>/dev/null || true; }
film=$(find "$HOME/Library/Developer/CoreSimulator/Devices/$sim/data/Containers/Data" -name example-smooth.mp4 2>/dev/null | head -1 || true)
if [ -n "$film" ] && [ -n "${GITHUB_ACTIONS:-}" ]; then mkdir -p film; mv "$film" film/; "$here/scripts/hand.sh" film "HANDED film" || true; fi
xcrun simctl bootstatus "$sim" -b > /dev/null
xcrun simctl spawn "$sim" defaults write com.apple.Preferences DidShowContinuousPathIntroduction -bool true || true # no keyboard lesson in the way
plutil -replace NSAppTransportSecurity -json '{"NSAllowsLocalNetworking":true}' "$app/Info.plist" # only in this copy, for the stand-in
xcrun simctl install "$sim" "$app"
xcrun simctl status_bar "$sim" override --time 9:41 --batteryState discharging --batteryLevel 100 --cellularBars 4 --wifiBars 3 --operatorName "" || true
python3 "$here/scripts/standin.py" 8787 > standin.log 2>&1 & stand=$!; trap 'kill $stand 2>/dev/null || true' EXIT
open() { xcrun simctl terminate "$sim" $id 2>/dev/null || true; xcrun simctl launch "$sim" $id -swRoot shots -swReset YES -swStandIn http://127.0.0.1:8787 -swFiles "$here/Demo" -swNoWriter YES -AppleLanguages "(en-US)" -AppleLocale en_US "$@" > /dev/null; }
xcrun simctl ui "$sim" appearance light; open -swOpen home; sleep 25
if ! xcrun simctl spawn "$sim" launchctl list | grep stillway > /dev/null; then
  echo "It closed by itself."; sleep 5; python3 "$here/scripts/crash.py"
  xcrun simctl spawn "$sim" log show --last 2m --style compact --predicate 'process == "Stillway" AND messageType >= 16' 2>/dev/null | tail -30 | cut -c1-400; exit 1
fi
for look in light dark; do
  xcrun simctl ui "$sim" appearance $look
  while IFS='|' read -r name wait args; do
    name=$(xargs <<< "$name"); [[ -z "$name" || "$name" == \#* ]] && continue
    [[ -n "$only" && ! "$name-$look" =~ $only ]] && continue
    (( SECONDS < 50 * 60 )) || { echo "No time left for $name"; continue; }
    eval "open $args"; sleep $((wait))
    xcrun simctl spawn "$sim" launchctl list | grep stillway > /dev/null || { echo "::error::$name closed by itself"; sleep 4; python3 "$here/scripts/crash.py" || true; }
    xcrun simctl io "$sim" screenshot "$out/$name-$look.png" > /dev/null 2>&1 || echo "no picture of $name"
  done < "$here/scripts/screens.txt"
  give $look
done
# The same screens with the large text some people use.
if [[ -z "$only" || "$only" == *large* ]]; then
  xcrun simctl ui "$sim" appearance light; xcrun simctl ui "$sim" content_size accessibility-medium
  while IFS='|' read -r name wait args; do
    name=$(xargs <<< "$name"); [[ "$name" =~ ^(01|03|04|07|11|13|14|16|18|19|28|55)- ]] || continue
    [[ -n "$only" && ! "large-$name" =~ $only ]] && continue
    eval "open $args"; sleep $((wait)); xcrun simctl io "$sim" screenshot "$out/large-$name.png" > /dev/null 2>&1 || true
  done < "$here/scripts/screens.txt"
  xcrun simctl ui "$sim" content_size large; give large
fi
xcrun simctl spawn "$sim" log show --last 30m --predicate 'process == "Stillway" AND messageType >= 16' --style compact 2>/dev/null | grep -v "CoreAudio\|com.apple" | tail -40 | cut -c1-300 > "$out/log.txt" || true
tail -5 standin.log || true
