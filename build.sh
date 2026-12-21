#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export LC_ALL=C
mkdir -p build vendor dist
sdk="$(xcrun --sdk macosx --show-sdk-path)"
minimum="$(plutil -extract LSMinimumSystemVersion raw Info.plist)"
version=0.87.0

stage_only=false
archs=(x86_64 arm64)
for arg in "$@"; do
    case "$arg" in
        --stage) stage_only=true ;;
        --native) archs=("$(uname -m)") ;;
        *) echo "Unknown option: $arg" >&2; exit 2 ;;
    esac
done

# Build outside the installed bundle so an unsuccessful build leaves it usable.
stage="$(mktemp -d "$PWD/build/stage.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/QuotaTouch.app"
contents="$app/Contents"
mkdir -p "$contents"/{Resources,MacOS,Helpers}
cp Info.plist "$contents/"
cp LICENSE NOTICES PRIVACY.md PRIVACY.zh-CN.md "$contents/Resources/"
bash scripts/make-icon.sh "$contents/Resources/AppIcon.icns"
swift=(bash scripts/swift.sh -swift-version 6 -warnings-as-errors)
"${swift[@]}" Sources/Localization.swift Sources/Services.swift Sources/Quota.swift Sources/QuotaCard.swift tests/main.swift -o "$stage/quota-tests"
"$stage/quota-tests"
"${swift[@]}" Sources/Localization.swift Sources/Services.swift Sources/Quota.swift Sources/QuotaCard.swift Sources/Reader.swift Sources/Instance.swift tests/Runtime.swift -o "$stage/runtime-tests"
"$stage/runtime-tests"

for arch in "${archs[@]}"; do
    case "$arch" in
        x86_64) checksum=de5d5758df2530da1942b26bf6e8d2738d91eeabbc0b404bee408ad6c543adbf ;;
        arm64) checksum=caebb298fd9fb7f1f6b9cece5ded88d64858af15c55448e7ddb09356048a4c21 ;;
        *) echo "Unsupported architecture: $arch" >&2; exit 1 ;;
    esac
    archive="CodexBarCLI-v$version-macos-$arch.tar.gz"
    if [[ ! -f "vendor/$archive" ]]; then
        curl --fail --location --retry 2 --proto '=https' --proto-redir '=https' \
            "https://github.com/steipete/CodexBar/releases/download/v$version/$archive" -o "$stage/$archive"
        printf '%s  %s\n' "$checksum" "$stage/$archive" | shasum -a 256 -c -
        mv "$stage/$archive" "vendor/$archive"
    fi
    printf '%s  %s\n' "$checksum" "vendor/$archive" | shasum -a 256 -c -
    slice="$stage/$arch"
    mkdir -p "$slice"
    tar -xzf "vendor/$archive" -C "$slice" CodexBarCLI THIRD_PARTY_NOTICES
    xcrun lipo "$slice/CodexBarCLI" -verify_arch "$arch"
    target="$arch-apple-macosx$minimum"
    xcrun clang -target "$target" -isysroot "$sdk" -fobjc-arc -c Sources/TouchBarBridge.m -o "$slice/bridge.o"
    "${swift[@]}" -target "$target" -sdk "$sdk" -import-objc-header Sources/TouchBarBridge.h \
        Sources/*.swift "$slice/bridge.o" -framework AppKit -o "$slice/QuotaTouch"
done

first_arch="${archs[0]}"
cp "$stage/$first_arch/THIRD_PARTY_NOTICES" "$contents/Resources/"
if [[ "${#archs[@]}" -gt 1 ]] && ! cmp -s "$stage/x86_64/THIRD_PARTY_NOTICES" "$stage/arm64/THIRD_PARTY_NOTICES"; then
    cp "$stage/arm64/THIRD_PARTY_NOTICES" "$contents/Resources/THIRD_PARTY_NOTICES-arm64"
fi

# Sign the nested code first. Changing Mach-O slices invalidates old signatures.
for path in Helpers/CodexBarCLI MacOS/QuotaTouch; do
    binary="${path##*/}"
    if [[ "${#archs[@]}" -gt 1 ]]; then
        xcrun lipo -create "$stage/x86_64/$binary" "$stage/arm64/$binary" -output "$contents/$path"
        xcrun lipo "$contents/$path" -verify_arch x86_64 arm64
    else
        cp "$stage/$first_arch/$binary" "$contents/$path"
        xcrun lipo "$contents/$path" -verify_arch "$first_arch"
    fi
    xcrun lipo -info "$contents/$path"
done
codesign --force -s - "$contents/Helpers/CodexBarCLI"
codesign --force -s - "$app"
codesign --verify --deep --strict --all-architectures "$app"

label="Universal 2"
if [[ "${#archs[@]}" -eq 1 ]]; then
    label="$first_arch"
fi

if [[ "$stage_only" == true ]]; then
    output="$(mktemp -d "$PWD/build/verified.XXXXXXXX")/QuotaTouch.app"
    mv "$app" "$output"
    echo "Verified $output ($label)"
else
    # Swap complete bundles on the same volume. A failed swap leaves the old app intact.
    if [[ -d dist/QuotaTouch.app ]]; then
        xcrun clang -x c -o "$stage/swap" - <<'C'
#include <stdio.h>
int main(int argc, char **argv) {
    if (argc != 3) return 2;
    if (renamex_np(argv[1], argv[2], RENAME_SWAP) == 0) return 0;
    perror("renamex_np");
    return 1;
}
C
        "$stage/swap" "$app" dist/QuotaTouch.app
    else
        mv "$app" dist/QuotaTouch.app
    fi
    codesign --verify --deep --strict --all-architectures dist/QuotaTouch.app
    echo "Built dist/QuotaTouch.app ($label)"
fi
