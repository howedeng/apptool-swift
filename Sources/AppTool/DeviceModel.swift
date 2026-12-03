import Foundation

#if canImport(UIKit)
import UIKit
#endif

/// 机型标识：iPhone15,3 / iPad13,1 / Mac14,2 这种硬件型号。
///
/// 为什么不直接 `UIDevice.current.model`：它只返回 "iPhone"，拿不到具体型号，
/// 而机型分布正是最常看的一栏。
///
/// 隐私说明：这是设备指纹的一部分。单独用它不能识别个人，
/// 但与语言、版本号组合在用户量小的时候会接近可识别。
/// 只在需要机型分布时上报，并在 App 隐私里如实申报「诊断数据」。
enum DeviceModel {
    /// 取不到时返回空串，服务端按空值处理，不影响事件入库。
    static func current() -> String {
        #if os(macOS) && !targetEnvironment(macCatalyst)
        // Mac 上 uname 只给到 arm64 / x86_64，用 hw.model 才有 Mac14,2 这样的型号
        if let model = sysctlString("hw.model"), !model.isEmpty {
            return model
        }
        #else
        // 模拟器的 uname 返回的是宿主架构（arm64），要用环境变量拿模拟的机型
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"],
           !simulated.isEmpty {
            return simulated
        }
        #endif

        var info = utsname()
        guard uname(&info) == 0 else { return "" }
        return withUnsafePointer(to: &info.machine) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
    }

    #if os(macOS) && !targetEnvironment(macCatalyst)
    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }
    #endif
}
