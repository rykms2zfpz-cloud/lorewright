#!/bin/zsh
# Pushes the code and publishes a GitHub release that installed copies download automatically.
# Uses the GitHub CLI's own sign-in (`gh auth login`); no token is handled here.
set -e
cd "$(dirname "$0")"
REPO="${REPO:-rykms2zfpz-cloud/lorewright}"
VERSION="$(tr -d ' \n' < VERSION)"
ZIP="build/Lorewright-$VERSION.zip"; DMG="build/Lorewright-$VERSION.dmg"
GH="${GH:-$(command -v gh || echo "$HOME/.local/bin/gh")}"
[[ -x "$GH" ]] || { echo "gh (GitHub CLI) not found. Install it or set GH=/path/to/gh"; exit 1; }
"$GH" auth status >/dev/null 2>&1 || { echo "Run 'gh auth login' first."; exit 1; }

# Create the repository if it does not exist (private unless PRIVATE=0).
if ! "$GH" repo view "$REPO" >/dev/null 2>&1; then
  VIS=--private; [[ "$PRIVATE" == "0" ]] && VIS=--public
  "$GH" repo create "$REPO" $VIS --description "Lorewright: plan a fantasy web novel with Claude" >/dev/null
  echo "Created $REPO"
fi

[[ -d .git ]] || git init -q -b main
git add -A && (git diff --cached --quiet || git commit -q -m "Lorewright $VERSION")
git -c credential.helper= -c "credential.helper=!$GH auth git-credential" push -q "https://github.com/$REPO.git" HEAD:main
echo "Pushed code to $REPO"

NOTES="${NOTES:-Lorewright $VERSION}"
"$GH" release create "v$VERSION" "$ZIP" "$DMG" --repo "$REPO" --target "$(git rev-parse HEAD)" --title "Lorewright $VERSION" --notes "$NOTES"
echo "Published v$VERSION. Installed copies pick it up automatically (or via Lorewright > Check for Updates)."
