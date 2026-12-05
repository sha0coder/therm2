#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

mode=${1:-all}
case "$#:$mode" in
    0:all|1:--app-only|1:--dmg-only) ;;
    *) echo 'usage: scripts/package-dmg.sh [--app-only|--dmg-only]' >&2; exit 2 ;;
esac

version=$(./version.sh)
mkdir -p build
work=$(mktemp -d build/.therm2-dmg.XXXXXX)
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM

app=build/Therm2.app
binary="$app/Contents/MacOS/Therm2"
if [ "$mode" != --dmg-only ]; then
    # Multi-architecture SwiftPM builds use Xcode's build system, which fails to
    # resolve SwiftTermBuildInfoPlugin. Build each slice with native SwiftPM instead.
    # Release images need the actool icon: fail without Xcode unless the caller opts out.
    export THERM2_NO_XCODE=${THERM2_NO_XCODE:-0}
    for arch in arm64 x86_64; do
        ./scripts/build.sh release --build-system native --arch "$arch"
        cp "$binary" "$work/Therm2-$arch"
    done
    lipo -create "$work/Therm2-arm64" "$work/Therm2-x86_64" -output "$work/Therm2"
    mv -f "$work/Therm2" "$binary"
    codesign --force --sign - "$app"
fi

for arch in arm64 x86_64; do
    lipo "$binary" -verify_arch "$arch"
done
codesign --verify --strict "$app"
if [ "$mode" = --app-only ]; then
    printf '%s\n' "$app"
    exit 0
fi

mkdir "$work/staging"
ditto "$app" "$work/staging/Therm2.app"
ln -s /Applications "$work/staging/Applications"

name="Therm2-$version-universal.dmg"
hdiutil create -volname "Therm2 $version" -srcfolder "$work/staging" \
    -fs HFS+ -format UDZO "$work/$name"
hdiutil verify "$work/$name"

# CI signs and staples the disk image before writing its checksum.
if [ "$mode" = --dmg-only ]; then
    rm -f "build/$name.sha256"
    mv -f "$work/$name" "build/$name"
    printf '%s\n' "build/$name"
    exit 0
fi

(
    cd "$work"
    shasum -a 256 "$name" > "$name.sha256"
)
mv -f "$work/$name" "build/$name"
mv -f "$work/$name.sha256" "build/$name.sha256"
printf '%s\n' "build/$name" "build/$name.sha256"
