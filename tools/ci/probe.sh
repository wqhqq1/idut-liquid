#!/bin/bash
# 靠推迟的后台下载叫醒应用。e 应用留在后台，f 应用被关掉，g 同时还有收尾的实时活动。
app=$(find build/Build/Products -maxdepth 2 -name '*.app' | head -1); mkdir -p out
sim() { local limit=$1; shift; perl -e 'alarm shift; exec @ARGV' "$limit" xcrun simctl "$@"; }
bundle=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
phone=$(xcrun simctl list devices booted | grep -oE '[0-9A-F-]{36}' | head -1)
sim 600 bootstatus "$phone" -b > /dev/null
sim 400 install "$phone" "$app" || sim 400 install "$phone" "$app" || exit 1
sim 180 launch "$phone" "$bundle" -demo YES > /dev/null; sleep 15
begin=$SECONDS; kind=now; [ "$1" = f ] && kind=later
sim 60 launch --terminate-running-process "$phone" "$bundle" -demo YES -startClassTrial $kind -way "$1" > /dev/null; sleep 5
[ "$1" = f ] && sim 60 terminate "$phone" "$bundle" && echo "关掉了 $(date +%T)" >> out/env.txt
sim 60 launch "$phone" com.apple.Preferences > /dev/null
while [ $((SECONDS-begin)) -lt 260 ]; do sim 30 io "$phone" screenshot --type=png "out/s-$(date +%H%M%S).png" > /dev/null 2>&1; sleep 6; done
sim 60 spawn "$phone" log show --last 6m --style compact --predicate 'eventMessage CONTAINS "idutprobe"' > out/probe.txt 2>&1
sim 60 spawn "$phone" log show --last 6m --style compact --predicate 'process == "nsurlsessiond" AND eventMessage CONTAINS "idut"' 2>&1 | tail -80 | cut -c1-300 > out/daemon.txt
cat out/probe.txt
