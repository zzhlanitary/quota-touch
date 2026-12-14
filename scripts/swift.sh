#!/bin/bash
set -euo pipefail
mkdir -p build/modules
options=(-module-cache-path "$PWD/build/modules")
# Some in-place Command Line Tools updates leave two conflicting SwiftBridging definitions.
inc="$(dirname "$(xcrun --find swiftc)")/../include/swift"
if [[ -f "$inc/module.modulemap" && -f "$inc/bridging.modulemap" ]] &&
    grep -q 'module SwiftBridging' "$inc/module.modulemap" &&
    grep -q 'module SwiftBridging' "$inc/bridging.modulemap"; then
    inc="$(cd "$inc" && pwd -P)"
    [[ -f build/empty.modulemap ]] || touch build/empty.modulemap
    cat > build/overlay.yaml <<EOF
{ "version": 0, "roots": [ { "type": "file", "name": "$inc/module.modulemap", "external-contents": "$PWD/build/empty.modulemap" } ] }
EOF
    options+=(-vfsoverlay "$PWD/build/overlay.yaml" -Xcc -ivfsoverlay -Xcc "$PWD/build/overlay.yaml")
fi
exec xcrun swiftc "${options[@]}" "$@"
