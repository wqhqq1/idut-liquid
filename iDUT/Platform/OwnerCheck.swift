import LocalAuthentication

/// 花玉兰卡里的钱之前，用面容 ID、触控 ID 或锁屏密码确认是本人。
enum OwnerCheck {
    enum Outcome { case passed, refused, unavailable }

    static func ask(_ reason: String) async -> Outcome {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return .unavailable }
        let isOwner = try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        return isOwner == true ? .passed : .refused
    }

    /// 这台设备会用哪种方式。没设锁屏密码时为空。
    static var name: String? {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return nil }
        switch context.biometryType {
        case .faceID: return "面容 ID"
        case .touchID: return "触控 ID"
        default: return "锁屏密码"
        }
    }
}
