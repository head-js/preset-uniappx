/** 保留 Repo → Collector → Entry 分层，公开返回字符串条目数组。 */
public final class DeviceInfoRepository {
    private let buildInfoCollector = BuildInfoCollector()

    public init() {}

    public func getProfile() -> [NativeDeviceInfoEntry] {
        print("[DeviceInfoBridge] iOS native Repo: getProfile")
        let build = buildInfoCollector.getBuildInfo()
        return [build.brand, build.model, build.manufacturer]
    }

    public func getFingerprint() -> [NativeDeviceInfoEntry] {
        print("[DeviceInfoBridge] iOS native Repo: getFingerprint")
        let build = buildInfoCollector.getBuildInfo()
        return [build.version_release, build.fingerprint, build.version_incremental]
    }
}
