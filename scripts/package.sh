#!/bin/bash
# Package only the signed application and a separate, allowlisted source tree.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
bash scripts/check-version.sh
app=dist/QuotaTouch.app
version="$(plutil -extract CFBundleShortVersionString raw Info.plist)"
base="QuotaTouch-$version"
test "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = "$version"
for doc in PRIVACY.md PRIVACY.zh-CN.md; do
    cmp "$doc" "$app/Contents/Resources/$doc" || { echo "Rebuild to include $doc" >&2; exit 1; }
done
test -s "$app/Contents/Resources/AppIcon.icns" || { echo "Rebuild to include AppIcon.icns" >&2; exit 1; }
codesign --verify --deep --strict --all-architectures "$app"
for file in MacOS/QuotaTouch Helpers/CodexBarCLI; do
    xcrun lipo "$app/Contents/$file" -verify_arch arm64 x86_64
done
mkdir -p build
stage="$(mktemp -d "$PWD/build/package.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
src="$stage/quota-touch"
mkdir -p "$src"/{Sources,scripts,tests,docs,.github/workflows}
cp LICENSE NOTICES README.md README.zh-CN.md PRIVACY.md PRIVACY.zh-CN.md CHANGELOG.md Info.plist build.sh .gitignore "$src/"
cp .github/workflows/build.yml "$src/.github/workflows/"
cp docs/touch-bar.svg docs/codex-weekly.png docs/antigravity-weekly.png docs/macbook-pro-touch-bar.jpg "$src/docs/"
mkdir -p "$src/docs/dual-row"
cp docs/v0.5.0.zh-CN.md docs/v0.5.0-validation.zh-CN.md docs/multi-service.png "$src/docs/"
cp docs/dual-row/{index.html,normal.png,warning.png,codex-weekly.png,full.png} "$src/docs/dual-row/"
cp Sources/*.{swift,h,m} "$src/Sources/"
cp tests/*.swift "$src/tests/"
cp scripts/*.sh "$src/scripts/"
ditto -c -k --norsrc --noextattr --keepParent "$src" "$stage/$base-source.zip"
ditto -c -k --norsrc --noextattr --keepParent "$app" "$stage/$base-universal.zip"
ditto -x -k "$stage/$base-universal.zip" "$stage/unpacked"
codesign --verify --deep --strict --all-architectures "$stage/unpacked/QuotaTouch.app"
unzip -tq "$stage/$base-source.zip"
release="$PWD/dist"
cd "$stage"
shasum -a 256 "$base-universal.zip" "$base-source.zip" > "$base-SHA256SUMS.txt"
shasum -a 256 -c "$base-SHA256SUMS.txt"
mv "$base-universal.zip" "$base-source.zip" "$base-SHA256SUMS.txt" "$release/"
