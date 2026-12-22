import Foundation

let key = "ABCDEFGH12345678"
let text = #"{"beginDate":"2026-12-01","openid":"示例"}"#
let sealed = "21HGFEDCBA8765431xb2j97UXG6aJA5P176EeLA+f5hpUA0ojq1nJbVC3xo069Cfiktq8wmH0B78XpSo"
let envelope = CardEnvelope(cipher: CardCipher())
precondition(envelope.seal(text, key: key) == sealed, "加密结果不一致")
precondition(envelope.open(sealed) == text, "解密结果不一致")
print("加密核对通过")
