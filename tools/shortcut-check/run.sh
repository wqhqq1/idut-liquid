#!/bin/bash
# 在 Mac 直接调用正式的 AppIntent 入口。使用模拟数据，不启动 iOS 模拟器。
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d -t idut-shortcut)
trap 'rm -f "$work/check" && rmdir "$work"' EXIT
xcrun --sdk macosx swiftc -swift-version 5 -parse-as-library -j 4 \
    Shared/Core/*.swift Shared/Model/*.swift \
    iDUT/App/RefreshWidgetsIntent.swift tools/shortcut-check/main.swift \
    -o "$work/check"
"$work/check"
