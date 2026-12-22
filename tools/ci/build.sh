#!/bin/bash
# 编译出模拟器版应用，日志放在 out/build.log。
set -o pipefail
mkdir -p out
xcodebuild -version | tee out/env.txt
cd iDUT.swiftpm
scheme=$(xcodebuild -list -json 2>/dev/null | python3 -c 'import json,sys; d=json.load(sys.stdin); print((d.get("workspace") or d.get("project"))["schemes"][0])')
echo "scheme: $scheme" | tee -a ../out/env.txt
xcodebuild -scheme "$scheme" -destination "generic/platform=iOS Simulator" -derivedDataPath ../build \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO build > ../out/build.log 2>&1
status=$?
grep -E "(error|warning): " ../out/build.log | sed "s|$PWD/||" | sort -u | tee ../out/issues.txt | head -80
exit $status
