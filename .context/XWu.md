# X物（XWu）APK 调查与 uni-app x + Vapor 重构技术报告

调查日期：2026-12-23。本文说明 X物 APK 的技术架构、原生桥、设备信息、热更新和埋点实现，并评估 uni-app x + Vapor 重构中的原生扩展、模块规范、UI 热更新及观测云接入方案。

**新项目的约束已经确定：全新重构，只采用 uni-app x + Vapor；没有传统 uni-app 兼容需求，也不设计旧桥的兼容层。** 下文出现传统 uni-app、Native.js、Weex、UniModule 和 WebView，是为解释被调查 APK 的事实，以及回答此前对技术边界的提问，不能据此推导为新项目推荐。

本文明确区分三类信息：

- **已确认事实**：包内配置、业务调用、反编译原生实现、官方文档和固定版本源码能够支持的结论。
- **技术方案建议**：结合新项目约束提出的实现选择，尚未作为项目功能落地。
- **待验证事项**：需要目标版本编译、测试设备运行或接收端数据验证的部分，不写成已实现或已成功。

调查采用 APK 静态分析、官方文档和固定版本插件源码。权限与隐私状态仅用于解释代码执行条件；未安装运行样本、请求业务后台或集成观测云 SDK。

### 阅读导航

| 部分 | 内容 |
| --- | --- |
| 1 | APK 样本信息、反编译范围、实际技术栈、三类桥、设备/OAID/GAID、样本 WGT 更新完整链 |
| 2 | Native、桥、插件与反射的区别；新增自有能力；Android/iOS；uni_modules 目录、命名、元数据、依赖 |
| 3 | WGT 的含义；Vapor 原生 UI 和脚本运行方式；可热更新与必须整包更新的矩阵；编译规则约束 |
| 4 | 自定义 trackEvent、uni统计 2.0、Banner 计数、U-Link、27 个调用点及全部事件字段 |
| 5 | 观测云 0.3.0 UTS/Native 链、Vapor 不匹配点、分项能力、实施建议、验证边界 |
| 6 | 新项目架构决策、资料索引与官方来源 |

### 关键结论

| 主题 | 本轮结论 |
| --- | --- |
| 样本框架 | X物 1.1.32 主业务为传统 uni-app / Vue 2，主体 WebView，局部 nvue；不是 uni-app x |
| 新项目框架 | uni-app x + Vapor，全新重构；业务采用组合式，平台能力放入 UTS 插件 |
| 自有原生能力 | DCloud 提供 UTS 插件机制与调用边界；我们定义公共接口并实现两端能力，或复用供应商插件 |
| GAID | 样本有 DCloud 广告与个推 GTC 两条原生代码路径；其中 GTC 使用 Binder；不等于业务事件 deviceId |
| 样本热更新 | 已有 uni-upgrade-center 查询、WGT 下载/安装、静默/强制分支和重启处理 |
| 新项目 UI 热更新 | Vapor 字节码资源可在受支持的 Android/iOS 基座上通过 WGT 更新；不是 WebView 云端页面替换 |
| 样本埋点 | 自定义业务事件 HTTP 上报 + DCloud uni统计 2.0；另有 Banner 点击计数和 U-Link 接入代码 |
| 观测云 | 官方 UTS API 与 Native SDK 可复用；Vapor 需自有组合式采集层；全自动点击和回放未验证 |

## 1. APK 反编译、架构、设备信息与样本更新链

调查对象：用户提供的 `com.jizhoukeji.xwu_1.1.32.apk`。本报告只根据这个安装包判断，不使用当前工作区源码推断它的技术栈。

**可以反编译。业务主体是传统 uni-app / Vue 2，而不是 uni-app x。Android 交互主要通过 HTML5+ Native.js 和 uni 原生插件完成。设备信息存在明确的业务上传链；GAID 存在于原生 SDK 的两条不同路径。WGT 热更新已接入业务生命周期，支持静默和强制更新分支。**

本次是静态分析：没有安装或运行 APK，没有登录，也没有请求应用业务后台或 uniCloud 更新接口。因此“存在调用链”与“某台设备本次运行已采集、已上传、已更新”需要区别。

### 1.1. 样本与反编译范围

| 项目 | 结果 |
| --- | --- |
| 应用 / 包名 | X物 / `com.jizhoukeji.xwu` |
| APK 版本 | `1.1.32` / versionCode `312` |
| DCloud appid | `__UNI__4A6AEBC` |
| 文件大小 | 62,446,607 bytes，约 59.55 MiB |
| SHA-256 | `9d0fc860805598e87202f701cafde8af71f56fcbd1f442ffe08948d7d9729e4c` |
| Android | minSdk 24，targetSdk 30，compileSdk 36 |
| CPU 架构 | `arm64-v8a`、`armeabi-v7a`；未打包 x86/x86_64 库 |
| 主 DEX | `classes.dex` 至 `classes4.dex`，共 4 个 |
| 原生库 | 40 个 SO，两个 ABI 各 20 个 |
| 启动 | `io.dcloud.application.DCloudApplication` → `io.dcloud.PandoraEntry` |

证据：样本元数据（原证据 `apk-investigation/xwu-1.1.32/evidence/sample-metadata.json`）、aapt badging（原证据 `apk-investigation/xwu-1.1.32/evidence/badging.txt`）、AndroidManifest 解码树（原证据 `apk-investigation/xwu-1.1.32/evidence/AndroidManifest.xmltree.txt`）、完整 ZIP 文件清单（原证据 `apk-investigation/xwu-1.1.32/evidence/zip-inventory.tsv`）。

使用 JADX 1.5.7 得到 **12,687 个 Java 文件**。这个数字包含内部类拆分，不能当成原始 Java 源文件数量。JADX 退出码为 3，日志汇总 **102 个错误**；部分混淆方法存在反编译失败、伪代码或 `Method not decompiled`，不能把全部输出当作可重新编译的完整源码。

业务 `app-service.js` 和 `app-view.js` 是可读的压缩 JavaScript，可以直接格式化，部分日志保留 `utils/*.js`、`App.vue`、页面 `.vue`、升级插件 `.ts` 的原文件名和行号。已将业务主文件格式化，并拆出 136 个重点 webpack 模块，另提取启动模块和环境配置模块；这些是编译产物的整理，不是恢复了原始 Vue/TS 工程。没有发现可直接恢复整个工程的 source map。

另有 `assets/39285EFA.dex`，文件头不是标准 DEX 头，JADX 无法加载；还存在同名 `lib39285EFA.so`。该载荷未还原，SO 未做完整反汇编，属于静态分析的范围限制。不能据此声称整个 APK 完全无保护或已完整还原。

产物：JADX 源码目录（原证据 `apk-investigation/xwu-1.1.32/jadx/sources`）、JADX 日志（原证据 `apk-investigation/xwu-1.1.32/jadx.log`）、业务主 JS（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js`）、重点模块索引（原证据 `apk-investigation/xwu-1.1.32/evidence/js-modules-index.json`）、便于阅读的关键模块（原证据 `apk-investigation/xwu-1.1.32/evidence/readable/module-map.json`）。

### 1.2. 是否 uni-app x，以及实际架构

**主业务为传统 uni-app，使用 Vue 2 的编译和运行方式。** 相互印证的证据如下：

1. `assets/apps/__UNI__4A6AEBC/www/manifest.json` 明确有 `plus.uni-app.control = "uni-v3"`、`compilerVersion = "5.15"`，入口是 `__uniappview.html`。这里的 `uni-v3` 是 DCloud 运行控制标识，不表示 Vue 3。
2. 页面内容在 `www/app-service.js`、`www/app-view.js`，使用 webpack 模块、`$createElement`、`_self._c`、`mpType = "app"`、`new Vue(...)` 对应的构造与 `$mount()` 启动流程。
3. 基座 `assets/uni-jsframework.js` 的头部明确标注 `encode: "base64"`。按该声明解码后，可见 Vue 2 运行代码，例如 `gn.version = "2.6.11"`，以及运行信息返回 `isUniAppX: false`。包内还含其他 Vue 2 分支及 Vue 3 框架资源，不能仅用资源“存在”来判断业务使用哪一套。
4. 含 `libweexjss.so`、`libweexcore.so`、`io.dcloud.feature.weex.*`；另有 `pages/activateQuota/subnvue/retain-popup.js` 和 `subNVues` 配置，表明存在 nvue/Weex 原生渲染的局部弹层。主要 `.vue` 页面仍是 HTML/WebView 视图。

`libuts-runtime.so`、Kotlin、`io.dcloud.uts.*` 和部分 UTS 扩展 API 确实存在，但它们属于打包基座/扩展能力；**这些文件的存在本身不足以证明业务是 uni-app x**。这里有实际入口、编译页面和框架返回值的正面证据支持传统 uni-app 的判断。

证据：应用 manifest（原证据 `apk-investigation/xwu-1.1.32/evidence/app-manifest.pretty.json`）、解码后的 JS 框架（原证据 `apk-investigation/xwu-1.1.32/evidence/uni-jsframework.decoded.js`）、业务启动模块 b1dc（原证据 `apk-investigation/xwu-1.1.32/evidence/js-modules/b1dc.js`）、页面入口 HTML（原证据 `apk-investigation/xwu-1.1.32/unpacked/assets/apps/__UNI__4A6AEBC/www/__uniappview.html`）、页面与 subNVue 配置（原证据 `apk-investigation/xwu-1.1.32/unpacked/assets/apps/__UNI__4A6AEBC/www/app-config-service.js`）。

```mermaid
flowchart TD
  A[Android DCloudApplication / PandoraEntry] --> B[DCloud 基座]
  B --> C[JavaScript 业务层 app-service.js / Vue 2]
  C --> D[app-view.js / WebView 页面]
  C --> E[Weex / nvue 局部原生弹层]
  C --> F[uni API / HTML5+ Native.js / 原生插件]
  F --> G[Java / Kotlin SDK]
  G --> H[Android 系统服务 / JNI SO]
```

### 1.3. Android 部分如何 bridge

不是只有一种 bridge，至少有以下三种业务可见路径。

#### 1.3.1 uni 内置 API → Weex plus module → Java

以 `uni.getSystemInfoSync()` 为例，解码后的框架函数 `Ys()` 调用 `requireModule("plus").getSystemInfoSync()`。`WeexInstanceMgr` 注册 `plus` 模块，实际 Java 实现是 `io.dcloud.feature.weex.extend.PlusModule.getSystemInfoSync()`，用 `@JSMethod(uiThread = false)` 导出。异步版通过 `UniJSCallback.invoke()` 回传。

因此 JS 获取系统信息不需要业务自行写 JNI；DCloud 基座已经包装 Android 信息读取和 JS 对象转换。

证据：JS 框架（原证据 `apk-investigation/xwu-1.1.32/evidence/uni-jsframework.decoded.js`）、plus 模块注册（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/io/dcloud/feature/weex/WeexInstanceMgr.java`）、PlusModule（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/io/dcloud/feature/weex/extend/PlusModule.java`）。

#### 1.3.2 HTML5+ Native.js：直接从 JS 操作 Java

业务中有大量 `plus.android.importClass`、`plus.android.invoke`、`plus.android.getAttribute`、`runtimeMainActivity()`。最直观的真实例子是应用列表：

```javascript
// 按 APK 调用逻辑整理，变量名为了阅读作了替换
const activity = plus.android.runtimeMainActivity();
plus.android.importClass("android.content.pm.PackageManager");
const pm = activity.getPackageManager();
const packages = plus.android.invoke(pm, "getInstalledPackages", 0);
const size = plus.android.invoke(packages, "size");
for (let i = 0; i < size; i++) {
  const pkg = plus.android.invoke(packages, "get", i);
  const packageName = plus.android.getAttribute(pkg, "packageName");
}
```

JS 的 Java 对象代理包含对象标识；HTML5+ bridge 把 `Invocation`、动作名和参数传给原生分发层，原生执行类导入、方法调用和字段访问，再将结果包装回 JS。Java 入口为 `io.dcloud.invocation.Invocation.execute()`，进一步交给 `io.dcloud.p.x2`；其中可见 `__execStatic`、`__exec` 等动作。

证据：读取应用列表的业务代码（原证据 `apk-investigation/xwu-1.1.32/evidence/readable/installed-app-list.js`）、HTML5+ bridge（原证据 `apk-investigation/xwu-1.1.32/evidence/html5plus-bridge.js`）、Invocation（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/io/dcloud/invocation/Invocation.java`）、原生调用分发 x2（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/io/dcloud/p/x2.java`）。相机授权、跳转 Android 设置页、渠道 SDK 等也使用这类路径。

#### 1.3.3 uni 原生插件：名称注册 → 注解方法 → callback

`assets/dcloud_uniplugins.json` 明确注册两个业务插件：

| JS 插件名 | 原生类 | 插件清单版本 |
| --- | --- | --- |
| `CLSDK-ShanYanSDKModule` | `com.chuanglan.shanyan_sdk.ShanYanLoginManager` | `2.3.7.2` |
| `Pdf-Plugin` | `com.rising.plugins.pdfplugin.PdfPlugin` | `0.0.6` |

`MoudlesLoader` 读取清单，按 `name`、`class`、`type` 调用 `WXSDKEngine.registerModule()`。JS 的 `uni.requireNativePlugin(name)` 最终走 `requireModule(name)`。

闪验插件继承 `WXSDKEngine.DestroyableModule`，通过 `@JSMethod(uiThread = true)` 暴露 `init`、`getPhoneInfo`、`openLoginAuth` 等方法；Android SDK listener 返回后，用 `JSCallback.invoke()` 或 `invokeAndKeepAlive()` 回传 `{code, result}` 等数据。PDF 插件继承 `UniModule`，用 `@UniJSMethod` 暴露 `showPdf(JSONObject)`，在 Java 中启动 `PdfActivity`，通过 Intent 传 `title`、`url`、`maxScale`、`waterMark`。

证据：插件清单（原证据 `apk-investigation/xwu-1.1.32/evidence/native-plugins.pretty.json`）、模块加载器（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/io/dcloud/weex/MoudlesLoader.java`）、闪验 bridge 实现（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/com/chuanglan/shanyan_sdk/ShanYanLoginManager.java`）、PDF bridge 实现（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/com/rising/plugins/pdfplugin/PdfPlugin.java`）。

### 1.4. 设备信息、OAID 与 GAID

#### 1.4.1 明确的业务收集及上传

找到独立模块 `utils/deviceInfoUploader.js`，入口 `submitDeviceInfo()`。紧急联系人提交成功后，`pages/addEmergencyContact/index.vue` 的 `_submitDeviceInfo()` 延迟 500ms 调用它。上传器要求 `userInfo.uid || userInfo.id` 存在。

上传字段：

| 字段 | 真实来源 |
| --- | --- |
| `uid` | 本地 `userInfo.uid` / `id` |
| `deviceSystemInfo` | 完整 `JSON.stringify(uni.getSystemInfoSync())` |
| `deviceLocationInfo` | 已有定位权限时请求最新经纬度；失败或无权限时本分支实际为 `{}` |
| `deviceAppInfo` | 通过 PackageManager 实时读取已安装应用的包名数组；空或异常时退回 `installedAppList` 缓存 |

请求为 `POST /hzsx/userAppInfo/add`。默认环境固定为 `prod`，生产基地址是 `https://jizhouyoupin.com/api-web`，因此正常配置下的目标是 `https://jizhouyoupin.com/api-web/hzsx/userAppInfo/add`。这是包内请求构造的静态结果，没有向它发出请求。配置文件中残留的 `prod.versionName = 1.0.3` 不是 APK 版本，版本以 AndroidManifest 的 `1.1.32` 为准。

这里有一个值得分辨的细节：定位分支日志声称“回退使用存量定位缓存”，但实际代码并未把缓存经纬度写进上传对象，而是置为 `{}`；报告采用实际赋值行为。

此外，订单提交代码还构造 `deviceInfo` 和 `osInfo`，拼接系统信息、网络信息、系统设置、位置、用户信息等；设备信息用途不止这一个独立上传接口。

证据：设备上传器（原证据 `apk-investigation/xwu-1.1.32/evidence/readable/device-info-uploader.js`）、触发它的联系人流程（原证据 `apk-investigation/xwu-1.1.32/evidence/readable/emergency-contact-flow.js`）、应用列表读取（原证据 `apk-investigation/xwu-1.1.32/evidence/readable/installed-app-list.js`）、环境选择（原证据 `apk-investigation/xwu-1.1.32/evidence/readable/environment-config.js`）、生产环境配置（原证据 `apk-investigation/xwu-1.1.32/evidence/business-env-config.json`）、业务主代码，搜索 deviceInfo / osInfo（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js`）。

#### 1.4.2 `deviceId`、OAID、GAID 不能混为一谈

`PlusModule.getSystemInfoSync()` 的原生返回值包含：

- `oaid`：取 `DeviceInfo.oaids` 以 `|` 分隔的第一个值。
- `deviceId`：调用 `TelephonyUtil.getDCloudDeviceID(context)`。
- 型号、品牌、OS、显示参数、浏览器和应用版本等其他信息。

进一步检查 JS 框架 `Qs()`，它通过 `Object.assign({}, Js, ...)` 保留原生返回字段，并没有删除 `oaid`。所以，**当原生已成功初始化 OAID 时，业务完整序列化 `getSystemInfoSync()` 的上传路径可把 OAID 一并放入 `deviceSystemInfo`**。OAID 是否为空取决于初始化、设备支持及隐私状态，不能仅根据静态代码保证总有值。

`deviceId` 是 DCloud 的持久化设备标识：先读 `android_device_dcloud_id` 缓存；首次生成时 Android 10 及以上且 OAID 有效则优先使用 OAID，否则尝试已有 IMEI 数据，最后用随机标识；将选中值做 MD5 后保存。**它不是直接等于 GAID，也不能把它当成一定为真实 IMEI。**

OAID 初始化链为：

```text
DCloud Activity 初始化与隐私状态检查
  → io.dcloud.p.f3
  → com.bun.miitmdid.core.MdidSdkHelper.InitSdk(...)
  → IIdentifierListener / OnSupport
  → getOAID() / getVAID() / getAAID()
  → DeviceInfo.oaids = OAID|VAID|AAID
  → 缓存 android_ten_ids
  → PlusModule.getSystemInfoSync() / plus.device.getOAID()
```

`getAAID()` 这里来自 MSA/厂商标识体系，不能因为缩写相似就认定它是 Google GAID。业务主 JS 没有直接调用 `plus.device.getOAID()`，但读取系统信息可间接取得上述已初始化的 OAID。

证据：PlusModule（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/io/dcloud/feature/weex/extend/PlusModule.java`）、JS 字段合并（原证据 `apk-investigation/xwu-1.1.32/evidence/uni-jsframework.decoded.js`）、DCloud deviceId 生成（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/io/dcloud/common/util/TelephonyUtil.java`）、OAID listener 与 InitSdk（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/io/dcloud/p/f3.java`）、OAID 初始化与缓存（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/io/dcloud/a.java`）、Device API（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/io/dcloud/feature/device/DeviceFeatureImpl.java`）。

#### 1.4.3 GAID 路径 A：DCloud 广告 SDK，通过反射调用 Google API

`io.dcloud.p.n4.b(Context)` 组装原生广告设备对象，其中有 `oaid`、`gaid`、`aid`、`imei`、`imsi` 等字段。GAID 来自 `io.dcloud.p.o1.a(Context)`：

```text
检查应用 meta-data 含 com.google.android.gms.ads.APPLICATION_ID
  → 反射 com.google.android.gms.ads.identifier.AdvertisingIdClient
  → getAdvertisingIdInfo(context)
  → Info.getId()
  → 返回 GAID；异常或前提不成立返回空字符串
```

**当前 APK 的 AndroidManifest 未声明上述 APPLICATION_ID。** 在四个主 DEX 的反编译结果中，也未找到 Google 命名空间的该 AdvertisingIdClient 实现。因此这条 DCloud 路径在当前静态配置下预期返回空字符串。注意 APK 中存在华为/荣耀同名类，它们不是 Google 的类。

这解释了为什么“在代码中找到 gaid 字段”不等于“该应用一定获取到了 GAID”。该路径也不是由 `deviceInfoUploader.js` 直接调用。

证据：DCloud GAID 获取器 o1（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/io/dcloud/p/o1.java`）、广告设备对象 n4（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/io/dcloud/p/n4.java`）、解码后的 AndroidManifest（原证据 `apk-investigation/xwu-1.1.32/evidence/AndroidManifest.xmltree.txt`）。

#### 1.4.4 GAID 路径 B：个推 GTC，通过 Android Binder 访问 GMS

这条更关键，因为它**不依赖 APK 自己打包 Google AdvertisingIdClient 类**。实现位于 `com.getui.gtc.dim.c.a.e(Context)`：

1. 检查不在主线程。
2. 构造 action `com.google.android.gms.ads.identifier.service.START`，package 指定 `com.google.android.gms`。
3. 使用 `Context.bindService()` 连接设备上的 Google Play 服务。
4. 等待 `IBinder`，在接口 `com.google.android.gms.ads.identifier.internal.IAdvertisingIdService` 上执行 `transact(1, ...)`，读回字符串。
5. 解绑服务；连接失败或异常返回空字符串。

GTC 的 DIM 调度器把 key **`dim-2-1-8-1`** 分发到这个方法。在 `com.getui.gtc.h.c` 的注册 GTC ID 请求中，该 key 的非空结果被写入名为 **`androidAid`** 的字段，再用于 `gtc.as` 服务的 `POST /cidserver/getcid` 请求对象。这个字段在本调用链里来自 Google 广告 ID 获取器，不能仅按名字把它理解成 `Settings.Secure.ANDROID_ID`；后者在 DIM 中另有读取方法。

可追踪链：

```text
GTC 注册流程 com.getui.gtc.h.c
  → DimManager.get(key="dim-2-1-8-1")
  → DIM 缓存 / 系统调用开关 / provider 调度
  → com.getui.gtc.dim.b.g，case 38
  → com.getui.gtc.dim.c.a.e(context)
  → bindService(Google AdvertisingIdService)
  → IBinder.transact(1)
  → 非空结果用于请求字段 androidAid
```

这里是 **Java → Google Play 服务进程中的绑定服务**，属于 Android Binder 进程间调用；它与前面 **JS → Java 的 uni bridge** 是不同层次。该调用可以在推送 SDK 内部完成，不需要先把 GAID 返回给业务 JS。

结论是：**APK 含可达的 SDK GAID 获取和请求组装链，不能断言“没有 GAID 能力”；但能否实际取到值，仍受设备是否有 GMS、服务返回结果、SDK 配置、缓存和运行时隐私状态等条件影响。没有动态证据证明某台设备上已经读取或上传了 GAID。** Manifest 也未声明 `com.google.android.gms.permission.AD_ID`；这个事实本身不足以取代上述实际实现分析。

证据：Binder 获取实现及内部 IInterface（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/com/getui/gtc/dim/c/a.java`）、DIM 分发器 g（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/com/getui/gtc/dim/b/g.java`）、GTC 注册请求，androidAid 字段（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/com/getui/gtc/h/c.java`）、DIM 请求与缓存参数（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/com/getui/gtc/dim/DimRequest.java`）。

#### 1.4.5 相关权限与判断边界

Manifest 声明了 `READ_PHONE_STATE`、`QUERY_ALL_PACKAGES`、位置、联系人、相机、存储/媒体等权限。代码还包含隐私弹窗配置及部分状态检查。这些声明和分支构成设备读取的运行条件；实际结果仍取决于系统版本、权限状态、设备支持和 SDK 初始化时序。

证据：权限清单（原证据 `apk-investigation/xwu-1.1.32/evidence/badging.txt`）、应用隐私弹窗配置（原证据 `apk-investigation/xwu-1.1.32/unpacked/assets/apps/__UNI__4A6AEBC/www/androidPrivacy.json`）。

### 1.5. 热更新：已接入的 WGT 资源更新

**存在，而且不只是基座自带 `install` API：业务有启动触发、服务端版本查询、下载、安装与重启的完整调用链。**

#### 1.5.1 触发条件与版本查询

`App.vue` 编译模块在 `onShow` 中初始化 ReviewMode；非审核模式时安排 **1.5 秒**延迟检查，应用退到后台会清理定时器，失败时保留重试状态。审核模式返回 true 时，代码明确跳过版本检查。ReviewMode 本身按版本、渠道/平台配置匹配并使用缓存；这里能确认行为差异，不能仅凭此推断运营意图。

版本请求先读 `uni.getSystemInfoSync()` 取得 `appId` 和 APK `appVersion`，再用 `plus.runtime.getProperty(appid)` 取当前资源 `version`。请求：

```javascript
uniCloud.callFunction({
  name: "uni-upgrade-center",
  data: {
    action: "checkVersion",
    appid,
    appVersion, // 原生安装包版本
    wgtVersion, // 当前资源包版本
  },
});
```

证据：应用生命周期（原证据 `apk-investigation/xwu-1.1.32/evidence/readable/app-lifecycle.js`）、更新查询参数（原证据 `apk-investigation/xwu-1.1.32/evidence/readable/request-update-version.js`）、审核模式匹配（原证据 `apk-investigation/xwu-1.1.32/evidence/js-modules/0cc5.js`）。

#### 1.5.2 版本结果处理与更新分流

| 服务端结果 / 标记 | 本包实际处理 |
| --- | --- |
| `code > 0` | 有可更新包，继续处理 |
| `code < 0` | 记录错误并 reject |
| `code == 0` | resolve，流程不安装更新 |
| URL 为 `cloud://` | 先通过 `uniCloud.getTempFileURL()` 转成下载地址 |
| `is_silently = true` | 直接下载，HTTP 200 后 `plus.runtime.install(tempFilePath, {force:false})` |
| 非静默 | 缓存 `__package_info__`，打开 `uni-upgrade-center-app/pages/upgrade-popup` |

静默分支没有显式调用 restart；不能把它描述成“安装后马上无感切换正在运行的代码”。它证明后台下载安装能力，何时使用新资源要看后续重启/重新加载。

证据：检查与分流（原证据 `apk-investigation/xwu-1.1.32/evidence/readable/check-update.js`）。

#### 1.5.3 WGT 下载、安装、重启

升级弹窗明确区分 `type === "wgt"` 与 `type === "native_app"`。WGT 路径用 `uni.downloadFile()` 下载；若临时文件没有 `.wgt` 后缀，则复制成 `new_wgt_<timestamp>.wgt` 后交给安装器。它还有下载进度、30 秒无进展超时、取消下载、缓存已有下载文件和失败提示。

安装调用是：

```javascript
plus.runtime.install(tempFilePath, { force: false }, onSuccess, onFailure);
```

Android WGT 下载成功后会进入 `installPackage()`；若 `is_mandatory` 为 true，安装成功后延迟约 **1 秒**调用 `plus.runtime.restart()`，并拦截返回键。非强制 WGT 可保留已安装状态，由用户后续重启。`force:false` 是安装参数，不能据此把它误判为“没有强制更新”；是否强制由独立字段 `is_mandatory` 决定。

`RuntimeFeatureImpl.execute()` 的 install 分支接收 JS 调用，把路径转换后交给安装线程，再通过 AppMgr 安装流程返回 JS 成功/失败 callback。因此既有前端实现，也有实际原生承接路径。

证据：升级弹窗（原证据 `apk-investigation/xwu-1.1.32/evidence/readable/upgrade-popup.js`）、Runtime 原生安装入口（原证据 `apk-investigation/xwu-1.1.32/jadx/sources/io/dcloud/feature/pdr/RuntimeFeatureImpl.java`）。

#### 1.5.4 更新的实际范围与未验证事项

- 这是 uni-app WGT 业务资源更新，可替换对应 JS、视图和静态资源；原生插件仍由 APK 中已有实现提供。增加新的 Java/Kotlin/SO 能力需要相应原生包更新。
- 同时存在 `native_app` 的整包/应用商店升级分支，Manifest 声明 `REQUEST_INSTALL_PACKAGES`。它与 WGT 热更新应分开理解。
- 本次未获取服务端版本响应、WGT 下载包或设备上的已安装资源，不能确认当前线上是否正在投放更新，也不能确认某个用户实际运行的资源版本仍等于 APK 内置的 `1.1.32`。
- 本报告确认的是功能链路，不对更新包校验机制或更新安全性作出审计结论。

### 1.6. 样本调查结论

| 问题 | 结论与可信度 |
| --- | --- |
| 能否反编译/看架构？ | 能。业务 JS 可读，4 个主 DEX 已反编译；存在部分失败方法及一个无法加载的额外载荷。|
| 据说 uni-app x？ | 主业务确认是传统 uni-app / Vue 2，带 WebView 页面和局部 nvue；不是依据 UTS 库存在来判断。|
| Android 怎么 bridge？ | 内置 uni API、HTML5+ Native.js、按名称注册的 uni/Weex 原生插件；下层 SDK 另有 Binder/JNI。|
| 设备信息/GAID？ | 有明确设备、位置、应用列表上传；OAID 可通过完整系统信息间接上传；GAID 有 DCloud 广告与个推两条原生实现，个推链还组装 androidAid 请求字段；实际采集需要动态验证。|
| 有热更新？ | 确认有完整 WGT 更新链，支持静默下载安装和强制安装后重启，审核模式会跳过检查。|

## 2. 原生扩展、桥与 uni_modules

### 2.1 几个概念处于不同层次

| 名称 | 它解决的问题 | 与其他概念的关系 |
| --- | --- | --- |
| Native / 原生代码 | 在 Android/iOS 原生环境运行平台能力与第三方 SDK，例如 Java/Kotlin、Swift/Objective-C、C/C++ | 是实现和运行环境，不等于某一个插件机制 |
| Bridge / 桥 | 让页面或逻辑层调用另一运行环境中的能力，涉及方法导出、参数/返回值转换、回调、线程和对象生命周期 | 可以由框架提供，不要求业务自行实现一套消息协议 |
| 原生插件 | 按框架规定封装并暴露原生能力的模块 | 插件内部是 Native 实现，插件机制负责让业务调用到它 |
| Native.js | HTML5+ 提供的 JS 操作平台类、对象、方法与字段的动态桥 | 是样本旧框架的一种接入方式，不是 Android 系统预置 JS API |
| 传统 uni 原生插件 | 基于注册名、模块类、注解和回调暴露 Android/iOS 能力 | 是样本中的旧插件机制；新项目不使用 UniModule/Weex 作为扩展方案 |
| UTS API 插件 | 在 uni_modules 中定义公共接口并分平台接原生 API/SDK | 是本项目新增平台能力的方案；与 UI 渲染方式分开考虑 |
| 反射 | 原生或语言运行时按名字查找类、方法、字段并执行 | 是实现内部的技术选择，不是与插件并列的另一种业务桥 |
| Binder / JNI | Android 进程间调用、或 Java/Kotlin 与 C/C++ 互操作 | 位于更下层，可以出现在某个 SDK 内部，与页面桥不是同一层 |

例如：业务调用一个 UTS 设备接口，UTS 调用 Kotlin，Kotlin 再调用 SDK。SDK 是否使用反射、Binder 或 JNI，不改变业务通过 UTS 插件调用这一事实。样本 GTC 通过 Binder 取得 GAID 也是如此，它甚至不必把结果先交给业务 JS。

### 2.2 为何旧生态同时存在 Native.js 与原生插件

- Native.js 提供通用的动态调用入口，适合把少量平台调用直接写在旧 JS 业务中。调用方需要处理平台类名、类型转换、回调、线程和平台差异；代码容易和平台细节绑定。
- 原生插件把能力封装成稳定的方法和数据结构，平台 SDK、生命周期和复杂异步逻辑放在原生侧。对于复杂 SDK、持续维护和双端统一接口，这种封装更清楚。
- 两者都只能调用实际已存在或已打包的原生代码。动态调用能力不会让未打包的 AAR、Framework、SO 或类凭空出现。
- 原生插件可以直接调用 Java/Swift API，也可以内部使用反射；反射是不是必要、用在何处，是插件内部实现问题，不能拿它替代对桥机制的解释。
- 接 iOS 时需要对应的 iOS 实现与平台配置，不能把 Java 调用字符串当成跨端能力。对本次双端新项目，统一采用 UTS 公共接口 + 两端实现。

### 2.3 我们新增的能力如何接入

新项目建议链路为：

```text
Vapor 页面、组合式逻辑、业务服务
       ↓ import 公共 API
uni_modules 中的 UTS API 插件
       ↓ DCloud 提供的插件编译、注册与跨环境调用机制
Android：UTS → Kotlin/Java API 或 SDK
    iOS：UTS → Swift/Objective-C API 或 SDK
       ↓ 统一返回结构 / Promise 或回调 / 错误码
业务逻辑
```

责任划分：DCloud 提供插件机制与调用边界；我们负责公共接口、参数类型、平台实现、第三方依赖、线程、错误、回调及资源释放。若第三方已提供官方 UTS 插件，可以直接复用其实现；观测云就是已找到这种实现的例子。

新增能力包括自定义设备信息、平台 SDK、业务硬件访问、原生界面或观测接口：先定义业务可调用的公开接口，再在插件中实现平台代码。

可复用的生态包括 DCloud 的 UTS 示例、官方扩展 API 源码、插件市场中的 UTS 插件，以及观测云 GC-UniPlugin 等开放源码实现。GC-UniPlugin 的固定版本与调用链见第 5 部分。选用插件需分别核实许可证、Vapor 声明、两端实现与验证结果；市场中存在某个插件，并不代表这些条件全部满足。

### 2.4 uni_modules 是模块规范，不等于 Native 本身

uni_modules 可以承载 API 插件、组件、页面、JS/TS SDK、静态资源和云端内容。只有放置并实现了 UTS/原生能力的模块才是这里讨论的原生 API 插件；普通功能目录不会因为改了名字就自动获得桥。

UTS API 模块的主要结构示意如下。尖括号表示需要由项目实际确定的作者 ID，不是已经选定的插件名。

```text
uni_modules/
└── <authorId>-deviceinfo/
    ├── package.json
    ├── readme.md
    ├── changelog.md
    ├── license.md
    └── utssdk/
        ├── interface.uts
        ├── unierror.uts
        ├── index.uts                  # 可选的跨平台实现或回退
        ├── app-android/
        │   ├── index.uts
        │   ├── config.json
        │   └── 原生源码、AAR、SO 等所需依赖
        └── app-ios/
            ├── index.uts
            ├── config.json
            └── 原生源码、Framework 等所需依赖
```

- `package.json` 描述插件 ID、版本、类型、引擎、平台能力和依赖；UTS 插件使用相应的 `dcloudext.type`。
- `interface.uts` 定义统一的公开参数、类型、返回值和 API 契约；`unierror.uts` 用于统一错误定义。
- `app-android` / `app-ios` 放平台实现与依赖；平台配置负责 SDK 版本要求及原生构建信息。
- 公共使用方按模块根导入；DCloud 文档要求 UTS 插件导入到插件根目录，不直接导入其内部 `index.uts` 文件。
- 依赖另一个 uni_modules 插件，配置 `uni_modules.dependencies`；npm 依赖使用标准 `dependencies`，二者含义不同。
- 模块静态资源放在模块 `static` 中。普通插件不靠内部的 App、main、manifest、pages 等根入口文件去覆盖宿主；页面注册可使用规范提供的 `pages_init.json`。
- 平台能力声明需要核实，不能只看 `engines` 中出现 uni-app-x。新版规范新增 `dcloudext.vapor`；平台支持标记改为 √ / x / -。历史 `u` 仅表示不确定。

依据：[DCloud uni_modules 官方文档](https://uniapp.dcloud.net.cn/plugin/uni_modules.html)、[UTS 插件官方文档](https://doc.dcloud.net.cn/uni-app-x/plugin/uts-plugin.html)。目录中具体文件是否必需以插件类别和对应平台文档为准，示意图不意味着每个模块都必须包含全部文件。

### 2.5 命名：功能名与作者命名空间分开

插件的功能名和作者命名空间是两件事。`device-info` 表达设备信息这一功能；`acme-device` 中的 `acme` 只是先前示例的占位作者 ID，不代表必须使用公司名，也不是已选定的依赖。

官方创建/发布规范中的插件 ID 格式为 `作者ID-插件英文名称`。作者 ID 自定义，至少两位字符，作者 ID 与插件英文名称只能包含英文和数字，作者 ID 不能使用 DCloud、uni 等保留关键字；插件名称应直观表达功能。作者 ID 用于区分来源和避免分发冲突，可以代表个人、团队或组织。

如果将 `device-info` 直接作为符合上述格式的插件 ID，它在形式上会被理解为作者 `device`、功能 `info`，而不是把整个字符串都视为功能部分。若功能部分需要完整表达设备信息，可在选定作者 ID 后使用 `<authorId>-deviceinfo`，业务封装和公开 API 仍使用设备信息的功能语义。

官方文档同时说明，部分配置字段仅发布插件市场时需要，不对外发布可忽略相应字段；不能把所有市场配置都解释成内部模块的运行时要求。实际模块的目录名、`package.json.id` 与导入路径应保持一致，并满足所用工具的校验要求。

### 2.6 自有 device-info 能力的桥接分工

设备信息模块通过公开接口封装两端差异，各层职责如下：

| 层次 | 我们需要写的内容 | 框架/供应商已有部分 |
| --- | --- | --- |
| 业务调用 | 从模块根导入设备功能；调用系统快照或广告标识接口 | Vapor 执行业务脚本 |
| 公开契约 | 在 `interface.uts` 定义参数、返回结构、异步回调与错误；各标识独立命名 | DCloud 根据导出 API 生成跨环境调用入口及类型转换 |
| Android 实现 | 在 `app-android` 调用 Kotlin/Java API 或所选 SDK，并处理线程、状态和资源释放 | Android 平台 API、已打包 SDK；无需另写一套 JS 消息分发桥 |
| iOS 实现 | 在 `app-ios` 实现对应接口，返回该平台真实支持的字段 | iOS 平台 API、已打包 SDK |
| 业务使用 | 分别处理成功、有条件不可用、不支持和失败；决定何时读取与如何上报 | 桥只传递数据，不自动决定设备 ID 策略或采集时机 |

GAID 是 Android 的 Google 广告标识；不能为了统一接口，把 iOS 的广告标识或其他设备 ID 填进名为 GAID 的字段。返回结果宜同时表达标识种类、来源和可用状态，缺失值不伪装成同一种 ID。APK 的 GTC 内部获取链不能直接视为可供业务调用的公开插件 API，是否暴露业务接口需要我们明确实现。

插件源码与框架运行时有各自的开放范围和许可证。观测云仓库提供 UTS/Kotlin/Swift 包装源码，根目录许可证为 Apache-2.0，可作为第三方插件封装的具体参考；DCloud 运行时内部实现的开放范围需要分别判断。具体上游见第 6.3 节。

插件接口的实现验收包括两端构建、参数和返回值转换、异步回调、线程及错误处理。

## 3. WGT 与 Vapor 热更新

### 3.1 WGT 是什么

WGT 是 DCloud 应用资源更新包这一交付格式，常见文件扩展名为 `.wgt`，通常以归档形式承载编译后的应用资源及相关元信息。它不是 APK、IPA，也不是原始 `.vue` / `.uvue` / `.uts` 工程的源码分发包。包中究竟是传统 JS/HTML 资源还是 Vapor 编译资源，取决于所用框架、编译目标、编译器和运行基座。

基本流程是：在现有原生安装包中保留运行时及原生能力，另行构建、下载并安装与该基座兼容的应用资源，再由运行时加载更新后的资源。是否立刻生效、是否需要应用或页面重启，要由安装 API 与业务流程决定；不能从“静默下载”推导为正在运行的实例自动替换全部状态。

样本的旧 WGT 调用是 `plus.runtime.install`；新项目按 uni-app x 的 `uni.installWgt` 与 Vapor 支持范围设计，不能照搬旧 plus 调用作为新实现。

### 3.2 Vapor 原生 UI 能否更新：可以，但有明确前提

DCloud Vapor 官方文档说明：

- 逻辑层与视图层分离；视图层是 template/style，采用原生渲染管线上的布局和组件系统，不是 HTML/WebView 页面。
- Vapor 页面脚本由 JS 引擎驱动，不应继续使用“整个 uni-app x 项目的所有 JS 都编译成 Kotlin/Swift”这一概括。Android 页面中直接操作原生 API 的逻辑应放入 UTS 插件。
- 视图层存在机器码和字节码编译目标。机器码模式先将 template/style 转为 C 代码，再经平台编译器生成机器码；字节码模式生成由对应运行时执行的字节码。两者均保持原生渲染。
- 文档注明视图字节码从 HBuilderX 5.11+ 提供；**发行后的 Android/iOS 字节码资源 WGT 热更新需要 HBuilderX 5.31+**。文档注明鸿蒙暂不支持这一发行 WGT 能力。
- Android/iOS 蒸汽模式**只提供字节码选项**；机器码/字节码二选一是鸿蒙的配置。Android/iOS 的 UI 热更新因此取决于 Vapor 字节码资源与已安装基座的兼容性。

依据：[DCloud Vapor：视图层编译目标与编译规则版本](https://doc.dcloud.net.cn/uni-app-x/app-vapor.html)。

因此，本项目关注的原生 UI 可以通过受支持的 Vapor 字节码资源更新。UI 的“原生渲染”与代码/资源的“更新交付方式”是两个维度，不能因为前者成立就否定后者。

### 3.3 编译规则与基座兼容性

DCloud 文档中的 `compilerRuleVersion` 用于校验 Vapor 字节码资源与应用基座的兼容性，两端必须完全一致；`uni.installWgt` 安装时会自动校验，不一致则安装失败。

文档列出的规则变更点为：

| HBuilderX 起始版本 | compilerRuleVersion |
| --- | --- |
| 5.32+ | 1 |
| 5.36+ | 2 |

表格只列规则发生变化时的起始版本；5.31 及以前尚无这一机制。不能把“同属 uni-app x”或“资源版本号更大”当作可安装保证。编译器、运行时、已有插件接口以及具体 API 支持仍要共同匹配。

项目的工具链与构建配置见 [构建文档](BUILD.md)。

### 3.4 更新范围矩阵

下表是基于当前文档与插件结构得出的工程边界；涉及具体构建包内容的项目仍应以导出资源及目标基座实测为准。

| 要修改的内容 | 可否随 WGT 更新 | 边界与说明 |
| --- | --- | --- |
| 页面业务逻辑、事件触发、校验、业务配置 | 可以，在受支持资源范围内 | 新代码只能调用基座已经提供的能力；不能引用不存在的插件方法 |
| Vapor template/style 与页面布局、静态文案、图片等 | 可以，在字节码资源支持范围内 | 更新的是 Vapor 编译资源，原生 UI 仍由已有渲染运行时执行 |
| 页面/组件的增加、删除与路由资源 | 取决于编译资源和基座兼容性 | 所需组件、API、原生能力须已具备；以实际生成的 WGT 和目标基座验证 |
| 自定义埋点事件名、属性、页面采集规则 | 可以，若逻辑位于业务资源层 | 仅使用基座中已打包的观测接口；不靠它给旧安装包新增 Native API |
| 请求包装与错误分类 | 可以，若逻辑位于资源层 | 使用已有 Resource/Error/Trace 接口；服务器配置也可独立调整 |
| 调用现有 UTS 插件的方法与组合方式 | 可以，调用方资源可变 | 插件实现、签名、参数类型和行为必须向现有基座兼容 |
| 新增或修改 app-android 的 UTS/Kotlin/Java 原生实现 | 不能仅靠 WGT | 需要更新相应 Android 安装包；平台插件不能因为扩展名为 .uts 就当作页面脚本热替换 |
| 新增或修改 app-ios 的 UTS/Swift/Objective-C 实现 | 不能仅靠 WGT | 需要更新相应 iOS 安装包 |
| 新增/升级观测云或其他原生 SDK、AAR、SO、Framework | 不能仅靠 WGT | Native 依赖随整包进入安装环境，已有 WGT 不能补齐未打包类或链接库 |
| 新增系统权限、Manifest、Info.plist、entitlements、原生注册 | 不能仅靠 WGT | 属于平台安装包配置与构建内容 |
| 修改 DCloud 渲染引擎、运行时、编译规则或系统最低要求 | 不能仅靠 WGT | 必须以匹配的新基座/整包为准 |
| 升级观测云原生桥接口或其底层实现 | 不能仅靠 WGT | 先发布具有新能力的完整安装包，再发布依赖该能力的资源 |
| 只改远端网页 URL 或页面内容 | 是另一种交付方式 | 本项目主 UI 选 Vapor，远端网页发布不能替代主 UI 的原生资源更新 |

### 3.5 自有 Native 能力与热更新的关系

桥的存在只表示页面能够调用已导出的原生能力，不表示原生能力本身可热更新。Native.js、传统原生插件或 UTS 插件都不能改变这个安装包边界。

如果把设备信息、观测 SDK 等能力预先完整打包，后续资源可以调整何时调用、怎样组合、业务字段如何映射。若需求新增系统 API、原生 SDK、插件方法或原生权限，需更新整包。为了后续资源更新稳定，公开接口应有明确类型、错误语义及版本边界。

观测云接入也遵循同样规则：组合式页面采集、业务事件和请求包装可放在资源层；GC-UniPlugin 与其 Kotlin/Swift/Native SDK 实现属于基座能力，不能以“只热更新 JS”为由升级其原生依赖。

### 3.6 新项目更新流程的建议边界

应用安装包版本与资源版本分开管理。每份资源包记录所需基座能力、`compilerRuleVersion` 和插件接口版本；下载和安装流程处理失败、重复触发、兼容性检查、重启时机及应用状态。验收时使用明确版本的基座验证 UI 资源变化、安装拒绝条件与生效时机。

样本中的审核模式、静默、强制、取消和超时处理见第 1.5 节。新项目的版本服务与交互策略按实际需求设计。

## 4. APK 埋点体系与全部已定位调用点

结论：已确认两条并行主链：**自定义业务事件上报 + DCloud uni统计 2.0**。另有独立 Banner 点击计数接口，以及友盟 U-Link 渠道归因接入代码。没有证据把核心业务埋点归为友盟 U-App、神策、GrowingIO、Firebase Analytics 等产品。

调查对象为用户提供的 APK；本报告根据包内代码与配置判断，不依据工作区应用源码，不请求任何业务或统计后台。静态证据可以确认初始化、触发和发送代码，不能确认云端接收成功或最终使用哪种数据库/分析看板。

### 4.1. 自定义业务埋点

发送实现 cba4（原证据 `apk-investigation/xwu-1.1.32/evidence/js-modules/cba4.js:5`）导出 `trackEvent(options)`。业务页面/组件显式调用它，包装后通过 `uni.request` 发送 JSON POST。

```text
页面/组件业务动作
  → trackEvent(options)
  → 合并用户、设备、版本和渠道信息
  → uni.request(POST)
  → /hzsx/userAppInfo/userEventSave
```

生产目标由包内默认 prod 环境和 baseUrl 拼接得到：

```text
https://jizhouyoupin.com/api-web/hzsx/userAppInfo/userEventSave
```

来源：环境选择（原证据 `apk-investigation/xwu-1.1.32/evidence/js-modules/bfe6.js:23`）、环境配置（原证据 `apk-investigation/xwu-1.1.32/evidence/business-env-config.json`）、请求基址（原证据 `apk-investigation/xwu-1.1.32/evidence/js-modules/c364.js:91`）、埋点发送（原证据 `apk-investigation/xwu-1.1.32/evidence/js-modules/cba4.js:95`）。该地址只做静态提取，没有访问。

#### 数据结构

| 字段 | 来源/用途 |
| --- | --- |
| userId | 本地 userInfo.uid；没有时为空 |
| deviceId | getDeviceFingerprint()；详见下一节 |
| clientType | APP_ANDROID / APP_IOS |
| channelType | 调用方输入，没有时为空 |
| channelCode | 调用方输入，回退到 userInfo.sourceCode |
| pageName / eventNode | 页面标识、事件标识；代码中既有英文也有中文事件名 |
| actionType | 调用方输入，默认 CLICK；也出现 VIEW、RESPONSE |
| eventTime | 调用时本地日期时间，精确到秒 |
| phoneNumber | 调用方输入，回退到 userInfo.phone / mobile |
| extParam | JSON 字符串；调用方属性 + 基座版本、资源版本、设备品牌/型号、系统版本等 |

业务扩展字段包含订单号、商品/SKU、数量、配送方式、分期期数、价格、人脸结果、额度、银行卡类型、登录错误、二维码分享操作等。身份证事件处可见中间部分打码逻辑；不应概括为所有扩展字段均已打码。

#### deviceId 与 GAID 的关系

设备指纹实现 99d9（原证据 `apk-investigation/xwu-1.1.32/evidence/analytics/99d9.js:1`）的顺序为：

1. 优先复用本地存储 `UNI_APP_DEVICE_FINGERPRINT_ID`。
2. 没有缓存时尝试 `plus.device.uuid`，符合简单有效性条件则缓存。
3. 不可用时，由品牌、型号、屏幕、系统等属性的简单散列 + 时间/随机串生成 `FP_...`，再缓存；异常时生成 `FB_...`。

**这条业务事件链没有直接读取 GAID，也没有将字段命名为 GAID。** 它不是此前发现的原生广告/推送 SDK 内部 GAID 采集链，不能把两者等同。清除应用数据、重装及系统返回值变化都可能影响 ID，不能把回退 ID 当成永远稳定的硬件标识。

#### 传输机制

该封装使用 `setTimeout(..., 0)` 异步调度，一次事件一次 POST；成功/失败回调为空，异常被吞掉。在该封装中没有看到批量队列、失败重试、持久化补发或服务端确认后删除机制。此处只说明这一条发送链，不将 uni统计自身的缓存机制混入。

它运行在业务 JS 层，发送埋点不需要新增业务 Native 插件。设备基础值仍来自运行时已有能力。

### 4.2. DCloud uni统计 2.0

不仅是依赖存在：

- 应用 manifest（原证据 `apk-investigation/xwu-1.1.32/evidence/app-manifest.pretty.json:120`） 设置 `uniStatistics.enable = true`、`version = "2"`，关联 Aliyun uniCloud 空间。
- 业务启动模块（原证据 `apk-investigation/xwu-1.1.32/evidence/js-modules/b1dc.js:3`） 显式导入 `3c60`。
- 统计实现（原证据 `apk-investigation/xwu-1.1.32/evidence/js-modules/3c60.js:1019`） 将 onLaunch、onLoad、onShow、onHide、onUnload、onError 注册成 Vue 全局 mixin，并执行安装函数。
- 真实数据发送（原证据 `apk-investigation/xwu-1.1.32/evidence/js-modules/3c60.js:750`） 调用 `uni.__stat_uniCloud_space.importObject("uni-stat-receiver").report(...)`。

自动能力包括启动/访问、页面路径与来源、前后台切换、停留时长、错误；也安装了对 `uni.login`、`uni.share`、`uni.requestPayment` 的拦截，产生 login、share、pay_success/pay_fail 事件。拦截器的存在不等于自定义手机号登录或其他 SDK 的支付一定经过这些 API。

统计记录类型可见 lt=1（启动/访问）、11（页面）、3（隐藏/离开）、21（事件）、31（错误）。字段含 uuid、appid、渠道、平台、机型、系统、屏幕、网络及版本等。该 SDK 自己的 uuid 使用 `getSystemInfoSync().deviceId` 或 DCloud ID 等回退路径，与业务 `getDeviceFingerprint()` 是两套代码。

SDK 将记录写入 `$$STAT__DBDATA:<appid>` 下的 `__UNI__STAT__DATA`，默认以 10 秒阈值在事件触发时判断是否合并发送，部分生命周期触发强制发送；不是固定每 10 秒必发的定时器。发送前清除这批本地数据，发送失败仅 catch，因此不能把它描述为可靠的持久化重试队列。

SDK 暴露 `uni.report`，但完整业务 app-service 中未检出业务代码显式调用 `uni.report(...)`；上面的自定义业务事件走 `trackEvent` 和业务 HTTP 接口。

`https://tongji.dcloud.io/uni/stat` 出现在开关查询逻辑中，`stat.gif` 出现在另一图像发送方法中。当前实际 sendRequest 方法走 uniCloud，不能因为搜到 tongji 域名就把它当成当前全部事件的接收端。

### 4.3. 其他相关链路及排除项

**Banner 点击计数：** 组件 35e9（原证据 `apk-investigation/xwu-1.1.32/evidence/js-modules/35e9.js:36`） 在跳转前调用 `addClickCount({trafficId, trafficType: 1})`；API d695（原证据 `apk-investigation/xwu-1.1.32/evidence/js-modules/d695.js:295`） POST 到 `/clientApi/order/addClickCount`。这是独立的业务点击计数接口。

**友盟 U-Link：** channel.js 对应 1705（原证据 `apk-investigation/xwu-1.1.32/evidence/js-modules/1705.js:210`） 通过 Native.js 导入 UMConfigure、MobclickLink，注册 UMLinkListener，调用 getInstallParams；并有 sdk_not_found / android_native_error 等回退分支。这是渠道/安装参数和链接归因接入代码，不能仅凭 Mobclick 字样判定友盟 U-App 事件埋点。已反编译主 DEX 中未找到 com.umeng 包实现或业务 MobclickAgent.onEvent 链，不能确认这个 APK 的 U-Link 原生依赖完整且运行成功。

没有找到神策、GrowingIO、ThinkingData、AppsFlyer、Adjust、TalkingData、Firebase Analytics 等常见厂商的直接业务埋点调用/对应主 DEX 包。这里是静态检查未发现，不能当成排除所有混淆 SDK 的证明。包中存在广告/推送 SDK，各自遥测不等于业务事件体系。

`/hzsx/userAppInfo/add` 是设备资料上传接口，`/hzsx/userAppInfo/userEventSave` 是业务事件接口，二者独立。

### 4.4. 已定位的业务事件调用点

在完整 app-service 中定位到 **27 个 trackEvent 调用点，涉及 11 个 pageName**，含重复编译页、相同事件的多个结果分支以及动态事件封装；27 不是独立事件名数量。机器可读清单（原证据 `apk-investigation/xwu-1.1.32/evidence/analytics/events.json`）。

| pageName | eventNode（变量原样记录） | actionType | 原始位置 |
| --- | --- | --- | --- |
| bind_bank_card | 绑卡成功 | CLICK | app-service:10384（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:10384`） |
| qrcode_share | t | a | app-service:20507（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:20507`） |
| quota_polling | 人脸识别结果 | VIEW | app-service:25993（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:25993`） |
| quota_polling | 人脸识别结果 | VIEW | app-service:26020（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:26020`） |
| quota_polling | 人脸识别结果 | VIEW | app-service:26162（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:26162`） |
| quota_polling | 额度审批结果 | VIEW | app-service:26713（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:26713`） |
| activate_quota | 点击下一步 | CLICK | app-service:36347（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:36347`） |
| add_emergency_contact | 补联系人成功 | CLICK | app-service:56663（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:56663`） |
| wallet_tab | 激活额度点击 | CLICK | app-service:66677（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:66677`） |
| wallet_tab | 去使用点击 | CLICK | app-service:66714（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:66714`） |
| home_tab | 激活额度点击 | CLICK | app-service:97226（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:97226`） |
| home_tab | 去使用点击 | CLICK | app-service:97266（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:97266`） |
| submit_order | 提交订单点击 | CLICK | app-service:120496（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:120496`） |
| submit_order | 点击取消 | CLICK | app-service:120998（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:120998`） |
| submit_order | 点击确认 | CLICK | app-service:121016（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:121016`） |
| order_list | 下分期单成功 | CLICK | app-service:124016（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:124016`） |
| report_id_card | 补身份证成功 | CLICK | app-service:139541（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:139541`） |
| login_page | univerify_login_click | CLICK | app-service:182383（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:182383`） |
| login_page | univerify_login_fail | RESPONSE | app-service:182410（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:182410`） |
| login_page | univerify_login_success | RESPONSE | app-service:182431（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:182431`） |
| login_page | univerify_login_cancel | CLICK | app-service:182458（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:182458`） |
| login_page | univerify_login_error | RESPONSE | app-service:182466（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:182466`） |
| login_page | login_button_click | CLICK | app-service:182549（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:182549`） |
| login_page | login_fail | RESPONSE | app-service:182624（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:182624`） |
| login_page | login_success | RESPONSE | app-service:182646（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:182646`） |
| login_page | login_fail | RESPONSE | app-service:182665（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:182665`） |
| bind_bank_card | 绑卡成功 | CLICK | app-service:183668（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js:183668`） |

二维码分享通过中间函数转发动态 eventNode/actionType；展开 257b（原证据 `apk-investigation/xwu-1.1.32/evidence/analytics/257b.js`） 的调用分支后，可见：页面进入、返回点击、复制链接点击、复制链接结果、微信好友分享点击、朋友圈分享点击、分享结果、保存图片点击、保存图片结果。其中结果包含 SUCCESS / FAIL / CANCEL / AUTH_DENY 等分支。表中变量 t 不是字面事件名。其余模块原位于 `evidence/analytics`，行号以调查时格式化的业务主文件为准。

### 4.5. 范围限制

JADX 对主 DEX 有部分方法失败；非标准头的 assets/39285EFA.dex 未加载、未还原。没有绕过保护，没有运行 APP，没有抓包，没有查询业务后台。所以可以确认客户端主要埋点方案和发送路径，不能声称全部原生 SDK 完整排除、每个事件都已实际触发或服务端采用某个商业分析产品。

## 5. 观测云接入评估：仅 uni-app x + Vapor

调查日期：2026-12-23。只评估新建的 uni-app x + Vapor App（Android / iOS），不设计传统 uni-app、UniMP、WebView 或旧原生插件的兼容层。

**技术上可以接入；建议复用观测云官方 UTS API 插件和两端 Native SDK，自行编写适合 Vapor 的组合式采集层。现有文档和源码不足以判定整套自动采集已开箱适配 Vapor，也没有真机验证结果。**

### 5.1. 查阅对象与版本

- 用户提供的应用接入文档：[观测云应用接入](https://docs.guance.com/real-user-monitoring/uni-app/app-access/)。
- 官方仓库：[观测云官方源码](https://github.com/GuanceCloud/datakit-uniapp-native-plugin)。
- 本次固定检查 tag `0.3.0`，commit `414800e60ab0b54779d32fa4cf92b606d080d86b`。
- [观测云接入文档](https://docs.guance.com/real-user-monitoring/uni-app/app-access/)、[DCloud Vapor 文档](https://doc.dcloud.net.cn/uni-app-x/app-vapor.html)、[DCloud UTS 插件文档](https://doc.dcloud.net.cn/uni-app-x/plugin/uts-plugin.html)、来源元数据（原证据 `investigation/guance-vapor/sources.json`）。

当前官方应用接入文档已经使用 `GC-UniPlugin` UTS 模块，配套 `GC-JSPlugin` 采集器；SDK API 可以从 `GC-UniPlugin` 导入。该结论依据文档内容和固定版本源码；文档路径中的 uni-app 不代表仅支持传统框架。

### 5.2. 桥已经存在，无需从零开发底层桥

建议的调用链是：

```text
Vapor 原生 UI / 页面与业务 TS
    ↓ 业务观测接口、组合式页面采集、统一请求封装
GC-UniPlugin（官方 UTS API 插件）
    ↓ DCloud 生成的 UTS 调用边界
Android index.uts → GCUniPluginNative.kt → 观测云 Android SDK
 iOS    index.uts → GCUniPluginNative.swift → GuanceSDK
    ↓ Native SDK 的缓存、同步与网络上报
观测云接收端（DataWay 或 DataKit，按部署方式配置）
```

页面 import UTS 模块时，由 DCloud 生成跨运行环境入口；各平台 `index.uts` 内部再对参数做 JSON 序列化，调用厂商 Kotlin/Swift 包装。因此框架负责页面到 UTS 的调用边界，观测云插件负责 UTS 到自身 Native SDK 的封装与参数适配。

源码证据：

- [Android UTS 入口](https://github.com/GuanceCloud/datakit-uniapp-native-plugin/blob/414800e60ab0b54779d32fa4cf92b606d080d86b/Hbuilder_Example/uni_modules/GC-UniPlugin/utssdk/app-android/index.uts)。
- [Android 原生包装](https://github.com/GuanceCloud/datakit-uniapp-native-plugin/blob/414800e60ab0b54779d32fa4cf92b606d080d86b/Hbuilder_Example/uni_modules/GC-UniPlugin/utssdk/app-android/GCUniPluginNative.kt)。
- [iOS UTS 入口](https://github.com/GuanceCloud/datakit-uniapp-native-plugin/blob/414800e60ab0b54779d32fa4cf92b606d080d86b/Hbuilder_Example/uni_modules/GC-UniPlugin/utssdk/app-ios/index.uts)。
- [iOS Swift 包装](https://github.com/GuanceCloud/datakit-uniapp-native-plugin/blob/414800e60ab0b54779d32fa4cf92b606d080d86b/Hbuilder_Example/uni_modules/GC-UniPlugin/utssdk/app-ios/GCUniPluginNative.swift)。
- [公共参数与 API](https://github.com/GuanceCloud/datakit-uniapp-native-plugin/blob/414800e60ab0b54779d32fa4cf92b606d080d86b/Hbuilder_Example/uni_modules/GC-UniPlugin/utssdk/interface.uts)。

`rum` 已导出 startView、stopView、onCreateView、addAction/startAction、addError、startResource/stopResource/addResource；另有用户绑定、全局上下文、日志和 Trace Header API。该类 API 与某个 UI 控件树解耦，是本次接入可行性的主要依据。

`setup.js` 负责把官方 UTS 对象交给官方 JS 采集器。直接调用官方 UTS API 的自有组合式采集层，不以启用整套官方 JS 采集器为前提。插件清单仍声明了对 GC-JSPlugin 的依赖，安装时应保留同版本依赖；无需为避免一个目录存在而自行破坏供应商包结构。

### 5.3. 官方插件的 Vapor 适配边界

[GC-UniPlugin/package.json](https://github.com/GuanceCloud/datakit-uniapp-native-plugin/blob/414800e60ab0b54779d32fa4cf92b606d080d86b/Hbuilder_Example/uni_modules/GC-UniPlugin/package.json) 的 engines 包含 uni-app-x，但平台兼容性表里 Android / iOS / Harmony 的值是 `u`，不是明确已验证支持的 `y`。DCloud 文档中的旧规范将 u 定义为 Unknown / 不确定；当前新规范改用 √ / x / -，并新增 dcloudext.vapor 声明。该插件清单没有明确的 Vapor 声明或验证结论。

#### 具体不匹配：页面自动采集依赖 mixin

[GCViewTracking.js](https://github.com/GuanceCloud/datakit-uniapp-native-plugin/blob/414800e60ab0b54779d32fa4cf92b606d080d86b/Hbuilder_Example/uni_modules/GC-JSPlugin/js_sdk/View/GCViewTracking.js) 的 installPageHooks() 使用 `app.mixin(mixin)`，还依赖页面实例、路由拦截，并通过 plus.globalEvent 监听前后台。DCloud Vapor 官方文档明确不支持 mixins / app.mixin()，也不支持选项式。

`gcViewTracking.startTracking(app)` 的完整页面生命周期覆盖依赖上述机制，无法直接认定其在 Vapor 下适用。实现中的路由和初始页面回退逻辑仍可能产生部分 View 事件，但不等于完整覆盖页面加载、停留、返回、Tab 切换及前后台行为。

#### 页面逻辑、UTS 插件与原生 UI 的关系

DCloud 当前文档明确说明 Vapor App 使用原生渲染管线，页面脚本由 JS 引擎驱动；Android 页面不能直接调用原生 API，应移到 UTS 插件。模板/样式的机器码或字节码编译与页面脚本的运行环境是两个层次。

“页面逻辑采集 + UTS 插件 + Native SDK”可以保持 Vapor 原生 UI：JS 负责业务采集逻辑，UTS 插件连接原生 SDK，UI 仍由 Vapor 渲染。

### 5.4. 按能力拆分

| 能力 | 源码依据与 Vapor 实施建议 | 验证边界 |
| --- | --- | --- |
| 自定义业务事件 | 官方 rum.addAction/startAction；从登录、下单等业务函数显式调用 | 原生 API 路径已存在；两端编译、上报待实测 |
| 用户、设备与版本标签 | bindRUMUserData 和上下文 API；业务自有 deviceId 作为扩展属性传入 | 不把业务 ID 与 SDK 自动生成 ID 混为一个字段 |
| 页面访问、停留、加载 | 写组合式 useRumView，在页面 show/hide/unload/ready 与 App 前后台生命周期管理 view | 要处理返回、Tab、同名多实例、hide/unload 去重；onReady 不等同全部异步内容渲染完成 |
| 网络耗时、状态、失败 | 统一请求层调用 startResource/stopResource/addResource；注入 getTraceHeader 结果 | 手动墙钟耗时不等于 DNS/TCP/TLS 分段；原生自动采集需独立验证，避免重复 |
| JS / TS 运行时错误 | 接框架错误入口，调用 rum.addError；处理已捕获的关键业务异常 | 捕获到错误不等于全部异步 rejection 已覆盖；堆栈还原需要匹配构建产物 |
| 原生 Crash、Android ANR、卡顿 | 官方配置映射到两端 Native SDK | 初始化时机、Native/JS 线程覆盖和符号化真机验证 |
| 原生控件全自动点击 | 官方 Native SDK 确有自动点击配置 | Vapor 拍平后的控件结构不同；不将“有开关”当作全量业务点击可用 |
| Session Replay | 官方有可选 GC-UniSessionReplay 原生插件 | 没找到针对 Vapor 的明确支持承诺/验证示例；不能承诺其能完整还原拍平的原生 UI |

网络建议优先只选一条采集链。源码中的 GCResourceTracking 使用 uni.request 拦截，且提示 iOS 开启原生资源自动采集时关闭重复的 JS 采集。对新项目，我们可在自己的请求层完成统一埋点，验证后再决定是否由原生自动采集替代部分功能。

### 5.5. 新项目建议

1. 固定一组已经共同验证的 HBuilderX、GC-UniPlugin 和 Native SDK 版本。
2. 安装同版本官方 UTS 模块和它声明的依赖，仅使用当前项目需要的公共 API。
3. 在业务层设少量稳定接口：初始化、绑定用户、记录业务事件、页面观测、请求观测、错误观测。
4. 业务事件使用显式命名和结构化属性。页面观测用组合式函数。请求观测放到统一请求模块。不要依赖 mixin、Vue 内部实例、私有渲染桥或自动遍历控件树。
5. 真机验证通过后，才把 Crash、网络自动采集、全自动点击、Replay 等各项能力写成“已支持”。

若官方 UTS 模块在选定 HBuilderX 下出现编译问题，可在同样的 uni_modules/utssdk 结构中对官方 Native SDK 包装必要 API。这是当前原生扩展方案的实现选择，不需要回退到旧框架或引入旧框架兼容层。

#### 固定版本的原生依赖与打包分支

0.3.0 固定提交中的 `GC-UniPlugin` 配置声明以下构建依赖；实际选用版本还须满足 Vapor 工具链要求：

| 项目 | 固定源码声明 |
| --- | --- |
| 插件版本 / HBuilderX 引擎声明 | `0.3.0` / `^4.25.0`；此最低声明不代表满足 Vapor/WGT 要求 |
| Android 最低系统 | `minSdkVersion: 24` |
| Android SDK | `com.cloudcare.ft.mobile.sdk.tracker.agent:ft-sdk:1.7.5` |
| Android Native 扩展 | `com.cloudcare.ft.mobile.sdk.tracker.agent:ft-native:1.1.3` |
| 其他 Android 依赖 | `gson:2.8.9`、`okhttp:4.5.0` |
| Android 构建插件 | `com.cloudcare.ft.mobile.sdk.tracker.plugin:ft-plugin:1.3.8` |
| iOS 最低部署配置 | `deploymentTarget: 12.0`；实际下限还须满足 Vapor 及所有依赖 |
| uni_modules 依赖 | `GC-JSPlugin`，仍保留供应商声明 |

配置依据：[Android config.json](https://github.com/GuanceCloud/datakit-uniapp-native-plugin/blob/414800e60ab0b54779d32fa4cf92b606d080d86b/Hbuilder_Example/uni_modules/GC-UniPlugin/utssdk/app-android/config.json)、[iOS config.json](https://github.com/GuanceCloud/datakit-uniapp-native-plugin/blob/414800e60ab0b54779d32fa4cf92b606d080d86b/Hbuilder_Example/uni_modules/GC-UniPlugin/utssdk/app-ios/config.json)、[package.json](https://github.com/GuanceCloud/datakit-uniapp-native-plugin/blob/414800e60ab0b54779d32fa4cf92b606d080d86b/Hbuilder_Example/uni_modules/GC-UniPlugin/package.json)。

官方接入页明确：Android 云打包无法应用该 Gradle 插件，部分能力由 UniApp 插件内部实现，`sdkConfig.offlinePackage` 保持默认 `false`；离线打包由宿主应用插件，并设为 `true`。该开关不能代替真实构建配置，离线打包自动采集更完整的描述也不构成 Vapor 点击/页面采集覆盖保证。实施时按实际打包方式配置，并验证 Vapor 原生构建工具链与该 Gradle 插件能共同构建。

### 5.6. 集成验收范围

接入结论基于文档和源码，尚无 Vapor 双端构建、运行及接收端数据的端到端验证。

后续最小原型应保持 uni-app x + Vapor，在 Android/iOS 各验证：SDK 初始化、一个业务事件、一对 View 生命周期、一条请求与 Trace Header、一个脚本错误、一个测试原生崩溃、离线恢复上报。再单独测试全自动点击和 Session Replay。基础成功标准是两端目标构建正常、接收端有数据、用户/页面/请求关联正确且不重复。

## 6. 架构决策与资料索引

### 6.1 新项目架构决策

| 事项 | 决策与边界 |
| --- | --- |
| 应用框架 | uni-app x + Vapor，全新重构；页面与业务逻辑使用组合式 API |
| 原生扩展 | uni_modules 中的 UTS API 插件；公共契约统一，两端分别实现，框架负责跨环境调用 |
| 模块命名 | 功能名表达用途，作者 ID 表达命名空间；不要求使用公司名 |
| 设备标识 | 系统信息、DCloud ID、业务指纹、OAID、GAID 和 SDK 自有 ID 分开处理；统一结果结构保留标识种类与可用状态 |
| 热更新 | 使用受支持的 Vapor 字节码 WGT 资源，匹配基座与 `compilerRuleVersion`；新增原生实现、依赖或安装配置使用整包更新 |
| 业务埋点 | 显式记录事件、属性和结果；样本已有事件链用于理解业务，不要求复用样本后台 |
| 观测云 | 复用官方 UTS API 与 Native SDK，自有组合式页面采集、统一请求及错误采集；原生依赖预置于安装包 |
| 自动采集与回放 | 完整自动点击和 Session Replay 的 Vapor 支持未获验证，单独评估其覆盖范围 |

### 6.2 调查资料索引

原始 APK 与解包资料已另行归档。正文和下表中的“原证据”保留归档前的相对路径及行号，公开资料使用官方文档和固定提交源码链接。

| 路径 | 内容 |
| --- | --- |
| 原始 APK（原证据 `com.jizhoukeji.xwu_1.1.32.apk`） | 用户提供的 X物 1.1.32 样本 |
| APK 调查目录（原证据 `apk-investigation/xwu-1.1.32`） | 解包内容、JADX 输出、日志及全部整理证据 |
| JADX 源码（原证据 `apk-investigation/xwu-1.1.32/jadx/sources`） | 主要 DEX 的反编译结果，含部分失败方法 |
| JADX 日志（原证据 `apk-investigation/xwu-1.1.32/jadx.log`） | 加载和反编译限制的原始依据 |
| 业务 JS（原证据 `apk-investigation/xwu-1.1.32/evidence/app-service.pretty.js`） | 全量格式化业务编译代码 |
| 设备与更新易读模块（原证据 `apk-investigation/xwu-1.1.32/evidence/readable/module-map.json`） | 上传器、应用列表、联系人、生命周期、更新流程等映射 |
| 重点模块索引（原证据 `apk-investigation/xwu-1.1.32/evidence/js-modules-index.json`） | 已拆分业务模块及原文件路径 |
| 事件清单（原证据 `apk-investigation/xwu-1.1.32/evidence/analytics/events.json`） | 27 个 trackEvent 调用点的模块、行号和字段 |
| 观测云调查目录（原证据 `investigation/guance-vapor`） | 官方资料快照、来源与固定版本插件证据 |
| 观测云来源记录（原证据 `investigation/guance-vapor/sources.json`） | 0.3.0 tag、commit、已复制文件和验证范围 |
| [观测云固定提交源码](https://github.com/GuanceCloud/datakit-uniapp-native-plugin/tree/414800e60ab0b54779d32fa4cf92b606d080d86b) | 上游完整仓库；调查选取的 22 个证据文件覆盖 UTS、Kotlin、Swift、JS 采集器及许可证 |
| [Vapor 官方文档](https://doc.dcloud.net.cn/uni-app-x/app-vapor.html) | 原生渲染、组合式、脚本执行、字节码/WGT 与编译规则 |
| [UTS 官方文档](https://doc.dcloud.net.cn/uni-app-x/plugin/uts-plugin.html) | 插件结构、公开接口与平台实现 |
| [uni_modules 官方文档](https://uniapp.dcloud.net.cn/plugin/uni_modules.html) | ID 命名、模块结构、依赖与平台/Vapor 声明 |
| [观测云接入官方文档](https://docs.guance.com/real-user-monitoring/uni-app/app-access/) | 0.3.0 模块、桥接、初始化与构建说明 |

观测云源码许可证：[Apache-2.0 LICENSE](https://github.com/GuanceCloud/datakit-uniapp-native-plugin/blob/414800e60ab0b54779d32fa4cf92b606d080d86b/LICENSE)。

### 6.3 官方来源

- 观测云应用接入：[观测云应用接入](https://docs.guance.com/real-user-monitoring/uni-app/app-access/)。
- 观测云官方源码：[观测云官方源码](https://github.com/GuanceCloud/datakit-uniapp-native-plugin)，本轮固定 tag `0.3.0` / commit `414800e60ab0b54779d32fa4cf92b606d080d86b`。
- DCloud Vapor：[DCloud Vapor](https://doc.dcloud.net.cn/uni-app-x/app-vapor.html)。
- DCloud UTS 插件：[DCloud UTS 插件](https://doc.dcloud.net.cn/uni-app-x/plugin/uts-plugin.html)。
- DCloud uni_modules：[DCloud uni_modules](https://uniapp.dcloud.net.cn/plugin/uni_modules.html)。

文档查阅日期为 2026-12-23。观测云源码固定为 tag `0.3.0`、commit `414800e60ab0b54779d32fa4cf92b606d080d86b`；版本能力与支持范围均对应这些来源。
