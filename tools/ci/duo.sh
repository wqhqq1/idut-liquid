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
import json, pathlib, re, shutil, subprocess, struct
root = pathlib.Path("captures")
with open("out/steps.txt", "w") as steps:
    for test in json.loads((root / "manifest.json").read_text()):
        for item in test["attachments"]:
            match = re.match(r"\d+-duo-[a-z-]+", item["suggestedHumanReadableName"])
            if match:
                name = match.group()
                source = root / item["exportedFileName"]
                target = f"out/{name}.png"
                width, height = struct.unpack(">II", source.read_bytes()[16:24])
                if name.startswith(("102-", "103-", "106-", "107-", "111-", "112-", "113-", "114-", "116-", "117-", "118-")) and width < height:
                    subprocess.run(["sips", "-r", "90", str(source), "--out", target], check=True)
                else:
                    shutil.copyfile(source, target)
                print("XCTest", name, file=steps)
PY
fi
[[ $status = 0 ]] || { tail -25 out/build.log; exit "$status"; }
for page in 101 104 105 107 108 111 112 113 114 115 116 117 118 119; do
  grep -q "XCTest $page-" out/steps.txt || { echo "缺少 Duo 截图 $page"; exit 1; }
done
