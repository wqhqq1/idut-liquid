// Linux 没有 CryptoKit，这里给出同名的最小实现，只供检查使用，不进应用。
import Foundation

public struct SymmetricKey { let bytes: [UInt8]; public init(data: Data) { bytes = [UInt8](data) } }
public struct SHA256 {
    static let k: [UInt32] = {
        var primes: [Int] = [], n = 2
        while primes.count < 64 { if !primes.contains(where: { n % $0 == 0 }) { primes.append(n) }; n += 1 }
        return primes.map { UInt32((pow(Double($0), 1.0 / 3).truncatingRemainder(dividingBy: 1)) * 4294967296) }
    }()
    static func hash(_ message: [UInt8]) -> [UInt8] {
        var h: [UInt32] = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]
        var m = message + [0x80]
        while m.count % 64 != 56 { m.append(0) }
        let bits = UInt64(message.count) * 8
        for i in (0..<8).reversed() { m.append(UInt8((bits >> (UInt64(i) * 8)) & 0xff)) }
        func r(_ x: UInt32, _ n: UInt32) -> UInt32 { (x >> n) | (x << (32 - n)) }
        for off in stride(from: 0, to: m.count, by: 64) {
            var w = [UInt32](repeating: 0, count: 64)
            for t in 0..<16 { for b in 0..<4 { w[t] = (w[t] << 8) | UInt32(m[off + t * 4 + b]) } }
            for t in 16..<64 {
                let s0 = r(w[t-15], 7) ^ r(w[t-15], 18) ^ (w[t-15] >> 3), s1 = r(w[t-2], 17) ^ r(w[t-2], 19) ^ (w[t-2] >> 10)
                w[t] = w[t-16] &+ s0 &+ w[t-7] &+ s1
            }
            var v = h
            for t in 0..<64 {
                let s1 = r(v[4], 6) ^ r(v[4], 11) ^ r(v[4], 25), ch = (v[4] & v[5]) ^ (~v[4] & v[6])
                let t1 = v[7] &+ s1 &+ ch &+ k[t] &+ w[t]
                let s0 = r(v[0], 2) ^ r(v[0], 13) ^ r(v[0], 22), maj = (v[0] & v[1]) ^ (v[0] & v[2]) ^ (v[1] & v[2])
                v = [t1 &+ s0 &+ maj, v[0], v[1], v[2], v[3] &+ t1, v[4], v[5], v[6]]
            }
            for i in 0..<8 { h[i] = h[i] &+ v[i] }
        }
        return h.flatMap { x in (0..<4).map { UInt8((x >> (24 - UInt32($0) * 8)) & 0xff) } }
    }
}
public struct HMAC<H> {
    public static func authenticationCode(for data: Data, using key: SymmetricKey) -> [UInt8] {
        var k = key.bytes.count > 64 ? SHA256.hash(key.bytes) : key.bytes
        k += [UInt8](repeating: 0, count: 64 - k.count)
        return SHA256.hash(k.map { $0 ^ 0x5c } + SHA256.hash(k.map { $0 ^ 0x36 } + [UInt8](data)))
    }
}

/// 体育平台签名用到的旧摘要。
public enum Insecure {
    public enum SHA1 {
        public static func hash(data: Data) -> [UInt8] {
            var h: [UInt32] = [0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0]
            let m = padded([UInt8](data))
            for off in stride(from: 0, to: m.count, by: 64) {
                var w = (0..<16).map { t in (0..<4).reduce(UInt32(0)) { ($0 << 8) | UInt32(m[off + t * 4 + $1]) } }
                for t in 16..<80 { w.append(rotate(w[t-3] ^ w[t-8] ^ w[t-14] ^ w[t-16], 1)) }
                var v = h
                for t in 0..<80 {
                    let (f, k): (UInt32, UInt32) = t < 20 ? ((v[1] & v[2]) | (~v[1] & v[3]), 0x5A827999)
                        : t < 40 ? (v[1] ^ v[2] ^ v[3], 0x6ED9EBA1)
                        : t < 60 ? ((v[1] & v[2]) | (v[1] & v[3]) | (v[2] & v[3]), 0x8F1BBCDC) : (v[1] ^ v[2] ^ v[3], 0xCA62C1D6)
                    v = [rotate(v[0], 5) &+ f &+ v[4] &+ k &+ w[t], v[0], rotate(v[1], 30), v[2], v[3]]
                }
                for i in 0..<5 { h[i] = h[i] &+ v[i] }
            }
            return h.flatMap { x in (0..<4).map { UInt8((x >> (24 - UInt32($0) * 8)) & 0xff) } }
        }
    }

    private static func rotate(_ x: UInt32, _ n: UInt32) -> UInt32 { (x << n) | (x >> (32 - n)) }

    private static func padded(_ message: [UInt8]) -> [UInt8] {
        var m = message + [0x80]
        while m.count % 64 != 56 { m.append(0) }
        let bits = UInt64(message.count) * 8
        return m + (0..<8).reversed().map { UInt8((bits >> (UInt64($0) * 8)) & 0xff) }
    }
}
