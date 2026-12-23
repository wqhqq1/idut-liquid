#!/bin/bash
# 下课那一刻系统会不会按时标过期。a 收尾也带过期时间，b 收尾不带，c 再排着下一节，d 没有收尾只排着下一节。
app=$(find build/Build/Products -maxdepth 2 -name '*.app' | head -1); mkdir -p out
sim() { local limit=$1; shift; perl -e 'alarm shift; exec @ARGV' "$limit" xcrun simctl "$@"; }
bundle=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
phone=$(xcrun simctl list devices booted | grep -oE '[0-9A-F-]{36}' | head -1)
sim 600 bootstatus "$phone" -b > /dev/null
sim 400 install "$phone" "$app" || sim 400 install "$phone" "$app" || exit 1
sim 180 launch "$phone" "$bundle" -demo YES > /dev/null; sleep 20
begin=$SECONDS
sim 60 launch --terminate-running-process "$phone" "$bundle" -demo YES -startClassTrial now -way "$1" > /dev/null; sleep 4
sim 60 launch "$phone" com.apple.Preferences > /dev/null
while [ $((SECONDS-begin)) -lt 125 ]; do sim 30 io "$phone" screenshot --type=png "out/s-$(date +%H%M%S).png" > /dev/null 2>&1; sleep 4; done
sim 60 spawn "$phone" log show --last 4m --style compact --predicate 'eventMessage CONTAINS "idutprobe"' > out/probe.txt 2>&1
sim 60 spawn "$phone" log show --last 4m --style compact --predicate 'process == "liveactivitiesd" AND (eventMessage CONTAINS "stale" OR eventMessage CONTAINS "waking")' > out/daemon.txt 2>&1
cat out/probe.txt
