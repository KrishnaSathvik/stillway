#!/bin/bash
# One part of the tests on one simulator: films (the film maker), walks (through the app) or services (against the stand-in).
part=${1:-films}; each=300; app=build/Build/Products/Debug-iphonesimulator/Stillway.app; id=com.krishnasathvik.stillway
case $part in films) only=StillwayTests; most=3300; each=900;; walks) only=StillwayUITests/WalkTests; most=1500;; services) only=StillwayUITests/ServiceWalkTests; most=700;; smooth) only='StillwayTests/FilmTests/theExampleSmooth()'; most=3000; each=2900; export TEST_RUNNER_SMOOTH=1;; esac
said=$(sed -nE 's/.*\[only ([^]]+)\].*/\1/p' <<< "${MESSAGE:-}" | head -1); [ -n "$said" ] && { [[ "$said" == "$only"* ]] && only=$said || { echo "Not asked for."; exit 0; }; }
plutil -replace NSAppTransportSecurity -json '{"NSAllowsLocalNetworking":true}' $app/Info.plist
python3 scripts/standin.py 8787 > standin.log 2>&1 & stand=$!; trap 'kill $stand 2>/dev/null' EXIT
xcrun simctl bootstatus "$SIM" -b > /dev/null
xcrun simctl spawn "$SIM" defaults write com.apple.Preferences DidShowContinuousPathIntroduction -bool true || true # no keyboard lesson in the way
mkdir -p shots; rm -rf result
[ "$part" = smooth ] && [ -d given ] && { ls given | wc -l; scripts/hand.sh given "HANDED given"; }
xcodebuild test-without-building -project Stillway.xcodeproj -scheme Stillway -destination "id=$SIM" -derivedDataPath build -only-testing:"$only" -parallel-testing-enabled NO -test-timeouts-enabled YES -default-test-execution-time-allowance $each -maximum-test-execution-time-allowance $each -resultBundlePath result > tests.log 2>&1 & run=$!
for i in $(seq $((most / 5))); do kill -0 $run 2>/dev/null || break; sleep 5; done
if kill -0 $run 2>/dev/null; then echo "Still going after $most seconds, so it was stopped. The last lines:"; tail -5 tests.log | cut -c1-300; kill $run; sleep 3; kill -9 $run 2>/dev/null; ok=1; else wait $run; ok=$?; fi
grep -E "Test Case.*(passed|failed)|✔|✘|error:|Executed|Fatal" tests.log | cut -c1-600 | tail -60
python3 scripts/crash.py
film=$(sed -nE 's/^FILM (.*)$/\1/p' tests.log | tail -1); [ -n "$film" ] && [ -f "$film" ] && cp "$film" shots/example.mp4
cp tests.log shots/tests-$part.txt
exit $ok
