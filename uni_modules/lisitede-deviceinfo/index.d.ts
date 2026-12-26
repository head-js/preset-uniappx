/** 与 Kotlin / Swift DeviceInfoEntry 一致的公开数据结构。 */
export interface DeviceInfoEntry {
  key: string;
  /** 原生空字符串原样保留。 */
  value: string;
  label: string;
}

/** 按原生 Repo 返回顺序读取条目，不筛选、排序或补齐。 */
export declare function getDeviceInfoSync(): DeviceInfoEntry[];
