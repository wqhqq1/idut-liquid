#!/bin/bash
# 用同一进程切换内外屏；simctl 不能控制铰链，用 XCTest 驱动。
set -eu
# 27.1 支持双屏布局；自动改变铰链角度的 XCUIHinge 是 Xcode 27.3 加入的。
if [[ -d /Applications/Xcode_27.3.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode_27.3.app/Contents/Developer
fi
mkdir -p out
xcodebuild -version | tee out/env.txt
# 27.2 的运行时有 Duo 设备，但不支持 XCTest 操作铰链。
xcrun simctl list runtimes >> out/env.txt
if ! xcrun simctl list runtimes | grep -q '^iOS 27\.3 '; then
  xcodebuild -downloadPlatform iOS -buildVersion 27.3 > out/download.log 2>&1 || { tail -c 1200 out/download.log; exit 1; }
fi
xcrun simctl list devices available >> out/env.txt
device=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
print(next((d["udid"] for r, group in devices.items() if r.endswith(".iOS-27-3") for d in group if d["name"] == "iPhone Duo"), ""))')
if [[ -z "$device" ]]; then
  device=$(xcrun simctl create 'iPhone Duo' 'iPhone Duo' com.apple.CoreSimulator.SimRuntime.iOS-27-3)
fi
echo "Duo: $device" | tee -a out/env.txt
# 让 xcodebuild 在编译后启动设备，避免模拟器和编译器争内存。
status=0
xcodebuild test -project iDUT.xcodeproj -scheme iDUT -destination "platform=iOS Simulator,id=$device" \
  -derivedDataPath build -parallel-testing-enabled NO -resultBundlePath duo.xcresult \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" > out/build.log 2>&1 || status=$?
grep -E '(error|warning): |angle=|Test Case' out/build.log | cut -c1-320 | tee out/issues.txt | tail -60
if [[ -d duo.xcresult ]]; then
  xcrun xcresulttool export attachments --path duo.xcresult --output-path captures
  cp captures/manifest.json out/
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
test "$(wc -l < out/steps.txt)" -ge 13
