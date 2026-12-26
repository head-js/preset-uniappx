/**
 * 遵循 preset-ios 的 DeviceInfoEntry 规范。
 * 原生类型增加 Native 前缀，避免与同模块中 UTS 生成的 DeviceInfoEntry 重名。
 */
public struct NativeDeviceInfoEntry: Equatable {
    public let key: String
    public let value: String
    public let label: String

    public init(key: String, value: String, label: String) {
        self.key = key
        self.value = value
        self.label = label
    }
}
