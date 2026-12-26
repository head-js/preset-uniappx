package com.lisitede.preset.deviceinfo

import android.util.Log
import com.lisitede.preset.deviceinfo.collectors.BuildInfoCollector

/**
 * 按 preset-android 的 Repo 分组保留本次六项。
 * 所选 Collector 无 Context 依赖，因此不引入原 Repo 其他采集器所需的 Context。
 */
class DeviceInfoRepository {
    private val buildInfoCollector = BuildInfoCollector()

    fun getProfile(): Array<DeviceInfoEntry> {
        Log.i("DeviceInfoBridge", "Android native Repo: getProfile")
        val build = buildInfoCollector.getBuildInfo()
        return arrayOf(build.brand, build.model, build.manufacturer)
    }

    fun getFingerprint(): Array<DeviceInfoEntry> {
        Log.i("DeviceInfoBridge", "Android native Repo: getFingerprint")
        val build = buildInfoCollector.getBuildInfo()
        return arrayOf(build.version_release, build.fingerprint, build.version_incremental)
    }
}
