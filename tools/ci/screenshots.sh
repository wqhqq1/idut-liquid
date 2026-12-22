#!/bin/bash
# 在模拟器里打开每个页面并截图。全部用演示数据，不登录，也不联网读学校数据。
app=$(find build/Build/Products -maxdepth 2 -name '*.app' | head -1)
bundle=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
echo "app: $app ($bundle)" | tee -a out/env.txt
plutil -p "$app/Info.plist" > out/info-plist.txt
day=2026-12-22

pick() { xcrun simctl list devices available | grep -E "$1" | head -1 | grep -oE '[0-9A-F-]{36}'; }

start() { # 设备 状态栏时间
  xcrun simctl boot "$1" 2>/dev/null; xcrun simctl bootstatus "$1" -b > /dev/null
  xcrun simctl install "$1" "$app"
}

shot() { # 设备 文件名 时间 其余为启动参数
  local device=$1 name=$2 time=$3; shift 3
  xcrun simctl status_bar "$device" override --time "$time" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 > /dev/null 2>&1
  xcrun simctl launch --terminate-running-process "$device" "$bundle" \
    -AppleLanguages "(zh-Hans)" -AppleLocale zh_CN -demoNow "${day}T$time" "$@" > /dev/null || echo "启动失败: $name" | tee -a out/problems.txt
  sleep "${WAIT:-4}"
  xcrun simctl io "$device" screenshot --type=png "out/$name.png" > /dev/null 2>&1
  # 应用还活着才算正常。
  xcrun simctl spawn "$device" launchctl list 2>/dev/null | grep -q "$bundle" || echo "闪退: $name" | tee -a out/problems.txt
}

phone=$(pick 'iPhone 17 \('); pad=$(pick 'iPad Pro 11-inch')
start "$phone" & start "$pad" & wait

WAIT=8 shot "$phone" 01-welcome 17:30
shot "$phone" 02-home 09:20 -demo YES
shot "$phone" 03-home-dark 20:10 -demo YES -appearance dark
shot "$phone" 04-timetable 09:20 -demo YES -startTab timetable
shot "$phone" 05-timetable-dark 14:00 -demo YES -startTab timetable -appearance dark
shot "$phone" 06-services 09:20 -demo YES -startTab services
shot "$phone" 07-exams 09:20 -demo YES -startPage exams
shot "$phone" 08-card 09:20 -demo YES -startPage card
shot "$phone" 09-profile 09:20 -demo YES -startTab profile
shot "$phone" 10-search 09:20 -demo YES -startTab search
xcrun simctl ui "$phone" content_size accessibility-large
shot "$phone" 11-home-large-text 09:20 -demo YES
shot "$phone" 12-timetable-large-text 09:20 -demo YES -startTab timetable
xcrun simctl ui "$phone" content_size large

WAIT=8 shot "$pad" 21-ipad-home 09:20 -demo YES
shot "$pad" 22-ipad-timetable 14:00 -demo YES -startTab timetable
shot "$pad" 23-ipad-services-dark 09:20 -demo YES -startTab services -appearance dark
shot "$pad" 24-ipad-welcome 06:30

mkdir -p out/crashes; cp ~/Library/Logs/DiagnosticReports/*.ips out/crashes/ 2>/dev/null
ls -la out; test ! -f out/problems.txt
