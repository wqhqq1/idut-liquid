#!/bin/bash
# 排一节“课”，把应用关掉，看灵动岛什么时候出来、什么时候没。
app=$(find build/Build/Products -maxdepth 2 -name '*.app' | head -1); mkdir -p out
sim() { local limit=$1; shift; perl -e 'alarm shift; exec @ARGV' "$limit" xcrun simctl "$@"; }
bundle=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
phone=$(xcrun simctl list devices booted | grep -oE '[0-9A-F-]{36}' | head -1)
[ -n "$phone" ] || phone=$(xcrun simctl list devices available | grep -E 'iPhone 17 \(' | tail -1 | grep -oE '[0-9A-F-]{36}')
sim 300 boot "$phone" 2>/dev/null; sim 600 bootstatus "$phone" -b > /dev/null
xcrun simctl list devices | grep -B60 "$phone" | grep -- '-- iOS' | tail -1 | tee out/env.txt
sim 400 install "$phone" "$app" || sim 400 install "$phone" "$app" || exit 1
sim 180 launch "$phone" "$bundle" -demo YES > /dev/null; sleep 15
sim 60 launch --terminate-running-process "$phone" "$bundle" -demo YES -probeIsland YES
sleep 9; begin=$SECONDS
sim 20 terminate "$phone" "$bundle"; date +"应用关掉 %T" >> out/env.txt
sim 60 launch "$phone" com.apple.Preferences > /dev/null
while [ $((SECONDS-begin)) -lt 100 ]; do
  sim 30 io "$phone" screenshot --type=png "out/$(date +%H%M%S).png" > /dev/null 2>&1; sleep 9
done
sim 60 spawn "$phone" log show --last 12m --style compact --predicate 'subsystem == "idut.probe"' > out/probe.txt 2>&1
sim 60 spawn "$phone" log show --last 12m --style compact --predicate 'process == "liveactivitiesd" AND (eventMessage CONTAINS[c] "stale" OR eventMessage CONTAINS[c] "schedul" OR eventMessage CONTAINS[c] "ending")' 2>/dev/null | tail -150 > out/daemon.txt
cat out/probe.txt | tail -60
