#!/bin/bash
# 在 Linux 上对整个应用做类型检查。界面框架用 stubs/ 里的声明桩代替，所以只能查出类型、拼写和并发标注错误，
# 不能代替 Xcode 编译。在容器 swift:6.2-noble 里运行。
set -e
here=$(cd "$(dirname "$0")" && pwd); out=/tmp/ui-check; mkdir -p $out/mod $out/src
flags="-swift-version 5 -parse-as-library -I $out/mod"
for m in UIKit WebKit Security GameController SwiftUI; do
  if [ "$here/stubs/$m.swift" -nt "$out/mod/$m.swiftmodule" ]; then
    swiftc $flags -emit-module -module-name $m -emit-module-path $out/mod/$m.swiftmodule "$here/stubs/$m.swift" 2>&1 | grep -E "error" || true
  fi
done
swiftc $flags -emit-module -module-name CryptoKit -emit-module-path $out/mod/CryptoKit.swiftmodule "$here/../linux-check/Sources/CryptoKit/Shim.swift"
rm -rf $out/src/*; cp -r "$here"/../../iDUT.swiftpm/{App,Core,Platform,Design,Features} $out/src/
# Linux 没有 Swift 与 CoreFoundation 的自动桥接，也没有文件保护选项，检查前换成等价写法。
sed -i -E 's/ as CFDictionary/.cf/g; s/ as CFData/.cf/g; s/(kSec[A-Za-z]+) as String/\1.s/g; s/\(encrypted as Data\)/encrypted.d/' $out/src/Platform/KeychainStore.swift
sed -i 's/, .completeFileProtection//' $out/src/Platform/LocalCache.swift
sed -i '1i import FoundationNetworking' $out/src/Platform/URLSessionTransport.swift
swiftc $flags -typecheck -module-name AppModule $(find $out/src -name '*.swift') "$@"
