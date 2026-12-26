package com.lisitede.preset.deviceinfo

/** 与 preset-android 的条目规范一致；所有字段均为字符串。 */
data class DeviceInfoEntry(
    val key: String,
    val value: String,
    val label: String
)
