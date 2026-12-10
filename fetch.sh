#!/usr/bin/env bash
# Fetch the latest Chromium-Gost .deb from GitHub releases into artifacts/
set -euo pipefail

REPO="deemru/Chromium-Gost"
ARCH="$(uname -m)"
case "$ARCH" in
    x86_64) ARCH=amd64 ;;
    aarch64) ARCH=arm64 ;;
    *) echo "Unsupported architecture: $ARCH" >&2; exit 1 ;;
esac

mkdir -p "$(dirname "$0")/artifacts"

TAG="$(curl -fsSL "https://api.github.com/repos/${REPO}/releases/latest" | jq -r .tag_name)"
[ -n "$TAG" ] && [ "$TAG" != "null" ] || { echo "Failed to determine latest release tag" >&2; exit 1; }

DEB="chromium-gost-${TAG}-linux-${ARCH}.deb"
URL="https://github.com/${REPO}/releases/download/${TAG}/${DEB}"
OUT="$(dirname "$0")/artifacts/${DEB}"

if [ -f "$OUT" ]; then
    echo "Already downloaded: $OUT"
else
    echo "Downloading $URL"
    curl -fL --retry 3 -C - --progress-bar "$URL" -o "$OUT"
    # Sanity check: the .deb must be a valid ar archive (guards against
    # truncated downloads from interrupted transfers).
    ar t "$OUT" >/dev/null 2>&1 || { rm -f "$OUT"; echo "Download corrupted, removed. Re-run." >&2; exit 1; }
fi

echo "$TAG" > "$(dirname "$0")/artifacts/version.txt"
echo "Done: $OUT ($(du -h "$OUT" | cut -f1))"
