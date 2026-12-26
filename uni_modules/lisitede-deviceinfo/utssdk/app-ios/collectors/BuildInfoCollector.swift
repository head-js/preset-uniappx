import Darwin
import Foundation
import UIKit

struct BuildInfo {
    let brand: NativeDeviceInfoEntry
    let model: NativeDeviceInfoEntry
    let manufacturer: NativeDeviceInfoEntry
    let version_release: NativeDeviceInfoEntry
    let fingerprint: NativeDeviceInfoEntry
    let version_incremental: NativeDeviceInfoEntry
}

/**
 * 六项均在 Swift 原生侧构造，无需权限申请。
 * brand / manufacturer 是 Apple 平台常量；model 保留硬件型号标识，不映射营销名称。
 * version_release 是当前系统版本；两个 Android 构建字段本轮不映射，保留空字符串。
 * Repo / UTS 只传递这些原生条目，不在桥接或页面层补值。
 */
final class BuildInfoCollector {
    func getBuildInfo() -> BuildInfo {
        BuildInfo(
            brand: NativeDeviceInfoEntry(key: "brand", value: "Apple", label: "Brand"),
            model: NativeDeviceInfoEntry(key: "model", value: readModel(), label: "Model"),
            manufacturer: NativeDeviceInfoEntry(key: "manufacturer", value: "Apple", label: "Manufacturer"),
            version_release: NativeDeviceInfoEntry(key: "version_release", value: UIDevice.current.systemVersion, label: "iOS Version"),
            fingerprint: NativeDeviceInfoEntry(key: "fingerprint", value: "", label: "Fingerprint"),
            version_incremental: NativeDeviceInfoEntry(key: "version_incremental", value: "", label: "Version Incremental")
        )
    }

    private func readModel() -> String {
#if targetEnvironment(simulator)
        // 模拟器的 hw.machine 是宿主 CPU 架构；这里读取其模拟的设备型号。
        return ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? ""
#else
        var size: size_t = 0
        guard sysctlbyname("hw.machine", nil, &size, nil, 0) == 0, size > 0 else {
            return ""
        }
        var machine = [CChar](repeating: 0, count: size)
        let result = machine.withUnsafeMutableBufferPointer { buffer in
            sysctlbyname("hw.machine", buffer.baseAddress, &size, nil, 0)
        }
        guard result == 0 else { return "" }
        return String(cString: machine)
#endif
    }
}
