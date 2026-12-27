#!/bin/zsh
# Run once. The private key stays in this Mac's Keychain; only the public half enters the repository.
# Back it up with generate_keys -x: installed copies accept no update signed with another key.
set -euo pipefail
cd "${0:A:h:h}"
configuration=Configuration/Updates.plist
account=${KUMQO_UPDATE_KEY_ACCOUNT:-kumqo-updates}
tool="$PWD/.build/artifacts/sparkle/Sparkle/bin/generate_keys"
if [[ ! -x "$tool" ]]; then swift package resolve; fi
if plutil -extract PublicEDKey raw -o - "$configuration" >/dev/null 2>&1; then print -u2 "$configuration already has a signing key."; exit 1; fi
"$tool" --account "$account" >/dev/null
public=$("$tool" --account "$account" -p)
plutil -insert PublicEDKey -string "$public" "$configuration"
print "Update signing key ready: $public"
