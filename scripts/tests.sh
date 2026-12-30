#!/bin/bash
# Film maker tests, then walks through the app, on one simulator.
app=build/Build/Products/Debug-iphonesimulator/Stillway.app
plutil -replace NSAppTransportSecurity -json '{"NSAllowsLocalNetworking":true}' $app/Info.plist
python3 scripts/standin.py 8787 > standin.log 2>&1 & stand=$!; trap 'kill $stand 2>/dev/null' EXIT
only=$(sed -nE 's/.*\[only ([^]]+)\].*/\1/p' <<< "${MESSAGE:-}" | head -1)
xcrun simctl bootstatus "$SIM" -b > /dev/null
xcrun simctl spawn "$SIM" defaults write com.apple.Preferences DidShowContinuousPathIntroduction -bool true || true # no keyboard lesson in the way
mkdir -p shots
xcodebuild test-without-building -project Stillway.xcodeproj -scheme Stillway -destination "id=$SIM" -derivedDataPath build ${only:+-only-testing:$only} -resultBundlePath result > tests.log 2>&1 && ok=1 || ok=0
grep -E "Test Case.*(passed|failed)|✔|✘|error:|Executed|Fatal" tests.log | cut -c1-600 | tail -90
grep -E "✘|error:" tests.log | cut -c1-500 | head -9 | sed 's/^/::error::/'
python3 scripts/crash.py
film=$(sed -nE 's/^FILM (.*)$/\1/p' tests.log | tail -1); [ -n "$film" ] && [ -f "$film" ] && cp "$film" shots/example.mp4
cp tests.log shots/tests.txt
[ $ok = 1 ]
