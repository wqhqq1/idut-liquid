#!/bin/bash
cd "$(dirname "$0")"; mkdir -p ../../out
plist() { # 文件 例外的写法
  cat > "$1" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>local.idut.probe.$3</string><key>CFBundleName</key><string>p</string>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsArbitraryLoadsInWebContent</key><true/><key>NSExceptionDomains</key><dict>
<key>dlut.edu.cn</key><dict><key>NSExceptionAllowsInsecureHTTPLoads</key><true/><key>NSIncludesSubdomains</key><true/></dict>
$2</dict></dict></dict></plist>
P
}
rule() { echo "<key>$1</key><dict><key>NSExceptionAllowsInsecureHTTPLoads</key><true/></dict>"; }
plist none.plist "" none; plist ip.plist "$(rule 202.118.65.138)" ip; plist cidr.plist "$(rule 202.118.65.138/32)" cidr
phone=$(xcrun simctl list devices available | grep -E 'iPhone 17 \(' | head -1 | grep -oE '[0-9A-F-]{36}')
xcrun simctl boot "$phone"; xcrun simctl bootstatus "$phone" -b > /dev/null
{
  for kind in none ip cidr; do
    xcrun -sdk iphonesimulator swiftc -target arm64-apple-ios26.0-simulator main.swift -o "sim-$kind" -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$kind.plist" &&
      codesign -f -s - "sim-$kind" && xcrun simctl spawn "$phone" "$PWD/sim-$kind" "sim-$kind"
    swiftc main.swift -o "mac-$kind" -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$kind.plist" && "./mac-$kind" "mac-$kind"
  done
} 2>&1 | tee ../../out/ats.txt
