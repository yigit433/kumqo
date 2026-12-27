#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p Tools Downloads
staging=$(mktemp -d)
trap 'rm -rf -- "$staging"' EXIT
for component in ffmpeg ffprobe; do
  if [[ "$component" == ffmpeg ]]; then expected=bc18dd239c4e699e080f0d92d3707004a160da54e12f8d4946e4145080143d40; else expected=9f0f5582b5d59c26279309b71fa8d7e2cec23910a2dfb0212e6724f2e18a521d; fi
  if [[ ! -x "Tools/$component" ]]; then
    curl --fail --location "https://ffmpeg.martin-riedl.de/download/macos/arm64/1795207104_9.1/$component.zip" --output "Downloads/$component.zip"
    # Unpack outside Tools/ and install only the named binary once its checksum matches.
    ditto -xk "Downloads/$component.zip" "$staging/$component"
    actual=$(shasum -a 256 "$staging/$component/$component" | awk '{print $1}')
    if [[ "$actual" != "$expected" ]]; then print -u2 "Checksum mismatch for $component; refusing to run it."; exit 1; fi
    mv -f "$staging/$component/$component" "Tools/$component"
  fi
  actual=$(shasum -a 256 "Tools/$component" | awk '{print $1}')
  if [[ "$actual" != "$expected" ]]; then print -u2 "Checksum mismatch for $component; refusing to run it."; exit 1; fi
done
if [[ ! -d Tools/LibreOffice.app ]]; then
  task_lo_source=${KUMQO_LIBREOFFICE_SOURCE:-/Applications/LibreOffice.app}
  if [[ ! -d "$task_lo_source" ]]; then print -u2 'Set KUMQO_LIBREOFFICE_SOURCE to a local LibreOffice.app bundle, then rerun.'; exit 1; fi
  ditto "$task_lo_source" Tools/LibreOffice.app
fi
Tools/ffmpeg -version | head -1
Tools/LibreOffice.app/Contents/MacOS/soffice --version
