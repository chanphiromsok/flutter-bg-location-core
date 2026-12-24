#!/usr/bin/env bash
# Replaces the prebuilt engine for both platforms and sets its version in android/build.gradle.kts.
#   scripts/update-engine.sh /path/to/maven-repo /path/to/BgLocationNative.xcframework
# In the engine project, `make maven` builds the first and `make flutter-ios-framework` the second.
set -euo pipefail
USAGE="usage: scripts/update-engine.sh /path/to/maven-repo /path/to/BgLocationNative.xcframework"
MAVEN="$(cd "${1:?$USAGE}" && pwd)"
XCF="$(cd "${2:?$USAGE}" && pwd)"
cd "$(dirname "$0")/.."

PKG=com/core/bg-location-core
VERSION="$(sed -n 's/.*<release>\(.*\)<\/release>.*/\1/p' "$MAVEN/$PKG/maven-metadata.xml")"
[ -n "$VERSION" ] || { echo "no released version in $MAVEN/$PKG/maven-metadata.xml" >&2; exit 1; }
AAR="$MAVEN/$PKG/$VERSION/bg-location-core-$VERSION.aar"
[ -f "$AAR" ] || { echo "missing $AAR" >&2; exit 1; }
[ "$(shasum -a 256 "$AAR" | cut -d' ' -f1)" = "$(cat "$AAR.sha256")" ] || { echo "checksum does not match: $AAR" >&2; exit 1; }

# Both platforms must carry the same engine release.
IOS="$(plutil -extract CFBundleShortVersionString raw "$XCF/ios-arm64/BgLocationNative.framework/Info.plist")"
[ "$IOS" = "$VERSION" ] || { echo "Android engine is $VERSION but iOS engine is $IOS" >&2; exit 1; }

# Only the released version is copied, so an older engine never stays in the package.
rm -rf android/repo
mkdir -p "android/repo/$PKG"
cp "$MAVEN/$PKG"/maven-metadata.xml* "android/repo/$PKG/"
cp -R "$MAVEN/$PKG/$VERSION" "android/repo/$PKG/"
rm -rf ios/bg_location_core/Frameworks/BgLocationNative.xcframework
mkdir -p ios/bg_location_core/Frameworks
cp -R "$XCF" ios/bg_location_core/Frameworks/BgLocationNative.xcframework
chmod -R u+w ios/bg_location_core/Frameworks
sed -i.bak "s/^val bgLocationCoreVersion = \".*\"/val bgLocationCoreVersion = \"$VERSION\"/" android/build.gradle.kts
rm android/build.gradle.kts.bak
echo "engine $VERSION is in place for Android and iOS. Now update CHANGELOG.md and pubspec.yaml."
