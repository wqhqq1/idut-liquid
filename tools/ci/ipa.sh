#!/bin/bash
# 编译真机版并打成没有正式签名的 ipa，装机前要用自己的 Apple ID 签名。
mkdir -p out/ipa/Payload
xcodebuild -project iDUT.xcodeproj -scheme iDUT -configuration Release -destination "generic/platform=iOS" -derivedDataPath build-device \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build > out/ipa/build.log 2>&1
status=$?
grep -E "(error|warning): " out/ipa/build.log | sed "s|$PWD/||" | sort -u | head -60
[ $status = 0 ] || exit $status
app=$(find build-device/Build/Products -maxdepth 2 -name '*.app' | head -1)
cp -R "$app" out/ipa/Payload/
# 用临时签名把“共享容器”这项权限写进去。签名工具会读到它，再换成你自己的签名。
codesign -f -s - --entitlements Config/Widgets.entitlements --generate-entitlement-der out/ipa/Payload/iDUT.app/PlugIns/iDUTWidgets.appex &&
  codesign -f -s - --entitlements Config/LockWidgets.entitlements --generate-entitlement-der out/ipa/Payload/iDUT.app/PlugIns/iDUTLockWidgets.appex &&
  codesign -f -s - --entitlements Config/ProtectedWidgets.entitlements --generate-entitlement-der out/ipa/Payload/iDUT.app/PlugIns/iDUTProtectedWidgets.appex &&
  codesign -f -s - --entitlements Config/App.entitlements --generate-entitlement-der out/ipa/Payload/iDUT.app || exit 1
for bundle in out/ipa/Payload/iDUT.app out/ipa/Payload/iDUT.app/PlugIns/*.appex; do codesign -d --entitlements - "$bundle" 2>&1; done | tee out/ipa/entitlements.txt
cd out/ipa && plutil -p Payload/iDUT.app/Info.plist > info-plist.txt && lipo -info Payload/iDUT.app/iDUT
zip -qry iDUT-unsigned.ipa Payload && rm -rf Payload && ls -la
