#!/bin/bash
# 在 Linux（例如容器 swift:6.2-noble）里编译 Core 并跑测试。
cd "$(dirname "$0")" && ln -sfn ../../../iDUT.swiftpm/Core Sources/Core && swift test --scratch-path "${1:-/tmp/core}"
