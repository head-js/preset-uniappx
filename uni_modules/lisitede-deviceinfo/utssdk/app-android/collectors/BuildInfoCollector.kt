package com.lisitede.preset.deviceinfo.collectors

import android.os.Build
import com.lisitede.preset.deviceinfo.DeviceInfoEntry

/** 仅提取 preset-android 中本次 PoC 所需的六项，保留 Info / Collector 分层。 */
internal data class BuildInfo(
    val brand: DeviceInfoEntry,
    val model: DeviceInfoEntry,
    val manufacturer: DeviceInfoEntry,
    val version_release: DeviceInfoEntry,
    val fingerprint: DeviceInfoEntry,
    val version_incremental: DeviceInfoEntry
)

/**
 * 这六项均为 Build 静态字符串，无权限申请、SDK 初始化或额外采集。
 * 未来增加字段时沿用原生库的分层；本次不带入 serial 等无关读取。
 * API 版本与注释由最终 review 核对。
 */
internal class BuildInfoCollector {
    fun getBuildInfo(): BuildInfo = BuildInfo(
        brand = DeviceInfoEntry("brand", Build.BRAND, "Brand"),
        model = DeviceInfoEntry("model", Build.MODEL, "Model"),
        manufacturer = DeviceInfoEntry("manufacturer", Build.MANUFACTURER, "Manufacturer"),
        version_release = DeviceInfoEntry("version_release", Build.VERSION.RELEASE, "Android Version"),
        fingerprint = DeviceInfoEntry("fingerprint", Build.FINGERPRINT, "Fingerprint"),
        version_incremental = DeviceInfoEntry("version_incremental", Build.VERSION.INCREMENTAL, "Version Incremental")
    )
}
