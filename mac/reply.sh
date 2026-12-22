#!/bin/bash
# Answers a flagged question: mac/reply.sh <question id> review|fixed|ok "Optional short note"
# Anyone who flagged that question sees the answer the next time their app checks for updates. Replies are public.
set -euo pipefail
cd "$(dirname "$0")/.."
[ $# -ge 2 ] || { echo 'Usage: mac/reply.sh <question id> review|fixed|ok "note"'; exit 1; }
python3 - "$@" <<'P'
import json, sys, time, pathlib
i, status, note = sys.argv[1], sys.argv[2], (sys.argv[3:] or [""])[0]
if status not in ("review", "fixed", "ok"): sys.exit("Status must be review, fixed or ok")
if len(note) > 300: sys.exit("Keep the note under 300 characters")
if i not in pathlib.Path("index.html").read_text(): sys.exit(f"No question with the ID {i}. Run python3 build.py first if you have just added it.")
f = pathlib.Path("flags/replies.json"); d = json.loads(f.read_text())
d[i] = {"status": status, "note": note, "at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())}
f.write_text(json.dumps(d, indent=1, sort_keys=True, ensure_ascii=False) + "\n")
P
git add flags/replies.json; git commit -qm "Reply to flag on $1" ${COMMIT_TRAILER:+-m "$COMMIT_TRAILER"}; git push -q; echo "Replied."
