#!/usr/bin/env bash
# Replaces the prebuilt engine in android/repo and sets its version in android/build.gradle.kts.
#   scripts/update-engine.sh /path/to/maven-repo      (the engine project's `make maven` output)
set -euo pipefail
SRC="${1:?usage: scripts/update-engine.sh /path/to/maven-repo}"
SRC="$(cd "$SRC" && pwd)"
cd "$(dirname "$0")/.."

PKG=com/core/bg-location-core
VERSION="$(sed -n 's/.*<release>\(.*\)<\/release>.*/\1/p' "$SRC/$PKG/maven-metadata.xml")"
[ -n "$VERSION" ] || { echo "no released version in $SRC/$PKG/maven-metadata.xml" >&2; exit 1; }
AAR="$SRC/$PKG/$VERSION/bg-location-core-$VERSION.aar"
[ -f "$AAR" ] || { echo "missing $AAR" >&2; exit 1; }
[ "$(shasum -a 256 "$AAR" | cut -d' ' -f1)" = "$(cat "$AAR.sha256")" ] || { echo "checksum does not match: $AAR" >&2; exit 1; }

# Only the released version is copied, so an older engine never stays in the package.
rm -rf android/repo
mkdir -p "android/repo/$PKG"
cp "$SRC/$PKG"/maven-metadata.xml* "android/repo/$PKG/"
cp -R "$SRC/$PKG/$VERSION" "android/repo/$PKG/"
sed -i.bak "s/^val bgLocationCoreVersion = \".*\"/val bgLocationCoreVersion = \"$VERSION\"/" android/build.gradle.kts
rm android/build.gradle.kts.bak
echo "engine $VERSION is in android/repo ($(du -h "$AAR" | cut -f1)). Now update CHANGELOG.md and pubspec.yaml."
