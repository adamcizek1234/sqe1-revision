#!/bin/bash
# Releases an update: mac/release.sh 1.0.1 "What changed"
set -euo pipefail
cd "$(dirname "$0")/.."; . mac/config.sh
[ $# -eq 2 ] || { echo 'Usage: mac/release.sh <version> "<what changed>"'; exit 1; }
[[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Version must look like 1.0.1"; exit 1; }
[ -f "$KEY" ] || { echo "No signing key at $KEY"; exit 1; }
sed -i '' "s/^VERSION=.*/VERSION=$1/; s/^BUILD=.*/BUILD=$((BUILD + 1))/" mac/config.sh
mac/build.sh
git add -A; git commit -qm "Version $1" ${COMMIT_TRAILER:+-m "$COMMIT_TRAILER"}; git push -q
gh release create "v$1" dist/SQE1-Revision.dmg dist/index.html dist/update.json --repo "$REPO" --title "Version $1" --notes "$2" --latest
