#!/bin/bash
# Optional argument is a full Git ref, e.g. refs/tags/v0.3.0.
set -euo pipefail
cd "$(dirname "$0")/.."
plutil -lint Info.plist
version="$(plutil -extract CFBundleShortVersionString raw Info.plist)"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Invalid release version: $version" >&2
    exit 1
fi
if [[ "${1:-}" == refs/tags/* && "$1" != "refs/tags/v$version" ]]; then
    echo "Expected tag v$version to match Info.plist, got $1" >&2
    exit 1
fi
for readme in README.md README.zh-CN.md; do
    grep -Fq "AgentTouchBar-$version-universal.zip" "$readme" || {
        echo "Update the package name in $readme for $version" >&2
        exit 1
    }
done
grep -Fq "## [$version]" CHANGELOG.md || {
    echo "Missing CHANGELOG entry for $version" >&2
    exit 1
}
echo "Release version $version verified"
