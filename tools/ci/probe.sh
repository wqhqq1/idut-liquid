#!/bin/bash
# 逐种样子试，看是哪一处让灵动岛显示不出来。
app=$(find build/Build/Products -maxdepth 2 -name '*.app' | head -1); mkdir -p out
sim() { local limit=$1; shift; perl -e 'alarm shift; exec @ARGV' "$limit" xcrun simctl "$@"; }
bundle=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
phone=$(xcrun simctl list devices booted | grep -oE '[0-9A-F-]{36}' | head -1)
sim 600 bootstatus "$phone" -b > /dev/null
sim 400 install "$phone" "$app" || sim 400 install "$phone" "$app" || exit 1
sim 180 launch "$phone" "$bundle" -demo YES > /dev/null; sleep 12
try() { # 名字 参数…
  local name=$1; shift
  sim 60 launch --terminate-running-process "$phone" "$bundle" -demo YES "$@" > /dev/null; echo "$name $(date +%T)" >> out/env.txt; sleep 6
  sim 30 io "$phone" screenshot --type=png "out/$name-app.png" > /dev/null 2>&1
  sim 60 launch "$phone" com.apple.Preferences > /dev/null
  for i in 1 2 3; do sleep 5; sim 30 io "$phone" screenshot --type=png "out/$name-$i.png" > /dev/null 2>&1; done
}
for way in 3 2 1 0; do try "way$way" -startClassTrial now -way $way; done
try later0 -startClassTrial later -way 0
try later3 -startClassTrial later -way 3
try water -startWaterCode YES
sim 60 spawn "$phone" log show --last 12m --style compact --predicate 'eventMessage CONTAINS "idutprobe"' > out/probe.txt 2>&1
sim 90 spawn "$phone" log show --last 12m --style compact --predicate '(process == "liveactivitiesd" AND category == "activityManager") OR (process == "iDUTWidgets" AND messageType >= 16) OR (process == "chronod" AND messageType >= 16)' 2>/dev/null | cut -c1-500 | tail -400 > out/daemon.txt
for f in ~/Library/Logs/DiagnosticReports/*iDUT*; do [ -f "$f" ] && head -c 9000 "$f" > "out/crash-$(basename "$f").txt"; done
cat out/env.txt out/probe.txt
