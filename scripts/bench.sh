#!/bin/bash
# See .github/workflows/bench.yml. A round waits for a commit it hasn't built, builds it, and writes what's wrong
# as notes on the run, because those can be read while the job is still going.
note() { python3 -c "
import sys
t=sys.stdin.read(); n=int(sys.argv[2])
for k in range(0,min(len(t),n*4*14000),14000):
    print('::notice title='+sys.argv[1]+' '+str(k//14000+1)+'::'+t[k:k+14000].replace('%','%25').replace('\r','').replace('\n','%0A'))" "$1" 1; }
case $1 in
start)
  sudo xcode-select -s "$(ls -d /Applications/Xcode_26*.app | sort -V | tail -1)"; xcodebuild -version
  runtime=$(xcrun simctl list runtimes -j | jq -r '[.runtimes[]|select(.platform=="iOS" and .isAvailable and (.version|startswith("26")))]|last.identifier')
  sim=$(xcrun simctl create Stillway com.apple.CoreSimulator.SimDeviceType.iPhone-17 "$runtime"); echo "SIM=$sim" >> "$GITHUB_ENV"; xcrun simctl boot "$sim"; echo none > .git/built
  # The work is asked for on two kinds of Mac. The one that begins first does it, the other goes home.
  first=$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID/jobs" --jq '[.jobs[]|select(.status=="in_progress")]|sort_by(.started_at)|first|.name'); [[ -z "$first" || "$first" == *"$ON"* ]] || { echo "$first is on it."; touch .git/over; };;
round)
  [ -f .git/over ] && exit 0
  for i in $(seq 100); do
    git fetch -q origin "$BRANCH" 2>/dev/null; new=$(git rev-parse FETCH_HEAD); message=$(git log -1 --format=%B $new)
    [ "$new" != "$(cat .git/built)" ] && [[ "$message" == *"[bench]"* || "$message" == *"[build]"* || "$message" == *"[pictures]"* || "$message" == *"[tests]"* || "$message" == *"[stop]"* ]] && break
    [ $i = 100 ] && { echo "Nobody needs this Mac any more."; touch .git/over; exit 0; }
    sleep 12
  done
  # Another Mac took over, or the work is done.
  [[ "$message" == *"[stop]"* ]] && { touch .git/over; exit 0; }
  git checkout -qf $new; echo $new > .git/built; export MESSAGE="$message"; echo "${new:0:7} $message" | head -1
  xcodebuild build-for-testing -project Stillway.xcodeproj -scheme Stillway -destination "id=$SIM" -derivedDataPath build -IDEBuildingContinueBuildingAfterErrors=YES ENABLE_DEBUG_DYLIB=NO CODE_SIGNING_ALLOWED=NO > build.log 2>&1 && ok=1 || ok=0
  if [ $ok = 0 ]; then
    grep -E "error:|^ld: |^Undefined|referenced from" -A1 build.log | grep -vE '^--$' | sed "s#$PWD/##g" | cut -c1-330 | awk '!seen[$0]++' | head -150 | note "Round $2 ${new:0:7} FAILED"; grep -E "error:" build.log | sed "s#$PWD/##g" | awk '!seen[$0]++' | head -300; exit 0
  fi
  { echo "It builds."; grep -E "(Stillway|Packages)/.*warning:" build.log | sed "s#$PWD/##g" | sort -u | cut -c1-240 | head -25; } | note "Round $2 ${new:0:7} BUILT"
  if [[ "$message" == *"[tests]"* ]]; then scripts/tests.sh > tests-out.txt 2>&1; tail -60 tests-out.txt | cut -c1-420 | note "Round $2 TESTS"; cat tests-out.txt; mkdir -p all; cp shots/*.mp4 shots/tests.txt all/ 2>/dev/null; fi
  if [[ "$message" == *"[pictures]"* ]]; then rm -rf shots; scripts/screenshots.sh build/Build/Products/Debug-iphonesimulator/Stillway.app shots "$SIM" > shots-out.txt 2>&1; tail -25 shots-out.txt | cut -c1-900 | note "Round $2 PICTURES"; cat shots-out.txt; mkdir -p all; cp shots/* all/ 2>/dev/null; touch .git/over; fi
  exit 0;;
hand-over)
  mkdir -p all; cd all; for f in $(ls *.png 2>/dev/null); do sips -s format jpeg -s formatOptions 82 "$f" --out "${f%.png}.jpg" > /dev/null; done
  tar -cf - $(ls *.jpg *.txt *.mp4 2>/dev/null) | base64 -b 3000 | sed 's/^/SHOT:/';;
esac
exit 0
