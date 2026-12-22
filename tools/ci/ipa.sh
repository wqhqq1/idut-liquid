#!/bin/bash
# 编译真机版并打成未签名的 ipa，装机前要用自己的 Apple ID 签名。
set -eo pipefail
mkdir -p out/ipa/Payload
cd iDUT.swiftpm
scheme=$(xcodebuild -list -json 2>/dev/null | python3 -c 'import json,sys; d=json.load(sys.stdin); print((d.get("workspace") or d.get("project"))["schemes"][0])')
xcodebuild -scheme "$scheme" -configuration Release -destination "generic/platform=iOS" -derivedDataPath ../build-device \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build > ../out/ipa/build.log 2>&1 || { grep -E "error: " ../out/ipa/build.log | sort -u; exit 1; }
cd ..
app=$(find build-device/Build/Products -maxdepth 2 -name '*.app' | head -1)
cp -R "$app" out/ipa/Payload/
(cd out/ipa && zip -qry iDUT-unsigned.ipa Payload && rm -rf Payload && ls -la)
