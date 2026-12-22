#!/bin/bash
# 编译出模拟器版应用，日志放在 out/build.log。
mkdir -p out
xcodebuild -version | tee out/env.txt
xcodebuild -project iDUT.xcodeproj -scheme iDUT -destination "generic/platform=iOS Simulator" -derivedDataPath build \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO build > out/build.log 2>&1
status=$?
grep -E "(error|warning): " out/build.log | sed "s|$PWD/||" | sort -u | tee out/issues.txt | head -80
exit $status
