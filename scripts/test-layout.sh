#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash scripts/swift.sh -whole-module-optimization -swift-version 6 -warnings-as-errors \
    Sources/{Localization,Services,Quota,QuotaCard,QuotaButton}.swift tests/Layout.swift -o build/layout-test
build/layout-test | tee build/layout-test.log
grep -q "^PASS: dual-row" build/layout-test.log
xcrun clang -fobjc-arc -c Sources/TouchBarBridge.m -o build/test-bridge.o
bash scripts/swift.sh -whole-module-optimization -swift-version 6 -warnings-as-errors -import-objc-header Sources/TouchBarBridge.h \
    Sources/{Controller,Instance,Localization,Quota,QuotaButton,QuotaCard,Reader,Services,ServiceWindow}.swift \
    tests/Management.swift build/test-bridge.o -framework AppKit -o build/management-test
build/management-test | tee build/management-test.log
grep -q "^PASS: management" build/management-test.log
