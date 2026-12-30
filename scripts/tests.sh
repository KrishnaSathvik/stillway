#!/bin/bash
# One part of the tests on one simulator: films (the film maker), walks (through the app), services (against the stand-in)
# or ways (the journeys of a new person; the second word says which phone and look: light, dark, small, small-dark).
part=${1:-films}; each=300; app=build/Build/Products/Debug-iphonesimulator/Stillway.app; id=com.krishnasathvik.stillway
case $part in films) only=StillwayTests; most=3300; each=900;; walks) only=StillwayUITests/WalkTests; most=1500;; ways) only=StillwayUITests/JourneyTests; most=3300; each=900;; services) only=StillwayUITests/ServiceWalkTests; most=700;; smooth) only='StillwayTests/FilmTests/theExampleSmooth()'; most=3000; each=2900; export TEST_RUNNER_SMOOTH=1;; esac
said=$(sed -nE 's/.*\[only ([^]]+)\].*/\1/p' <<< "${MESSAGE:-}" | head -1); [ -n "$said" ] && { [[ "$said" == "$only"* ]] && only=$said || { echo "Not asked for."; exit 0; }; }
plutil -replace NSAppTransportSecurity -json '{"NSAllowsLocalNetworking":true}' $app/Info.plist
python3 scripts/standin.py 8787 > standin.log 2>&1 & stand=$!; trap 'kill $stand 2>/dev/null' EXIT
look=${2:-light}; if [[ "$look" == small* ]]; then
  # The smallest iPhone that runs iOS 26.
  [ -z "${SMALL:-}" ] && SMALL=$(cat .git/small 2>/dev/null)
  if [ -z "$SMALL" ]; then rt=$(xcrun simctl list runtimes -j | jq -r '[.runtimes[]|select(.platform=="iOS" and .isAvailable and (.version|startswith("26")))]|last.identifier'); for t in iPhone-SE-3rd-generation iPhone-13-mini iPhone-16e; do SMALL=$(xcrun simctl create Small com.apple.CoreSimulator.SimDeviceType.$t "$rt" 2>/dev/null) && break; done; echo "$SMALL" > .git/small; fi
  SIM=$SMALL
fi
# A new person has a new phone: nothing in Photos but the photos below.
[ $part = ways ] && { xcrun simctl shutdown "$SIM" 2>/dev/null; xcrun simctl erase "$SIM"; rm -f .git/photos-$SIM; }
xcrun simctl boot "$SIM" 2>/dev/null; xcrun simctl bootstatus "$SIM" -b > /dev/null
if [ $part = ways ]; then
  [[ "$look" == *dark ]] && c=dark || c=light; xcrun simctl ui "$SIM" appearance $c
  xcrun simctl status_bar "$SIM" override --time 9:41 --batteryState discharging --batteryLevel 100 --cellularBars 4 --wifiBars 3 --operatorName "" || true
  [ -f .git/photos-$SIM ] || { xcrun simctl addmedia "$SIM" Demo/geyser.jpg Demo/lake.jpg Stillway/Resources/Example/scene-{01,02,11,12,06,05,07,08,09}.jpg && touch .git/photos-$SIM; sleep 4; }
  export TEST_RUNNER_SNAPS=$PWD/ways-$look TEST_RUNNER_LOOK=$look
fi
xcrun simctl spawn "$SIM" defaults write com.apple.Preferences DidShowContinuousPathIntroduction -bool true || true # no keyboard lesson in the way
mkdir -p shots; rm -rf result
[ "$part" = smooth ] && [ -d given ] && { ls given | wc -l; scripts/hand.sh given "HANDED given"; }
xcodebuild test-without-building -project Stillway.xcodeproj -scheme Stillway -destination "id=$SIM" -derivedDataPath build -only-testing:"$only" -parallel-testing-enabled NO -test-timeouts-enabled YES -default-test-execution-time-allowance $each -maximum-test-execution-time-allowance $each -resultBundlePath result > tests.log 2>&1 & run=$!
for i in $(seq $((most / 5))); do kill -0 $run 2>/dev/null || break; sleep 5; done
if kill -0 $run 2>/dev/null; then echo "Still going after $most seconds, so it was stopped. The last lines:"; tail -5 tests.log | cut -c1-300; kill $run; sleep 3; kill -9 $run 2>/dev/null; ok=1; else wait $run; ok=$?; fi
grep -E "Test Case.*(passed|failed)|✔|✘|error:|Executed|Fatal" tests.log | cut -c1-600 | tail -60
python3 scripts/crash.py
film=$(sed -nE 's/^FILM (.*)$/\1/p' tests.log | tail -1); [ -n "$film" ] && [ -f "$film" ] && cp "$film" shots/example.mp4
cp tests.log shots/tests-$part${2:+-$2}.txt; grep -E "^(PICKER|ISSUE)" tests.log; [ $part = ways ] && xcrun simctl spawn "$SIM" log show --last 30m --style compact --predicate 'eventMessage BEGINSWITH "BROUGHT"' 2>/dev/null | grep -o "BROUGHT.*" | head -30; grep -A60 "^STUCK" tests.log | grep -vE "Other, 0x|Window" | cut -c1-260 | head -${STUCK:-90}
if [ $part = ways ] && [ -d ways-$look ]; then for f in ways-$look/*.png; do sips -s format jpeg -s formatOptions 82 "$f" --out "${f%.png}.jpg" > /dev/null && rm "$f"; done; scripts/hand.sh ways-$look "HANDED ways-$look"; rm -rf ways-$look; fi
exit $ok
