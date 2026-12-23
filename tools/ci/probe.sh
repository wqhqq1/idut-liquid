#!/bin/bash
# 下课那一刻能不能叫醒应用把课收掉。
app=$(find build/Build/Products -maxdepth 2 -name '*.app' | head -1); mkdir -p out; ls "$app" | grep -i silence >> out/env.txt
sim() { local limit=$1; shift; perl -e 'alarm shift; exec @ARGV' "$limit" xcrun simctl "$@"; }
bundle=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
phone=$(xcrun simctl list devices booted | grep -oE '[0-9A-F-]{36}' | head -1)
sim 600 bootstatus "$phone" -b > /dev/null
sim 400 install "$phone" "$app" || sim 400 install "$phone" "$app" || exit 1
snap() { sim 30 io "$phone" screenshot --type=png "out/$1.png" > /dev/null 2>&1; }
# 先热一次身，第一次画灵动岛很慢。
sim 180 launch "$phone" "$bundle" -demo YES -startClassTrial now > /dev/null; sleep 8; sim 60 launch "$phone" com.apple.Preferences > /dev/null; sleep 35
try() { # 名字 样式 keep|kill
  sim 60 launch --terminate-running-process "$phone" "$bundle" -demo YES -startClassTrial later -way "$2" > /dev/null; sleep 4
  echo "$1 $(date +%T)" >> out/env.txt
  [ "$3" = kill ] && sim 20 terminate "$phone" "$bundle"
  sim 60 launch "$phone" com.apple.Preferences > /dev/null; sleep 16; snap "$1-0"
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do sleep 1; snap "$1-$i"; done
}
try keep standard keep
try kill standard kill
try keept transient keep
try killt transient kill
sim 60 launch --terminate-running-process "$phone" "$bundle" -demo YES -startClassTrial fill -startWaterCode YES > /dev/null; sleep 7
sim 60 launch "$phone" com.apple.Preferences > /dev/null; sleep 6; snap water
sim 60 spawn "$phone" log show --last 12m --style compact --predicate 'eventMessage CONTAINS "idutprobe"' > out/probe.txt 2>&1
cat out/env.txt out/probe.txt
