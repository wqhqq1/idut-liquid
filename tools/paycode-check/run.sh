#!/bin/bash
# 在 Mac 上用 Mac Catalyst 编译应用里的 PayCodeImage.swift 并跑一次。
set -e
cd "$(dirname "$0")/../.."
sdk=$(xcrun --sdk macosx --show-sdk-path)
xcrun swiftc -swift-version 5 -target arm64-apple-ios26.0-macabi -sdk "$sdk" \
  -Fsystem "$sdk/System/iOSSupport/System/Library/Frameworks" -I "$sdk/System/iOSSupport/usr/lib/swift" -L "$sdk/System/iOSSupport/usr/lib/swift" \
  iDUT/Platform/PayCodeImage.swift tools/paycode-check/main.swift -o /tmp/paycode-check
/tmp/paycode-check
