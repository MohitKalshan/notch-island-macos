#!/bin/bash
# Builds mediaremote-adapter (BSD 3-Clause, github.com/ungive/mediaremote-adapter)
# at a pinned release and copies the framework, the Perl script and the
# licence into Vendor/MediaRemoteAdapter. Run it once after cloning, and
# again only when moving to a new pinned release.
#
# Needs: Xcode command line tools and cmake (brew install cmake).
set -euo pipefail

TAG="v0.9.1"
COMMIT="ca788dc4375c50433e64c7891a8002eda2018a3d"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$ROOT/Vendor/MediaRemoteAdapter"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

command -v cmake >/dev/null || { echo "cmake not found. Install it with: brew install cmake" >&2; exit 1; }

git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$TAG" \
  https://github.com/ungive/mediaremote-adapter.git "$WORK/src"
actual="$(git -C "$WORK/src" rev-parse HEAD)"
if [ "$actual" != "$COMMIT" ]; then
  echo "Tag $TAG points to $actual, expected $COMMIT. Stopping." >&2
  exit 1
fi

cmake -S "$WORK/src" -B "$WORK/build" -DCMAKE_BUILD_TYPE=Release
cmake --build "$WORK/build" --config Release

mkdir -p "$DEST"
rm -rf "$DEST/MediaRemoteAdapter.framework"
cp -R "$WORK/build/MediaRemoteAdapter.framework" "$DEST/"
cp "$WORK/src/bin/mediaremote-adapter.pl" "$DEST/"
cp "$WORK/src/LICENSE" "$DEST/MediaRemoteAdapter-LICENSE.txt"
echo "Built mediaremote-adapter $TAG into $DEST"
