#!/bin/bash
# 用同一进程切换内外屏；simctl 不能控制铰链，用 XCTest 驱动。
set -eu
mkdir -p out
xcodebuild -version | tee out/env.txt
device=$(xcrun simctl list devices available | grep 'iPhone Duo (' | tail -1 | grep -oE '[0-9A-F-]{36}')
xcrun simctl boot "$device"
status=0
xcodebuild test -project iDUT.xcodeproj -scheme iDUT -destination "platform=iOS Simulator,id=$device" \
  -derivedDataPath build -parallel-testing-enabled NO -resultBundlePath duo.xcresult \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" > out/build.log 2>&1 || status=$?
grep -E '(error|warning): |angle=|Test Case' out/build.log | cut -c1-320 | tee out/issues.txt | tail -60
if [[ -d duo.xcresult ]]; then
  xcrun xcresulttool export attachments --path duo.xcresult --output-path captures
  python3 - <<'PY'
import json, pathlib, re, shutil
root = pathlib.Path("captures")
with open("out/steps.txt", "w") as steps:
    for test in json.loads((root / "manifest.json").read_text()):
        for item in test["attachments"]:
            match = re.match(r"\d+-duo-[a-z-]+", item["suggestedHumanReadableName"])
            if match:
                name = match.group()
                shutil.copyfile(root / item["exportedFileName"], f"out/{name}.png")
                print("XCTest", name, file=steps)
PY
fi
[[ $status = 0 ]] || { tail -25 out/build.log; exit "$status"; }
test "$(wc -l < out/steps.txt)" -ge 8
