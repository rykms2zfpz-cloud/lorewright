#!/bin/zsh
# Pushes the code and publishes a GitHub release that installed copies download automatically.
# Needs a GitHub token with repo access: `gh auth login` (GitHub CLI) or  export GITHUB_TOKEN=...
set -e
cd "$(dirname "$0")"
REPO="${REPO:-rykms2zfpz-cloud/lorewright}"
VERSION="$(tr -d ' \n' < VERSION)"
ZIP="build/Lorewright-$VERSION.zip"; DMG="build/Lorewright-$VERSION.dmg"
GH="${GH:-$(command -v gh || true)}"
TOKEN="${GITHUB_TOKEN:-}"
[[ -z "$TOKEN" && -x "$GH" ]] && TOKEN="$("$GH" auth token 2>/dev/null || true)"
[[ -n "$TOKEN" ]] || { echo "No GitHub token. Run 'gh auth login' or 'export GITHUB_TOKEN=<token with repo scope>' and retry."; exit 1; }
api() { curl -sS -H "Authorization: Bearer $TOKEN" -H "Accept: application/vnd.github+json" "$@"; }

# Create the repository if it does not exist (private unless PRIVATE=0).
if [[ "$(api -o /dev/null -w '%{http_code}' https://api.github.com/repos/$REPO)" == "404" ]]; then
  OWNER_TYPE=$(api https://api.github.com/users/${REPO%%/*} | python3 -c "import sys,json;print(json.load(sys.stdin).get('type','User'))")
  URL=https://api.github.com/user/repos; [[ "$OWNER_TYPE" == "Organization" ]] && URL=https://api.github.com/orgs/${REPO%%/*}/repos
  PRIV=true; [[ "$PRIVATE" == "0" ]] && PRIV=false
  api -X POST $URL -d "{\"name\":\"${REPO##*/}\",\"private\":$PRIV,\"description\":\"Lorewright: plan a fantasy web novel with Claude\"}" >/dev/null
  echo "Created $REPO (private=$PRIV)"
fi

[[ -d .git ]] || { git init -q -b main; }
git add -A && (git diff --cached --quiet || git commit -q -m "Lorewright $VERSION")
git -c "http.extraheader=Authorization: Basic $(printf 'x-access-token:%s' "$TOKEN" | base64)" push -q "https://github.com/$REPO.git" HEAD:main --force-with-lease 2>/dev/null || \
git -c "http.extraheader=Authorization: Basic $(printf 'x-access-token:%s' "$TOKEN" | base64)" push -q "https://github.com/$REPO.git" HEAD:main
echo "Pushed code to $REPO"

NOTES="${NOTES:-Lorewright $VERSION}"
REL=$(api -X POST https://api.github.com/repos/$REPO/releases -d "$(python3 -c "import json,sys;print(json.dumps({'tag_name':'v$VERSION','name':'Lorewright $VERSION','body':sys.argv[1],'target_commitish':'main'}))" "$NOTES")")
UPLOAD=$(printf %s "$REL" | python3 -c "import sys,json;d=json.load(sys.stdin);print(d.get('upload_url','').split('{')[0])")
[[ -n "$UPLOAD" ]] || { echo "Release failed: $REL"; exit 1; }
for f in "$ZIP" "$DMG"; do
  api -X POST -H "Content-Type: application/octet-stream" --data-binary @"$f" "$UPLOAD?name=$(basename "$f")" >/dev/null && echo "Uploaded $(basename "$f")"
done
echo "Published v$VERSION. Installed copies pick it up automatically (or via Lorewright > Check for Updates)."
