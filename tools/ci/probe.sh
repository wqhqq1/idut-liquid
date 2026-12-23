#!/bin/bash
# 靠推迟的后台下载叫醒应用。f 上岛前关掉应用，h 上岛后关掉应用，i 应用一直在后台。
app=$(find build/Build/Products -maxdepth 2 -name '*.app' | head -1); mkdir -p out
sim() { local limit=$1; shift; perl -e 'alarm shift; exec @ARGV' "$limit" xcrun simctl "$@"; }
bundle=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
phone=$(xcrun simctl list devices booted | grep -oE '[0-9A-F-]{36}' | head -1)
sim 600 bootstatus "$phone" -b > /dev/null
sim 400 install "$phone" "$app" || sim 400 install "$phone" "$app" || exit 1
sim 180 launch "$phone" "$bundle" -demo YES > /dev/null; sleep 15
begin=$SECONDS; kind=now; [ "$1" = f ] && kind=later
sim 60 launch --terminate-running-process "$phone" "$bundle" -demo YES -startClassTrial $kind > /dev/null; sleep 5
[ "$1" != i ] && [ "$1" != n ] && sim 60 terminate "$phone" "$bundle" && echo "关掉了 $(date +%T)" >> out/env.txt
sim 60 launch "$phone" com.apple.Preferences > /dev/null
limit=370; [ "$1" = n ] && limit=150
while [ $((SECONDS-begin)) -lt $limit ]; do sim 30 io "$phone" screenshot --type=png "out/s-$(date +%H%M%S).png" > /dev/null 2>&1; sleep 5; done
[ "$1" = n ] && sim 60 launch "$phone" "$bundle" > /dev/null && sleep 12
sim 60 spawn "$phone" log show --last 8m --style compact --predicate 'eventMessage CONTAINS "idutprobe"' > out/probe.txt 2>&1
sim 60 spawn "$phone" log show --last 8m --style compact --predicate 'eventMessage CONTAINS[c] "stale"' 2>&1 | tail -80 | cut -c1-400 > out/daemon.txt
cat out/probe.txt
