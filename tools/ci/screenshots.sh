#!/bin/bash
# 在模拟器里打开每个页面并截图。全部用演示数据，不登录，也不联网读学校数据。
# 用法：screenshots.sh phone|pad，编译前可以先用 boot-phone|boot-pad 让模拟器开机。
if [[ "$1" != boot-* ]]; then
  app=$(find build/Build/Products -maxdepth 2 -name '*.app' | head -1)
  bundle=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
  echo "app: $app ($bundle)" | tee -a out/env.txt
  plutil -p "$app/Info.plist" > out/info-plist.txt
fi
day=2026-12-22

note() { echo "$(date +%T) $*" | tee -a out/steps.txt; }
# 模拟器偶尔会卡住，每条命令都限时。
sim() { local limit=$1; shift; perl -e 'alarm shift; exec @ARGV' "$limit" xcrun simctl "$@"; }

pick() { xcrun simctl list devices available | grep -E "$1" | head -1 | grep -oE '[0-9A-F-]{36}'; }

shot() { # 设备 文件名 时间 其余为启动参数
  local device=$1 name=$2 time=$3; shift 3
  sim 20 status_bar "$device" override --time "$time" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 > /dev/null 2>&1
  sim 60 launch --terminate-running-process "$device" "$bundle" \
    -AppleLanguages "(zh-Hans)" -AppleLocale zh_CN -demoNow "${day}T$time" "$@" > /dev/null || echo "启动失败: $name" | tee -a out/problems.txt
  sleep "${WAIT:-5}"
  sim 40 io "$device" screenshot --type=png "out/$name.png" > /dev/null 2>&1
  # 应用还活着才算正常。
  sim 20 spawn "$device" launchctl list 2>/dev/null | grep -q "$bundle" || echo "闪退: $name" | tee -a out/problems.txt
  note "$name"
}

record() { # 设备 文件名 时间 其余为启动参数，录 12 秒
  local device=$1 name=$2 time=$3; shift 3
  perl -e 'alarm shift; exec @ARGV' 60 xcrun simctl io "$device" recordVideo --codec h264 --force "out/$name.mp4" > /dev/null 2>&1 &
  local pid=$!; sleep 2
  sim 60 launch --terminate-running-process "$device" "$bundle" \
    -AppleLanguages "(zh-Hans)" -AppleLocale zh_CN -demoNow "${day}T$time" "$@" > /dev/null || echo "启动失败: $name" | tee -a out/problems.txt
  sleep 12; kill -INT "$pid"; wait "$pid" 2>/dev/null; note "$name"
}

prepare() { # 设备
  note "等待开机"
  sim 600 bootstatus "$1" -b > /dev/null; note "已开机"
  # 刚开机时系统还在整理数据，安装会很慢，也可能要多试一次。
  sim 400 install "$1" "$app" || { note "重新安装"; sim 400 install "$1" "$app"; } ||
    { echo "应用没装上" | tee -a out/problems.txt; exit 1; }
  note "已安装"
  # 先开一次再截图，跳过第一次启动的慢。
  sim 180 launch "$1" "$bundle" -demo YES > /dev/null; sleep 20
}

phone_shots() {
  local phone; phone=$(pick 'iPhone 17 \('); prepare "$phone"
  shot "$phone" 01-welcome 17:30
  shot "$phone" 02-home 09:20 -demo YES
  shot "$phone" 03-home-dark 20:10 -demo YES -appearance dark
  shot "$phone" 04-timetable 09:20 -demo YES -startTab timetable
  shot "$phone" 05-timetable-dark 14:00 -demo YES -startTab timetable -appearance dark
  shot "$phone" 06-services 09:20 -demo YES -startTab services
  shot "$phone" 07-exams 09:20 -demo YES -startPage exams
  shot "$phone" 08-card 09:20 -demo YES -startPage card
  shot "$phone" 09-profile 09:20 -demo YES -startTab profile
  shot "$phone" 10-search 09:20 -demo YES -startTab search
  shot "$phone" 13-signin 17:30 -startSignIn YES
  shot "$phone" 15-widgets 09:20 -demo YES -startPage widgets
  shot "$phone" 16-widgets-dark 20:10 -demo YES -startPage widgets -appearance dark
  shot "$phone" 19-card-filter 20:10 -demo YES -startPage card -startTradeFilter panel
  shot "$phone" 20-card-range 20:10 -demo YES -startPage card -startTradeFilter range
  record "$phone" filter 20:10 -demo YES -startPage card -startTradeFilter animate
  shot "$phone" 14-card-closed 23:55 -demo YES -startPage card
  shot "$phone" 17-card-dark 20:10 -demo YES -startPage card -appearance dark -startWaterCode YES
  # 切到别的应用，看灵动岛收起时的样子。
  sim 60 launch "$phone" com.apple.Preferences > /dev/null; sleep 6
  sim 40 io "$phone" screenshot --type=png out/18-island.png > /dev/null 2>&1; note 18-island
  sim 20 ui "$phone" content_size accessibility-large
  shot "$phone" 11-home-large-text 09:20 -demo YES
  shot "$phone" 12-timetable-large-text 09:20 -demo YES -startTab timetable
}

pad_shots() {
  local pad; pad=$(pick 'iPad Pro 11-inch'); prepare "$pad"
  shot "$pad" 21-ipad-home 09:20 -demo YES
  shot "$pad" 22-ipad-timetable 14:00 -demo YES -startTab timetable
  shot "$pad" 23-ipad-services-dark 09:20 -demo YES -startTab services -appearance dark
  shot "$pad" 24-ipad-welcome 06:30
  shot "$pad" 25-ipad-signin 17:30 -startSignIn YES
  shot "$pad" 26-ipad-widgets 09:20 -demo YES -startPage widgets
}

case "$1" in
  boot-phone) xcrun simctl boot "$(pick 'iPhone 17 \(')"; exit 0 ;;
  boot-pad) xcrun simctl boot "$(pick 'iPad Pro 11-inch')"; exit 0 ;;
  phone) phone_shots ;;
  pad) pad_shots ;;
esac

mkdir -p out/crashes; cp ~/Library/Logs/DiagnosticReports/*.ips out/crashes/ 2>/dev/null
ls -la out; test ! -f out/problems.txt
