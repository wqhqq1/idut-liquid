#!/bin/bash
# 在 Mac 上核对系统加密库算出来的结果，和学校网页程序的一致。
cd "$(dirname "$0")/../.." && mkdir -p build/check && swiftc -o build/check/cipher \
  Shared/Core/JSON.swift Shared/Core/CardEnvelope.swift Shared/Net/CardCipher.swift tools/cipher-check/main.swift && build/check/cipher
