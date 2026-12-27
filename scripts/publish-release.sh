#!/bin/zsh
# Builds, signs and publishes one release. Installed copies offer it within the hour.
set -euo pipefail
cd "${0:A:h:h}"
if (( $# != 3 )) || [[ ! -s "$3" ]]; then print -u2 'Usage: scripts/publish-release.sh VERSION BUILD NOTES.md'; exit 1; fi
if [[ -n "$(git status --porcelain)" ]]; then print -u2 'Commit your changes first, so the release matches a commit.'; exit 1; fi
source scripts/signing-configuration.sh
kumqo_load_signing_configuration
kumqo_require_release_signing
repository=$(plutil -extract PublicRepository raw -expect string -o - Configuration/Updates.plist)
# Sparkle compares build numbers; one that is not higher would never be offered.
if previous=$(gh release download --repo "$repository" --pattern appcast.xml --output - 2>/dev/null); then
  check=$(mktemp); trap 'rm -f "$check"' EXIT; print -r -- "$previous" > "$check"
  python3 scripts/validate-update-feed.py "$check" "$2" --must-be-newer
fi
scripts/prepare-public-release.sh "$1" "$2"
gh release create "v$1-$2" --repo "$repository" --title "Kumqo $1" --notes-file "$3" "build/public-upload-$1-$2"/*
