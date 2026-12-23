#!/bin/bash
# 看灵动岛的紧凑样子、上课中的样子和下课以后的样子。
app=$(find build/Build/Products -maxdepth 2 -name '*.app' | head -1); mkdir -p out
sim() { local limit=$1; shift; perl -e 'alarm shift; exec @ARGV' "$limit" xcrun simctl "$@"; }
bundle=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
phone=$(xcrun simctl list devices booted | grep -oE '[0-9A-F-]{36}' | head -1)
sim 600 bootstatus "$phone" -b > /dev/null
sim 400 install "$phone" "$app" || sim 400 install "$phone" "$app" || exit 1
sim 180 launch "$phone" "$bundle" -demo YES > /dev/null; sleep 12
snap() { sim 30 io "$phone" screenshot --type=png "out/$1-$(date +%H%M%S).png" > /dev/null 2>&1; }
sim 60 launch --terminate-running-process "$phone" "$bundle" -demo YES -startClassTrial now > /dev/null; date +"now %T" >> out/env.txt; sleep 7
sim 60 launch "$phone" com.apple.Preferences > /dev/null; for i in 1 2 3 4 5 6 7 8; do sleep 6; snap now; done
sim 60 launch --terminate-running-process "$phone" "$bundle" -demo YES -startClassTrial later > /dev/null; date +"later %T" >> out/env.txt; sleep 6
sim 20 terminate "$phone" "$bundle"; sim 60 launch "$phone" com.apple.Preferences > /dev/null; for i in 1 2 3; do sleep 7; snap later; done
sim 60 spawn "$phone" log show --last 6m --style compact --predicate 'eventMessage CONTAINS "idutprobe"' > out/probe.txt 2>&1
cat out/probe.txt
