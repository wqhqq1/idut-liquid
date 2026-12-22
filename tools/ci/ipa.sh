#!/bin/bash
# 编译真机版并打成未签名的 ipa，装机前要用自己的 Apple ID 签名。
mkdir -p out/ipa/Payload
xcodebuild -project iDUT.xcodeproj -scheme iDUT -configuration Release -destination "generic/platform=iOS" -derivedDataPath build-device \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build > out/ipa/build.log 2>&1
status=$?
grep -E "(error|warning): " out/ipa/build.log | sed "s|$PWD/||" | sort -u | head -60
[ $status = 0 ] || exit $status
app=$(find build-device/Build/Products -maxdepth 2 -name '*.app' | head -1)
cp -R "$app" out/ipa/Payload/
cd out/ipa && plutil -p Payload/*.app/Info.plist > info-plist.txt && lipo -info Payload/iDUT.app/iDUT
zip -qry iDUT-unsigned.ipa Payload && rm -rf Payload && ls -la
