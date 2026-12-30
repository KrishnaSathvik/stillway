#!/bin/bash
# hand.sh <folder> <name>: hands a folder over in pieces small enough for the repository's store, and writes down where they are
# as a check called <name> on this commit. No branch points at the pieces.
R="repos/$GITHUB_REPOSITORY"; t=$(mktemp -d); tar -cf - -C "$1" . | split -b 24m - "$t/part-"
for p in "$t"/part-*; do
  python3 -c "import sys,json,base64;print(json.dumps({'encoding':'base64','content':base64.b64encode(open(sys.argv[1],'rb').read()).decode()}))" "$p" > "$t/one.json"
  for try in 1 2 3; do sha=$(gh api "$R/git/blobs" --input "$t/one.json" --jq .sha) && [[ "$sha" =~ ^[0-9a-f]{40}$ ]] && break; sleep 3; done; echo "$sha"
done | tee "$t/list"
python3 -c "import sys,json;print(json.dumps({'name':sys.argv[1],'head_sha':sys.argv[2],'status':'completed','conclusion':'neutral','output':{'title':sys.argv[1],'summary':'From the Mac','text':open(sys.argv[3]).read() or '-'}}))" "$2" "$(git rev-parse HEAD)" "$t/list" | gh api "$R/check-runs" --input - --jq .id
rm -rf "$t"
