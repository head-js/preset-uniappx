# 构建与打包

> status: 2026-11-13 重构前编写。Android/Gradle/profile 相关章节描述的是旧形态或其他项目，当前仓库已无 `android/` 工程与 profile 体系；Android 工作流归属另一项目。"iOS 模拟器调试"与"iOS 真机安装（离线打包宿主工程）"两节为 2026-11-14 新增，反映当前仓库。

## 构建维度

- `VITE_APP_ENV` 选择应用配置 profile；Android 的 `Debug`/`Release` 选择 APK 构建类型。两者正交，例如可以构建使用 `test1` profile 的 Debug APK。
- HBuilderX 负责 uni-app x 编译、运行和导出 App 本地资源。Android Studio 负责本仓库原生 Android 工程的本地 Gradle 构建。
- 禁止使用 HBuilderX 云打包、云构建、云开发等云功能。Android 构建和打包使用本地工作流。
- HBuilderX 的 `Cloud Packaging` 和 `Local Packaging` 是不同入口。生成资源必须选择 `Local Packaging > Generate App Resources`。不要进入云打包入口，也不要为本地构建安装云打包插件；如果提示安装该插件，先退出并核对入口。

## HBuilderX Android 模拟器调试

1. 启动 Android Studio 中的模拟器，等待 HBuilderX 识别并显示为已连接设备。
2. 在 HBuilderX 中运行到 Android App 基座，直接调试 uni-app x 应用。

这条流程用于 HBuilderX 中的快速运行和调试；它与 Android Studio 自行打开仓库原生工程的流程并行支持。

HBuilderX 标准 Android 调试基座的包名为 `io.dcloud.uniappx`，本仓库 APK 的包名为 `com.yingxiaohua.plus`，两者可以同时安装在同一设备上。HBuilderX 向标准基座同步代码，不会更新设备上另行安装的项目 APK。验收时必须确认正在运行的包名；基座中验证通过，不能作为项目 APK 已更新或验证通过的依据。

## Android Studio Debug APK

1. 先在 HBuilderX 执行“发行 → 原生 App 本地打包 → 生成本地打包 App 资源”（英文界面为 Build > App-Android/iOS - Local Packaging > Generate App Resources）。这一步生成 uni-app x 应用资源，不会生成 Java 源码或完整 Android 工程。
2. HBuilderX 资源位于 `unpackage/resources/app-android/<appid>`。其中 `<appid>` 来自根目录 `manifest.json` 的 DCloud AppID。AppID 由 DCloud/HBuilderX 账号流程生成或分配，不能用 Android 包名替代或随意填写。当前项目的 AppID 是 `__UNI__C0990D9`。这是项目共享的 DCloud 应用标识，团队成员使用仓库中的同一个值，不要每人重新生成。
3. 在 Android Studio 中打开仓库内的 `android/` 工程。原生外壳和 Gradle 构建文件属于仓库；uni-app x 运行时 SDK 需要位于 `android/.sdk/Android-uni-app-x-vapor-SDK@101387-5.34`。当前资源由 HBuilderX 5.34 生成，原生工程的 SDK 版本须与导出资源匹配。
4. Gradle 在 `preBuild` 阶段校验导出的资源及其 AppID，并自动将资源同步到 `android/app/build/generated/uniapp-assets/apps/<appid>`。开发者不需要手工从一个目录复制到另一个目录。
5. 在 Android Studio 选择 Build > Build Bundle(s) / APK(s) > Build APK(s)，构建 `app` 的 Debug APK。标准输出路径为 `android/app/build/outputs/apk/debug/app-debug.apk`。

`manifest.json` 中的 DCloud `appid` 与 Android 的 `applicationId` 是两个不同标识。当前 Android `namespace` 和 `applicationId` 都是 `com.yingxiaohua.plus`，配置在 `android/app/build.gradle.kts`。`minSdk` 当前为 23，`targetSdk` 为 36。原生入口继续使用 DCloud 的 `io.dcloud.uniappxv.UniApplication` 和 `io.dcloud.uniappxv.UniAppActivity`。

本地 Android 资源导出时，HBuilderX 不会把 `launch.json.env` 注入 Vite 环境。当前 `vite.config.ts` 会在本地资源导出场景读取 `.hbuilderx/launch.json` 中 Android 运行配置的 `VITE_APP_ENV`。修改 Android 调试所用 profile 时，应通过 HBuilderX 运行配置选择，不能把它和 Gradle 的 Debug/Release 混为一谈。

每次修改应用源码或 profile 后，都要先在 HBuilderX 重新生成 Android 本地资源，再构建 APK，并将新 APK 安装到设备。Gradle 的资源校验只检查导出文件存在且 AppID 一致，不会检查资源是否对应最新源码或目标 profile；仅重新执行 Gradle 构建可能仍打包旧资源。

## Gradle 运行环境与本地命令

当前 DCloud `UTSAutoRegisterPlugin` 要求运行 Gradle 的 Java 为 21。可使用 Android Studio 自带的 Java 21 JBR，无需向全局电脑安装 JDK。Android Studio 中的 Gradle JDK 也应选择 Java 21；项目代码的 Java/Kotlin 编译目标仍为 17，这是另一项配置，不需要跟着改为 21。

如果报错包含 `class file version 65.0` 和 `only recognizes ... 61.0`，说明正在用 Java 17 运行要求 Java 21 的插件，应调整 Gradle 运行环境。

完成 HBuilderX 资源导出后，也可以在 PowerShell 中使用仓库 Gradle Wrapper 本地构建：

```powershell
# 将占位路径替换为本机 Android Studio 安装目录，仅设置当前 PowerShell 会话。
$env:JAVA_HOME = '<Android Studio 安装目录>\jbr'
Set-Location '<仓库目录>\android'
.\gradlew.bat assembleDebug
```

以 `test1` 打包时，先确认 `.hbuilderx/launch.json` 中 Android 运行配置的 `env.VITE_APP_ENV` 为 `test1`，再执行资源导出和上述构建。`assembleDebug` 不负责选择 profile。构建成功后交付 `android/app/build/outputs/apk/debug/app-debug.apk`；可核对文件更新时间并记录 SHA-256，避免传递旧 APK。真机功能验证由人工完成时，构建成功仅表示产物已生成。

## 微信小程序

- 在 HBuilderX 中选择 `mp-weixin-dev`、`mp-weixin-test1` 或 `mp-weixin-prod` 运行/构建；这些脚本分别设置 `UNI_PLATFORM=mp-weixin` 和对应的 `VITE_APP_ENV`。
- HBuilderX 运行产物位于 `unpackage/dist/dev/mp-weixin`，构建产物位于 `unpackage/dist/build/mp-weixin`。开发者工具打开对应目录进行调试；HBuilderX 也可能按本机配置尝试启动微信开发者工具。
- HBuilderX 调用微信开发者工具时，需要微信开发者工具开启服务端口。也可以由开发者手动打开生成目录；这不需要把微信开发者工具的调试配置写入业务代码。
- 微信小程序最终交给微信开发者工具预览、上传和发布；它不是 APK，也不是 Android Studio 的构建产物。

## Release 状态

- Android `Release` 与 profile 选择仍然独立。Release APK 和 AAB 需要分别由本地 Gradle 任务构建；标准输出目录分别是 `android/app/build/outputs/apk/release/` 和 `android/app/build/outputs/bundle/release/`。Android Studio 可通过 Build > Generate Signed Bundle / APK 向导构建签名包。
- 当前仓库尚未配置 Android Release 签名信息，因此 Release APK/AAB 的签名与可发布流程尚未完成。不要将当前 Debug APK 当作发布包，也不要把未经签名配置验证的 Release 产物视为可发布。
- HBuilderX 的 `unpackage/` 资源、微信构建目录、Android `build/` 输出和 APK 均为生成产物，不提交到 Git。原生工程配置、锁文件及所需源文件提交到 Git。

## iOS 模拟器调试（2026-11-14，当前仓库）

### 路线与边界

- 采用 HBuilderX 标准基座调试（与上文 Android"标准基座"流程对称）。
- 范围仅限模拟器调试：不需要 DCloud AppID、不需要原生 Xcode 工程、不需要签名材料。禁用一切云打包/云构建/云开发。
- 基座中验证通过 ≠ 正式产物验证通过；未来离线打包时须重新验收。未来真机调试/离线打包需 DCloud AppID 与 Apple 开发者账号，另立章节。

### 调试标准环境

| 项 | 值 |
| --- | --- |
| 调试设备 | iPhone 12 (iOS 17.0)，udid `EB5976BB-75ED-4038-9B5E-686708B05E4A` |
| Xcode | 27.2 (27B52)；模拟器窗口应用为 **DeviceHub**（Xcode 27 已无传统 `Simulator.app`） |
| HBuilderX | 5.34，CLI 位于 `/Applications/HBuilderX.app/Contents/MacOS/cli` |

iOS 蒸汽模式最低支持 iOS 15+，iOS 17 模拟器满足要求。

### 命令行复现

HBuilderX 的 GUI 运行对话框不需要人工操作，全部可由 CLI 驱动：

```bash
# 查看 HBuilderX 可见的 iOS 模拟器
/Applications/HBuilderX.app/Contents/MacOS/cli devices list --platform ios-simulator

# 启动模拟器（若未启动）
xcrun simctl boot EB5976BB-75ED-4038-9B5E-686708B05E4A

# 编译并运行到 iOS 模拟器（标准基座）
/Applications/HBuilderX.app/Contents/MacOS/cli launch app-ios \
  --project /Users/shuaizhexu/head-js/preset-uniappx \
  --iosTarget simulator \
  --deviceId EB5976BB-75ED-4038-9B5E-686708B05E4A \
  --playground standard

# 仅编译不运行（快速验证编译错误）
# 追加 --compile true；正常收尾输出为 "compiled successfully" + "Stopped running..."
```

截图验证：`xcrun simctl io <udid> screenshot /tmp/shot.png`

注意：`launch` 会话会保持存活以维持热更新；`--pagePath` 可指定启动页，但 `--pageQuery` 实测（5.34）未送达页面 `options`，不要依赖它做参数化启动验证。

### App 端编译约束（5.34 实测）

以下约束在小程序/Web 端不存在，是 App 端蒸汽模式管线独有：

1. **仅接受 ESM**。CJS 模块（含 `.cjs`、`module.exports` 写法）不做任何 CJS→ESM 转换，报 `"default" is not exported` 直接停机。本地文件与 node_modules 一视同仁（已用本地 `.cjs` 探针实验证实）。官方文档未明说此规则，属实测结论。
   - 三方包选型：检查 `package.json` 的 `module` / `exports` / `"type": "module"`；纯 CJS 包不可用。
   - 双重门槛：ESM 产物 + 无宿主环境依赖（无 DOM / Node API）；纯 TS 逻辑类包最安全。
2. **CSS 仅支持 `display: flex | none`**。`display: block` 是编译错误（曾存在于 detail/plan/phase/profile 四页，已删除）。
3. **`scroll-view` 不支持 `scroll-y` 属性**（仅 warning，不阻塞）。
4. **`tabBar.custom: true` 与 `custom-tab-bar/` 是微信专属机制**。App 端忽略之，使用 `tabBar.list` 渲染原生 tabBar，不报错。WebView 页在 App 端因此没有入口，其入口行为归入未来 tabBar 重写。
5. 蒸汽模式仅支持组合式 API，不支持选项式。

### 验证记录（2026-11-14）

- 6 页全部编译通过，Home 页渲染正常（网络/包信息/LOCAL_UUID）。
- 原生 tabBar 五项（Home/Detail/Profile/Plan/Phase）渲染与选中态正常。
- WebView 页可打开（`navigateTo` 语义，带系统返回箭头），内容空白属启动参数问题 + 无入口，见上节第 4 条。
- 修复记录：uuid4 由 CJS 依赖 vanilla.js 收编为 `device-info/index.ts` 本地 TS 函数；vanilla.js 依赖已无使用方，是否移除待定。

## iOS 真机安装（2026-11-14，离线打包宿主工程）

云构建全程禁用。真机安装走"宿主 Xcode 工程 + 本地打包资源"路线，全部命令行可复现。

### ios/ 目录结构

```
ios/
├── .sdk/sdk-5.34/UniAppXSDK-iOS-Vapor@5.34/   # uni-app x iOS SDK（gitignore，需手动下载解压）
├── PresetApp/PresetApp.xcodeproj              # 宿主工程（Swift + Storyboard）
├── PresetApp/PresetApp/                       # AppDelegate / SceneDelegate / Main.storyboard / Info.plist
├── PresetApp/PresetApp/uni-app-x/apps/<appid>/  # HBuilderX 导出的本地打包资源（sync-app-resources.sh 同步，gitignore）
├── uts-ext-api/                               # 自建 DCloudUTSExtAPI（源码取自 SDK/ExtApiSrc，含 uts-config.json）
├── uts-deviceinfo/                            # 从 HBuilderX 导出的 Swift 构建 deviceinfo 插件框架
├── build-deviceinfo.sh                        # 构建插件的真机 / 模拟器 XCFramework（Debug）
├── uts-permission/                            # Permission UTS 框架工程、build.sh 及 SwiftPM 锁文件
└── sync-app-resources.sh                      # 从 unpackage/resources 同步 www 资源到宿主工程
```

### 前置条件（一次性）

1. **SDK**：下载 `https://web-ext-storage.dcloud.net.cn/uni-app-x/sdk/iOS-Vapor/UniAppXSDK-iOS-Vapor@5.34.zip` 解压到 `ios/.sdk/`。版本必须与 HBuilderX 完全一致（5.34.2026102909）。
2. **DCloudUTSExtAPI**：SDK 附带的示例框架只含 UI 组件，不含 API 模块（getNetworkType/storage 等），必须用 `ios/uts-ext-api/uts-ext-api.xcodeproj` 从 `SDK/ExtApiSrc` 自建（Debug+Release 双 slice 合成 xcframework 到 `ios/uts-ext-api/build/`）。
3. **appid**：manifest.json 顶层 `appid`（HBuilderX GUI 重新获取，CLI 无此命令）。
4. **Apple ID**：Xcode 已登录（钥匙串有 `Apple Development` 证书即可），Team ID 取自证书 OU（当前 `F9S562PLSY`）。
5. **手机**：设置 → 隐私与安全性 → 开发者模式 已开启；数据线连接并信任。

### 标准流程（命令行）

```bash
# 1. 导出本地打包资源（资源变更后重复；首次会要求 DCloud 账号手机验证）
/Applications/HBuilderX.app/Contents/MacOS/cli publish app-ios --type appResource --project <项目绝对路径>

# 2. 同步资源到宿主工程
bash ios/sync-app-resources.sh

# 2.1 构建 deviceinfo 插件（插件源码变化并重新导出资源后重复）
# 依赖已构建的 ios/uts-ext-api/build/DCloudUTSExtAPI.xcframework。
# 宿主工程已配置链接和嵌入此插件，不能仅同步 www 而漏掉原生框架。
bash ios/build-deviceinfo.sh
bash ios/uts-permission/build.sh

# 3. 模拟器验证（可选但建议）
xcodebuild -project ios/PresetApp/PresetApp.xcodeproj -scheme PresetApp \
  -sdk iphonesimulator -configuration Debug -derivedDataPath ios/PresetApp/build/DD build
xcrun simctl install <udid> ios/PresetApp/build/DD/Build/Products/Debug-iphonesimulator/PresetApp.app
xcrun simctl launch <udid> com.lisitede.preset.app

# 4. 真机构建（自动签名 + 自动生成描述文件）
xcodebuild -project ios/PresetApp/PresetApp.xcodeproj -scheme PresetApp \
  -sdk iphoneos -configuration Debug \
  DEVELOPMENT_TEAM=F9S562PLSY CODE_SIGN_STYLE=Automatic \
  CODE_SIGN_IDENTITY='Apple Development' -allowProvisioningUpdates \
  -derivedDataPath ios/PresetApp/build/DD-device build

# 5. 安装到真机（udid 见 `xcrun devicectl list devices`）
xcrun devicectl device install app --device <udid> \
  ios/PresetApp/build/DD-device/Build/Products/Debug-iphoneos/PresetApp.app

# 6. 启动（需手机已解锁；也可直接点图标）
xcrun devicectl device process launch --device <udid> com.lisitede.preset.app
```

### 验证记录（2026-11-14）

- 模拟器（iPhone 12 / iOS 17）：Home 页渲染正常，自建 DCloudUTSExtAPI 后 storage/getNetworkType 等 feature 不再缺失。
- 真机（iPhone 16e）：`BUILD SUCCEEDED` + `devicectl install` 成功；`process launch` 在锁屏时被拒（FBSOpenApplicationErrorDomain error 7），解锁后点图标即可。
- 宿主启动时序：`UniAppXSDK.start()` 必须在 `sceneDidBecomeActive` 里调用（在 `willConnectTo` 阶段调用会导致空的 UniAppWindow 被宿主窗口盖住，表现为白屏）。
- 免费证书限制：签名 7 天有效，过期需重新 `xcodebuild` + `devicectl install`；单 Apple ID 最多 10 个 App ID。

## preset-permission

在 `APP-ANDROID || APP-IOS` 条件编译块中使用同一入口。Detail 页支持输入 JSON 字符串数组，分别执行检查或申请。只有点击申请才会调用原生 `request`。

```ts
import { check, request } from "@/uni_modules/preset-permission";

function runPermission(action: typeof check) {
  try {
    action(
      ["LOCATION.FINE.WHEN_IN_USE"],
      (reasons) => console.log("onGranted", reasons),
      (reasons) => console.log("onDenied", reasons),
    );
  } catch (error) {
    console.log(String(error));
  }
}

// 检查按钮调用 runPermission(check)，申请按钮调用 runPermission(request)。
```

- 两端都支持检查和申请 `LOCATION.COARSE.WHEN_IN_USE`、`LOCATION.FINE.WHEN_IN_USE`。业务按需传入每项权限，桥接层不推断其他权限、不降级、不读取位置。
- 两个回调均收到 `PermissionReason[]`，保留输入顺序和重复项。每项包含 `permission`、`granted`、`reason` 以及平台特有字段。空数组进入 `onDenied([])`。
- 原生权限字符串、旧名称和未知名称会同步抛出异常。UTS 通过同步返回值传输原生异常，各平台的 `interceptor.js` 在 `initCheck` 和 `initRequest` 中恢复异常。业务从插件根目录导入两个方法，返回类型均为 `void`。

### Android 8+

- 插件通过 JitPack 固定 `com.github.head-js.preset-android:permission:permission-0.0.3`。插件在自己的 `utssdk/app-android/AndroidManifest.xml` 中独立声明模糊、精确和后台定位权限。结果保留 `doNotAskAgain`、`skipRequest`。
- `check` 还支持 `LOCATION.COARSE.ALWAYS`、`LOCATION.FINE.ALWAYS`。向 `request` 传入任一后台权限会触发 `onDenied`，原因为 `INVALID_REQUEST`。
- HBuilderX 的 UTS Android 扩展需配置 Android SDK、Gradle 和 JDK。标准基座不能承载该三方依赖，完整页面验收需要含该依赖的本地自定义基座。

### iOS 15+

- 结果保留 `authorizationStatus`、`accuracyAuthorization`。两种 `ALWAYS` 均不支持检查或申请，SDK 同步抛出异常。
- 插件配置和离线工程固定 `PresetIOSPermission` 0.0.2，SwiftPM 锁定 `f6e45b318e616c705b3592c89e44c23e5198ae2f` 和 PermissionsKit 12.0.0。`bash ios/uts-permission/build.sh` 使用提交的锁文件构建两个平台的框架。
- 前台定位和临时精确定位的用途说明直接维护在宿主的 `ios/PresetApp/PresetApp/Info.plist` 中。临时精确定位使用 SDK 指定的键 `PresetIOSPermission.requestTemporaryFullAccuracyAuthorization`。
- 回归时使用独立模拟器和独立 Bundle ID。验证未授权、已授权、已拒绝、重复项、空数组、非法名称以及系统弹窗。首次 FINE 只获模糊授权应进入 `onDenied`，后续主动请求 FINE 才尝试升级。

### 本地构建限制

- HBuilderX 5.34 标准 iOS 调试编译尚未通过：其自动插件工程报告无法解析传递模块 `PermissionsKit`、`LocationPermission`。相同依赖在本仓库离线插件工程中已构建并运行通过。不要把控制台后续的页面 `compiled successfully` 当作原生插件成功，也不要改用云打包；当前使用下面的离线路径。

以上构建与验收全部在本机进行，不使用云打包。

待修问题：当前 UniAppX iOS 宿主与 `preset-ios` 的 Bundle ID 都是 `com.lisitede.preset.app`，安装会互相覆盖。用户要求暂缓修复；分离标识前不再向真机覆盖安装，后续修复还需恢复原生 `preset-ios` App。本次结构对称改造仅用独立标识的模拟器 App 验收，没有修改宿主标识。
