#!/bin/bash
# 在 Linux（例如容器 swift:6.2-noble）里编译 Core 和共用的数据模型，并跑测试。
cd "$(dirname "$0")" && rm -rf Sources/Core && mkdir -p Sources/Core && ln -s ../../../../Shared/Core Sources/Core/App && ln -s ../../../../Shared/Model Sources/Core/Model && swift test --scratch-path "${1:-/tmp/core}"
