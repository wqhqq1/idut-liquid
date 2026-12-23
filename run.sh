#!/bin/bash
# 小实验：哪种写法能让弹窗从按钮变形出来。
set -x
mkdir -p out Lab.app
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
xcrun swiftc -swift-version 5 -parse-as-library -target arm64-apple-ios26.0-simulator -sdk "$sdk" main.swift -o Lab.app/Lab || exit 1
cat > Lab.app/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>local.lab</string><key>CFBundleExecutable</key><string>Lab</string><key>CFBundleName</key><string>Lab</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>CFBundleShortVersionString</key><string>1</string><key>MinimumOSVersion</key><string>26.0</string><key>UILaunchScreen</key><dict/><key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict></dict></plist>
P
if [ "$SDK" = 26 ]; then xcrun vtool -set-build-version 7 26.0 26.5 -replace -output Lab.app/Lab2 Lab.app/Lab && mv Lab.app/Lab2 Lab.app/Lab; fi
xcrun vtool -show-build Lab.app/Lab | tee out/build.txt
codesign -f -s - Lab.app
set +x
phone=$(xcrun simctl list devices available | sed -n '/iOS 27.2/,$p' | grep -E 'iPhone 17 \(' | head -1 | grep -oE '[0-9A-F-]{36}')
xcrun simctl boot "$phone"; xcrun simctl bootstatus "$phone" -b > /dev/null
xcrun simctl install "$phone" Lab.app
xcrun simctl launch "$phone" local.lab -variant F > /dev/null; sleep 12
xcrun simctl io "$phone" recordVideo --codec h264 --force out/lab.mp4 & rec=$!
sleep 2
for v in $VARIANTS; do
  echo "$(date +%s.%N | cut -c1-14) $v" >> out/times.txt
  xcrun simctl launch --terminate-running-process "$phone" local.lab -variant $v > /dev/null; sleep 5.5
done
kill -INT $rec; wait $rec
xcrun simctl spawn "$phone" log show --last 4m --style compact --predicate 'process == "Lab" AND eventMessage CONTAINS "zoom transition"' > out/zoom.txt 2>&1
cat out/times.txt; grep -c "nil view" out/zoom.txt; cut -c1-140 out/zoom.txt
