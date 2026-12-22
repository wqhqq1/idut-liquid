@_exported import Foundation
func nope() -> Never { fatalError() }
public typealias OSStatus = Int32
public final class CFData {}; public final class CFDictionary {}; public final class CFString {}; public final class SecKey {}; public typealias CFTypeRef = AnyObject
extension Data { public var cf: CFData { nope() } }; extension Dictionary where Key == String, Value == Any { public var cf: CFDictionary { nope() } }; extension CFString { public var s: String { nope() } }; extension CFData { public var d: Data { nope() } }
public let errSecSuccess: OSStatus = 0
public let kSecClass = CFString(), kSecClassGenericPassword = CFString(), kSecAttrService = CFString(), kSecAttrAccount = CFString(), kSecReturnData = CFString(), kSecMatchLimit = CFString(), kSecMatchLimitOne = CFString(), kSecValueData = CFString(), kSecAttrAccessible = CFString(), kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly = CFString(), kSecAttrKeyType = CFString(), kSecAttrKeyTypeRSA = CFString(), kSecAttrKeyClass = CFString(), kSecAttrKeyClassPublic = CFString(), kSecAttrKeySizeInBits = CFString()
public func SecItemCopyMatching(_ q: CFDictionary, _ r: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus { nope() }
@discardableResult public func SecItemDelete(_ q: CFDictionary) -> OSStatus { nope() }
public func SecItemAdd(_ q: CFDictionary, _ r: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus { nope() }
public func SecKeyCreateWithData(_ d: CFData, _ a: CFDictionary, _ e: UnsafeMutablePointer<Int>?) -> SecKey? { nope() }
public struct SecKeyAlgorithm { public static let rsaEncryptionPKCS1 = SecKeyAlgorithm() }
public func SecKeyCreateEncryptedData(_ k: SecKey, _ a: SecKeyAlgorithm, _ d: CFData, _ e: UnsafeMutablePointer<Int>?) -> CFData? { nope() }
