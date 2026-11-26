#!/bin/zsh
# Publishes a new version: builds the app, creates a GitHub release with the zip,
# and updates the cask in arthurhsmelo/homebrew-tap.
# Usage: scripts/release.sh 1.1.0
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:?usage: scripts/release.sh <version>}"
REPO="arthurhsmelo/notes-bar"
TAP="arthurhsmelo/homebrew-tap"
ZIP="dist/NotesBar-${VERSION}.zip"

[[ -z "$(git status --porcelain)" ]] || { echo "Commit your changes first."; exit 1; }

./build-app.sh "$VERSION"
rm -f "$ZIP"
ditto -c -k --keepParent "dist/Notes Bar.app" "$ZIP"
SHA=$(shasum -a 256 "$ZIP" | awk '{print $1}')

git tag "v${VERSION}"
git push origin "v${VERSION}"
gh release create "v${VERSION}" "$ZIP" --repo "$REPO" --title "Notes Bar ${VERSION}" --generate-notes

TMP=$(mktemp -d)
gh repo clone "$TAP" "$TMP/tap" -- --quiet
CASK="$TMP/tap/Casks/notes-bar.rb"
sed -i '' -E "s/^  version \".*\"/  version \"${VERSION}\"/; s/^  sha256 \".*\"/  sha256 \"${SHA}\"/" "$CASK"
git -C "$TMP/tap" commit -qam "notes-bar ${VERSION}"
git -C "$TMP/tap" push -q
rm -rf "$TMP"

echo "Released ${VERSION}. Users update with: brew upgrade --cask notes-bar"
