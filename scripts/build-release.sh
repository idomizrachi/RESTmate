#!/bin/zsh
set -eu

cd -- "${0:A:h}/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

mkdir -p dist
staging_dir=$(mktemp -d "$PWD/dist/.release.XXXXXXXX")
trap 'rm -rf -- "$staging_dir"' EXIT

xcodebuild -project RESTmate.xcodeproj -scheme RESTmate \
    -configuration Release -destination 'generic/platform=macOS' \
    -derivedDataPath "$staging_dir/DerivedData" \
    ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO \
    CODE_SIGN_IDENTITY="${SIGNING_IDENTITY:--}" build

app="$staging_dir/DerivedData/Build/Products/Release/RESTmate.app"
codesign --verify --strict "$app"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
archive="RESTmate-$version.zip"
ditto -c -k --keepParent "$app" "$staging_dir/$archive"
mv -f -- "$staging_dir/$archive" "dist/$archive"
printf 'Created %s\n' "$PWD/dist/$archive"
