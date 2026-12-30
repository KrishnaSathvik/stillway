#!/bin/bash
# See .github/workflows/bench.yml. A round waits for a commit it hasn't built, builds it, and writes what's
# wrong as a check on that commit, which can be read while the job is still going.
R="repos/$GITHUB_REPOSITORY"
note() { # name, text from the pipe: shows up as a check on the commit
  python3 -c "import sys,json;print(json.dumps({'name':sys.argv[1],'head_sha':sys.argv[2],'status':'completed','conclusion':'neutral','output':{'title':sys.argv[1],'summary':'From the Mac','text':sys.stdin.read()[:60000] or '-'}}))" "$1" "$(git rev-parse HEAD)" | gh api "$R/check-runs" --input - --jq .id || echo "note failed"; }
hand() { scripts/hand.sh "$1" "Round files"; } # goes into the repository's store in pieces
small() { (cd "$1" && for f in $(ls *.png 2>/dev/null); do sips -s format jpeg -s formatOptions 82 "$f" --out "${f%.png}.jpg" > /dev/null; rm "$f"; done); }
case $1 in
start)
  sudo xcode-select -s "$(ls -d /Applications/Xcode_26*.app | sort -V | tail -1)"; xcodebuild -version
  runtime=$(xcrun simctl list runtimes -j | jq -r '[.runtimes[]|select(.platform=="iOS" and .isAvailable and (.version|startswith("26")))]|last.identifier')
  sim=$(xcrun simctl create Stillway com.apple.CoreSimulator.SimDeviceType.iPhone-17 "$runtime"); echo "SIM=$sim" >> "$GITHUB_ENV"; xcrun simctl boot "$sim"; echo none > .git/built
  # The smallest iPhone that runs iOS 26, to see that everything fits.
  for t in iPhone-SE-3rd-generation iPhone-13-mini iPhone-16e; do small=$(xcrun simctl create Small com.apple.CoreSimulator.SimDeviceType.$t "$runtime" 2>/dev/null) && { echo "small: $t"; echo "SMALL=$small" >> "$GITHUB_ENV"; break; }; done
  # The work is asked for on two kinds of Mac. The one that begins first does it, the other goes home.
  first=$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID/jobs" --jq '[.jobs[]|select(.status=="in_progress")]|sort_by(.started_at)|first|.name'); [[ -z "$first" || "$first" == *"($ON)"* ]] || { echo "$first is on it."; touch .git/over; };;
round)
  [ -f .git/over ] && exit 0
  # Whatever the last round made and didn't hand over yet.
  for d in given shots; do [ -n "$(ls $d 2>/dev/null)" ] && scripts/hand.sh $d "HANDED $d" && rm -rf $d; done
  for i in $(seq 330); do
    git fetch -q origin "$BRANCH" 2>/dev/null; 
    if [ "${LANE:-main}" = tests ]; then mine='\[tests\]|\[ways|\[everything\]|\[stop all\]'; else mine='\[bench\]|\[everything\]|\[build\]|\[pictures\]|\[release\]|\[film\]|\[tests here\]|\[ways here|\[stop\]|\[stop all\]'; fi
    # The newest commit that's meant for this Mac and that it hasn't done.
    new=$(git log -12 --format='%H %s' FETCH_HEAD | grep -E "$mine" | head -1 | cut -d' ' -f1); [ -n "$new" ] && message=$(git log -1 --format=%B $new) && ! grep -q "$new" .git/built && break
    [ $i = 330 ] && { echo "Nobody needs this Mac any more."; touch .git/over; exit 0; }
    sleep 12
  done
  # Another Mac took over, or the work is done.
  [[ "$message" == *"[stop"* ]] && { touch .git/over; exit 0; }
  # A phone that went missing is made again.
  if ! xcrun simctl list devices | grep "$SIM" | grep -qv unavailable; then
    runtime=$(xcrun simctl list runtimes -j | jq -r '[.runtimes[]|select(.platform=="iOS" and .isAvailable and (.version|startswith("26")))]|last.identifier')
    SIM=$(xcrun simctl create Stillway com.apple.CoreSimulator.SimDeviceType.iPhone-17 "$runtime"); echo "SIM=$SIM" >> "$GITHUB_ENV"; xcrun simctl boot "$SIM"
    SMALL=$(xcrun simctl create Small com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation "$runtime"); echo "SMALL=$SMALL" >> "$GITHUB_ENV"; export SIM SMALL; echo "New phones: $SIM $SMALL"
  fi
  git checkout -qf $new; echo $new >> .git/built; export MESSAGE="$message"; echo "${new:0:7} $message" | head -1
  xcodebuild build-for-testing -project Stillway.xcodeproj -scheme Stillway -destination "id=$SIM" -derivedDataPath build -IDEBuildingContinueBuildingAfterErrors=YES ENABLE_DEBUG_DYLIB=NO CODE_SIGNING_ALLOWED=NO > build.log 2>&1 && ok=1 || ok=0
  if [ $ok = 0 ]; then
    grep -E "error:|^ld: |^Undefined|referenced from" -A1 build.log | grep -vE '^--$' | sed "s#$PWD/##g" | cut -c1-330 | awk '!seen[$0]++' | head -150 | note "Round $2 ${new:0:7} FAILED"; grep -E "error:" build.log | sed "s#$PWD/##g" | awk '!seen[$0]++' | head -300; exit 0
  fi
  { echo "It builds."; grep -E "(Stillway|Packages)/.*warning:" build.log | sed "s#$PWD/##g" | sort -u | cut -c1-240 | head -25; } | note "Round $2 ${new:0:7} BUILT"
  mine() { [[ "$message" == *"[$1 here"* ]] && [ "${LANE:-main}" = main ] || { [[ "$message" == *"[$1"* && "$message" != *"[$1 here"* ]] && [ "${LANE:-main}" = tests ]; }; }
  # [split]: two Macs share the work. One walks the journeys, the other does everything else.
  half() { [[ "$message" != *"[split]"* ]] || { [ "$1" = ways ] && [ "$ON" != macos-26 ]; } || { [ "$1" = rest ] && [ "$ON" = macos-26 ]; }; }
  if mine tests && half rest; then
    rm -rf shots; for part in films walks services; do scripts/tests.sh $part > tests-$part.txt 2>&1; tail -60 tests-$part.txt | cut -c1-420 | note "Round $2 TESTS $part"; cat tests-$part.txt; done; hand shots | note "Round $2 FILES"
  fi
  # [ways light small]: the journeys, on those phones and looks.
  w=$(sed -nE 's/.*\[ways( here)? ?([^]]*)\].*/\2/p' <<< "$message" | head -1); if mine ways && half ways; then
    for l in ${w:-light small dark small-dark}; do
      # A newer version is waiting: no point in finishing with this one. [whole] means finish anyway.
      if [ -n "${began:-}" ] && [[ "$message" != *"[whole]"* ]]; then git fetch -q origin "$BRANCH"; n=$(git log -12 --format='%H %s' FETCH_HEAD | grep -E '\[ways|\[build\]|\[tests' | head -1 | cut -d' ' -f1); [ "$n" != "$new" ] && break; fi; began=1
      rm -rf shots; scripts/tests.sh ways $l > tests-ways.txt 2>&1; tail -110 tests-ways.txt | cut -c1-300 | note "Round $2 WAYS $l"; done
  fi
  if [[ "$message" == *"[pictures]"* && "${LANE:-main}" = main ]] && half rest; then rm -rf shots; scripts/screenshots.sh build/Build/Products/Debug-iphonesimulator/Stillway.app shots "$SIM" > shots-out.txt 2>&1; tail -25 shots-out.txt | cut -c1-900 | note "Round $2 PICTURES"; cat shots-out.txt; small shots; hand shots | note "Round $2 FILES"; fi
  if [[ "$message" == *"[film]"* ]]; then
    # The example film itself, smooth, to look at.
    rm -rf shots; MESSAGE= scripts/tests.sh smooth > tests-smooth.txt 2>&1; tail -20 tests-smooth.txt | cut -c1-420 | note "Round $2 FILM"; rm -f shots/*.txt; hand shots | note "Round $2 FILES"
  fi
  if [[ "$message" == *"[release]"* && "${LANE:-main}" = main ]] && half rest; then
    # The version people would get: for a real iPhone, without the test states, not signed.
    xcodebuild build -project Stillway.xcodeproj -scheme Stillway -configuration Release -destination "generic/platform=iOS" -derivedDataPath release CODE_SIGNING_ALLOWED=NO > release.log 2>&1 && r="It builds for a real iPhone." || r="FAILED"
    app=$(find release -name Stillway.app -type d | head -1); { echo "$r"; du -sh "$app"; ls "$app" | head -60; echo "test words inside: $(strings "$app/Stillway" | grep -c "swDemo\|swOpen\|swStandIn")"; grep "error:" release.log | head -20; } | note "Round $2 RELEASE"
  fi
  # [everything]: all that's left to check on one version. However many Macs are up, each takes a part nobody has taken yet.
  if [[ "$message" == *"[everything]"* ]]; then
    take() { [[ "$message" == *"[had $1]"* ]] && return 1 # done already, on the same app
      gh api "$R/commits/$new/check-runs?per_page=100" --jq '.check_runs[].name' > taken.txt 2>/dev/null; grep -qx "TAKEN $1" taken.txt && return 1; echo "$ON" | note "TAKEN $1"; }
    for p in "ways light" pictures films "ways small" walks "ways dark" services "ways small-dark" release; do
      git fetch -q origin "$BRANCH"; n=$(git log -12 --format='%H %s' FETCH_HEAD | grep -F '[everything]' | head -1 | cut -d' ' -f1); [ "$n" != "$new" ] && break
      take "$p" || continue
      xcrun simctl ui "$SIM" appearance light; rm -rf shots
      case $p in
      ways*) scripts/tests.sh $p > part.txt 2>&1; tail -110 part.txt | cut -c1-300 | note "WAYS ${p#ways }";;
      films|walks|services) MESSAGE= scripts/tests.sh $p > part.txt 2>&1; tail -60 part.txt | cut -c1-420 | note "TESTS $p"; hand shots | note "FILES $p";;
      pictures) MESSAGE="[pictures]" scripts/screenshots.sh build/Build/Products/Debug-iphonesimulator/Stillway.app shots "$SIM" > part.txt 2>&1; tail -25 part.txt | cut -c1-900 | note PICTURES; small shots; hand shots | note "FILES pictures";;
      release) xcodebuild build -project Stillway.xcodeproj -scheme Stillway -configuration Release -destination "generic/platform=iOS" -derivedDataPath release CODE_SIGNING_ALLOWED=NO > release.log 2>&1 && r="It builds for a real iPhone." || r="FAILED"
        app=$(find release -name Stillway.app -type d | head -1); { echo "$r"; du -sh "$app"; echo "test words inside: $(strings "$app/Stillway" | grep -c "swDemo\|swOpen\|swStandIn")"; grep "error:" release.log | head -20; } | note RELEASE;;
      esac; rm -rf shots
    done
  fi
  exit 0;;
esac
exit 0
