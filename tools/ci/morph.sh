#!/bin/bash
# 检查充值弹窗是不是从按钮变形出来的，顺便看顶部的渐变。
# 用法：morph.sh 应用路径 输出目录。只录几秒，用演示数据。
app=$1; out=$2; mkdir -p "$out"
sim() { local limit=$1; shift; perl -e 'alarm shift; exec @ARGV' "$limit" xcrun simctl "$@"; }
bundle=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
xcodebuild -version > "$out/env.txt"; xcrun simctl list devices available >> "$out/env.txt"
/usr/libexec/PlistBuddy -c 'Print DTSDKName' "$app/Info.plist" >> "$out/env.txt"
# 取装着的最新系统里的 iPhone 17。
phone=$(xcrun simctl list devices available | grep -E 'iPhone 17 \(' | tail -1 | grep -oE '[0-9A-F-]{36}')
xcrun simctl list devices available | grep -B60 "$phone" | grep -- '-- iOS' | tail -1 >> "$out/env.txt"
sim 300 boot "$phone"; sim 600 bootstatus "$phone" -b > /dev/null
sim 400 install "$phone" "$app" || sim 400 install "$phone" "$app" || exit 1
args=(-AppleLanguages "(zh-Hans)" -AppleLocale zh_CN -demo YES)
# 第一次打开很慢，先热一下。
sim 180 launch "$phone" "$bundle" "${args[@]}" > /dev/null; sleep 15
sim 60 launch --terminate-running-process "$phone" "$bundle" "${args[@]}" -startMorph recharge > /dev/null
sleep 1
xcrun simctl io "$phone" recordVideo --codec h264 --force "$out/morph.mp4" & recorder=$!
sleep 11; kill -INT $recorder; wait $recorder
sim 40 spawn "$phone" log show --last 1m --style compact --predicate 'eventMessage CONTAINS[c] "zoom transition"' > "$out/zoom.txt" 2>&1
sim 60 launch --terminate-running-process "$phone" "$bundle" "${args[@]}" -startTab profile -startAtBottom YES > /dev/null; sleep 7
sim 40 io "$phone" screenshot --type=png "$out/top.png" > /dev/null 2>&1
ls -la "$out"
