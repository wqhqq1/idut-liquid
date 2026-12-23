#!/bin/bash
# 应用被关掉以后，下课一分钟能不能叫醒它把课收掉。
app=$(find build/Build/Products -maxdepth 2 -name '*.app' | head -1); mkdir -p out
sim() { local limit=$1; shift; perl -e 'alarm shift; exec @ARGV' "$limit" xcrun simctl "$@"; }
bundle=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
phone=$(xcrun simctl list devices booted | grep -oE '[0-9A-F-]{36}' | head -1)
sim 600 bootstatus "$phone" -b > /dev/null
sim 400 install "$phone" "$app" || sim 400 install "$phone" "$app" || exit 1
snap() { sim 30 io "$phone" screenshot --type=png "out/$1.png" > /dev/null 2>&1; }
# 先热一次身，第一次画灵动岛很慢。
sim 180 launch "$phone" "$bundle" -demo YES -startClassTrial now > /dev/null; sleep 8; sim 60 launch "$phone" com.apple.Preferences > /dev/null; sleep 20
begin=$SECONDS
sim 60 launch --terminate-running-process "$phone" "$bundle" -demo YES -startClassTrial later > /dev/null; sleep 4
sim 60 terminate "$phone" "$bundle" && echo "关掉了 $(date +%T)" >> out/env.txt
sim 20 spawn "$phone" launchctl list | grep "$bundle" >> out/env.txt
sim 60 launch "$phone" com.apple.Preferences > /dev/null
while [ $((SECONDS-begin)) -lt 125 ]; do snap "k-$(date +%H%M%S)"; sleep 3; done
sim 60 spawn "$phone" log show --last 6m --style compact --predicate 'eventMessage CONTAINS "idutprobe"' > out/probe.txt 2>&1
cat out/env.txt out/probe.txt
