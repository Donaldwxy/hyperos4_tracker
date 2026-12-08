# HyperOS4 Tracker

**断连地点记录器**：当小米手机的自动化任务检测到蓝牙断连并打开本 App 时，App 会在切回前台的瞬间记录「当时的位置 + 当时仍连接中的蓝牙设备」，让你之后能回到地图上查看是在哪里断的、当时还有哪些设备连着。

按小米 HyperOS 4「生命感美学」设计：柔光玻璃卡片、薄荷绿主色、2.5D 图标、中文日期、6 位坐标。

> 本仓库是全新独立仓库。两个旧仓库 `Donaldwxy/Buletooth_device_tracer` 和 `Donaldwxy/traceapk` 只做只读分析，**没有修改任何代码**。

---

## 一、这个 App 到底做什么

它**不负责检测蓝牙断连**。检测断连是小米自动化任务的工作。

App 只负责一件事：**把断连现场保存成一条记录**。

```text
蓝牙设备断连
   ↓
小米 HyperOS 自动化任务检测到断连
   ↓
自动化打开本 App
   ↓
「切换前台自动记录」触发（触发瞬间取时间戳）
   ↓
立刻抓取：系统缓存位置 + 当时连接中的蓝牙设备快照
   ↓
立即落库，保证一定有一条记录
   ↓
后台用 Android LocationManager 精修同一条记录
   ↓
用户点记录 → 高德地图查看断连地点
   ↓
与上一条快照对比 → 标出「已断开」的设备
```

断连的那一台**不会出现在当前快照里**；要找出它是谁，看本条记录里相对于上一条消失的设备。界面会用琥珀色「已断开」标签标出来。

---

## 二、本次代码的关键点

### 1. 触发逻辑：冷启动补记 + 切前台记录 + 2 秒去重

`lib/main.dart` 的 `AppShell` 监听应用生命周期：

- 冷启动 `postFrameCallback` 触发一次记录；
- `AppLifecycleState.resumed`（切回前台）触发一次记录；
- 2 秒内不重复触发，避免冷启动和 resumed 各记一条；
- 「切换前台自动记录」开关是总开关，关掉后自动路径不再记录，底部手动按钮仍可用；
- 「10 秒无操作自动退出」默认关闭；打开后，**记录流程结束后才开始倒计时**，诊断页和设备档案页停留期间暂停退出。

### 2. 定位可靠性：先落库，再精修，绝不永久卡死

旧版本经常「长时间没有位置」，根因不是一个，而是一串：

| 旧问题 | 现在的处理 |
| --- | --- |
| `if (_isLoading) return` 一次卡住，之后永久不再记录 | 同一时刻只保留一个在途 Future，后续触发复用它，完成后自动清空 |
| 默认 FusedLocationProvider 在 HyperOS 上可能不回调 | `AndroidSettings(forceLocationManager: true)` 强制走 Android 原生 `LocationManager` |
| `getCurrentPosition()` 超时直接抛异常，一条不留 | 先 `getLastKnownPosition()` 拿缓存，立即落库；精修失败也保留缓存记录 |
| 10 秒退出计时器在启动时就跑，杀掉异步写库 | 计时器在记录完成后才启动 |
| 时间戳取在 `await` 之后 | 时间戳取在触发瞬间 |
| 自动化路径里弹权限框，没人点就卡死 | 自动化路径只 `checkPermission()`；权限申请只在首次手动打开 App 时做一次 |
| `timeLimit` 缺失导致无限等 | 内层 10 秒 + 外层 12 秒硬超时 |

记录来源分三种：`gps` / `cached` / `none`，界面会标注「缓存位置」。

### 3. 设备快照：不是配对列表，也不是附近扫描

用户要的语义是：**触发那一刻，系统里仍处于连接状态的蓝牙设备**。

所以：

- 不存 `getBondedDevices()`：配对是长期关系，关机设备也会一直在列表里；
- 不存 BLE 扫描结果：扫描只能说明「附近有」，不能说明「连着」；
- 不用 `flutter_blue_plus.systemDevices()`：它底层只查 `BluetoothProfile.GATT`，看不到 A2DP/HEADSET 经典蓝牙耳机。

Dart 侧通过 `MethodChannel('com.wxy.hyperos4_tracker/bluetooth')` 调 Android 原生方法。原生侧 `readConnectedDevices()` 按三层兜底合并，按 MAC 地址去重：

1. **标准 API**：`BluetoothManager.getConnectedDevices(profile)`，覆盖 HEADSET / A2DP / GATT / GATT_SERVER / SAP / HID / HEARING_AID / LE_AUDIO；
2. **旧 API 反射**：API 36 已移除 `BluetoothAdapter.getConnectedDevices()` 的公开符号，改为反射调用，拿不到就跳过；
3. **隐藏 API 兜底**：遍历 `getBondedDevices()`，反射调用 `BluetoothDevice.isConnected()` / `getConnectionState()`，取系统内部判定为连接中的设备。

第 3 层是这次真机诊断的关键发现：在当前 HyperOS 4 上，标准 A2DP/HEADSET 路径统一抛 `IllegalStateException`，但隐藏 `isConnected()` 对小米手表、FreeBuds 5、Sound Joy 仍返回 `TRUE`。

查询有 3 秒硬超时，失败不会阻断位置记录；权限缺失时返回空列表，绝不弹框。

### 4. 蓝牙诊断面板：把系统实际返回的内容原样摊开

首页右上角蓝牙图标 → 「蓝牙诊断」。页面展示：

- 设备型号 / Android API；
- `BLUETOOTH_CONNECT` / `BLUETOOTH_SCAN` 权限状态；
- 蓝牙适配器开关状态；
- 各 Profile 当前连接（标准 API）；
- 各 Profile 当前连接（旧 API 反射兜底）；
- 隐藏 API 判定为连接中的设备；
- 已配对设备 + 每台设备的 bond / 各 profile 连接态 / `isConnected()` 反射结果；
- 「扫描附近蓝牙设备」按钮：用户主动点击才申请扫描权限，扫 6 秒并列出 RSSI。

诊断页打开时暂停自动退出，避免用户还没看完就被杀进程。

### 5. 设备档案：按设备查「最后一次出现在哪里」

首页的「设备档案」卡片把**全部历史记录**按蓝牙设备聚合，回答一个更直接的问题：**我这只耳机最后一次连着手机是什么时候、在哪里？**

实现要点：

- `DatabaseHelper.getAllRecords()` 读取全部记录，不受首页「最近 100 条」和日期筛选限制；
- `buildDeviceArchive()` 用与首页记录卡相同的判定：某设备在较早记录里存在、在当前记录里消失，就在当前记录上生成一条「已断开」事件；
- 每台设备展示最后连接时间、最后断开时间、连接/断开次数；点进去是这台设备的完整时间线，每条都能跳高德；
- 设备名优先用较新快照里的名字，较新快照没带名字时用较旧记录补上；
- 档案页和详情页同样暂停 10 秒自动退出。

关于「蓝牙强度 App 能看到设备」：那些 App 用的是 `BluetoothLeScanner.startScan()`，扫的是附近广播包，只能说明「设备存在」，不能回答「手机此刻连着谁」。本 App 不把扫描结果当作连接列表。

### 6. 地图：只用高德，彻底移除 Google Maps

- 没有 Google Maps 回退，也没有国内/海外切换；
- 固定使用高德 Web URI：
  `https://uri.amap.com/marker?...&coordinate=wgs84&callnative=1`
- `coordinate=wgs84` 让高德把 GPS 原始坐标纠偏到 GCJ-02，避免中国大陆偏移；
- 装了高德 App 会直接调起，没装则打开高德网页，仍然不会跳 Google。

### 7. 数据与界面

- sqflite 数据库 v2，新增 `devices_json`、`location_source`、`position_time`；v1 旧库通过 `ALTER TABLE` 兼容；
- 按日期保留：**每天最多 50 条**，同一天超出时删除更早的记录，历史日期不会清空；按日期筛选时直接查数据库，可查看任意历史日期；
- 中文日期 `yyyy年M月d日 HH:mm:ss`，时区栏显示 `时区: CST`；
- 坐标保留 6 位小数；
- 记录卡显示连接中的设备，并与上一条对比标注「已断开」；
- 支持按日期筛选记录；
- 柔光玻璃卡片、薄荷绿主色、点按反馈，贴近 HyperOS 4 视觉；
- 界面固定中文。

#### 存储占用估算

按每天 50 条、SQLite 实测（VACUUM 后，包含 3 台典型设备快照）：

| 场景 | 1 天 | 1 个月 | 1 年 | 5 年 |
| --- | --- | --- | --- | --- |
| 无设备快照 | 约 20 KB | 约 160 KB | 约 1.75 MB | 约 8.7 MB |
| 3 台设备快照 | 约 28 KB | 约 440 KB | 约 5.1 MB | 约 25.5 MB |
| 6 台设备快照 | 约 36 KB | 约 680 KB | 约 8.0 MB | 约 39.7 MB |

真机上还会受 SQLite 页对齐、WAL 临时文件和文件系统块大小影响，通常略高一些，但量级不变。长期保留的台账非常轻，远小于 APK 本身的约 50 MB。

---

## 三、目录结构

| 路径 | 内容 |
| --- | --- |
| `lib/main.dart` | App 壳：生命周期触发、2 秒去重、记录完成后才启动退出计时 |
| `lib/providers/location_provider.dart` | 断连记录主流程：缓存优先 + 精修 + 硬超时 + 权限只检查 |
| `lib/providers/settings_provider.dart` | 两个开关 + 坐标精度；地图固定中文高德 |
| `lib/services/device_snapshot.dart` | 设备快照与诊断数据的 MethodChannel 封装 |
| `lib/services/map_launcher.dart` | 高德地图跳转（首页与设备档案共用，无 Google 回退） |
| `lib/services/app_runtime.dart` | 诊断页 / 设备档案页活跃状态，暂停自动退出 |
| `lib/database_helper.dart` | sqflite v2 表结构、迁移、查询、清理、全量读取 |
| `lib/models/location_record.dart` | 记录模型，含设备快照 JSON 与定位来源 |
| `lib/models/device_archive.dart` | 设备档案聚合：按设备生成连接/断开事件时间线 |
| `lib/screens/home_screen.dart` | 记录列表、设备标签、已断开对比、设备档案入口 |
| `lib/screens/device_archive_screen.dart` | 设备档案列表与单设备时间线 |
| `lib/screens/bluetooth_diagnostics_screen.dart` | 蓝牙诊断页 |
| `lib/widgets/glass_card.dart` | HyperOS 4 柔光玻璃组件 |
| `android/app/src/main/kotlin/.../MainActivity.kt` | 原生蓝牙读取、三层兜底、诊断与 BLE 扫描通道 |
| `android/app/src/main/AndroidManifest.xml` | 定位 / 蓝牙 / 网络权限声明 |
| `design/hyperos4-location-mockup.html` / `.png` | 单页效果图 |
| `docs/DEVICE_SNAPSHOT.md` | 设备快照实现与边界 |
| `docs/BLUETOOTH_DIAGNOSTICS.md` | 耳机/手表看不到的真机诊断结论 |
| `docs/LOCATION_RELIABILITY.md` | 定位长期失败的根因与修复 |
| `docs/REPOSITORY_ANALYSIS.md` | 两个旧仓库的历史梳理 |
| `docs/APP_UNDERSTANDING.md` | App 定位、数据与交互理解 |
| `.github/workflows/build-apk.yml` | 云端编译并发布 APK |

---

## 四、下载与安装

仓库已配置 GitHub Actions：推送到 `main` 自动编译，并把 APK 发布到 Releases 标签 `latest-build`。

- Releases：<https://github.com/Donaldwxy/hyperos4_tracker/releases/tag/latest-build>
- 已验证可用版本直链（包含隐藏 API 兜底）：
  <https://github.com/Donaldwxy/hyperos4_tracker/releases/download/latest-build/hyperos4-tracker-438bf67.apk>
- 文件名中的 `438bf67` 是当时提交短号，用来区分版本。Release 里会保留多个历史 APK；后续代码更新会生成新 APK，请以 Releases 中**最新成功构建**为准。
- 也可以在 **Actions → Build Android APK → Run workflow** 手动触发一次编译。
- 编译在云端完成，本机不需要 Flutter SDK。

`438bf67` 版本的校验信息：

```text
SHA256: f202b12f0bf64f11ea8149638eaa3c29d3dce39002c678a7c35ac04ba94d4733
大小:   52,429,918 字节
```

### 首次使用

1. 安装后**手动打开一次 App**；
2. 授予定位权限；
3. 授予「附近的设备」/ `BLUETOOTH_CONNECT` 权限；
4. 确认「切换前台自动记录」开关是打开状态；
5. 之后自动化任务拉起 App 时，不会再弹权限框；
6. 想按设备查最后出现地点，点首页「设备档案」。

权限说明：

| 权限 | 用途 | 是否自动化路径弹框 |
| --- | --- | --- |
| 定位（粗略 + 精确） | 记录断连地点 | 否，只在首次手动打开时申请 |
| `BLUETOOTH_CONNECT` | 读取当前连接中的蓝牙设备 | 否，只在首次手动打开时申请 |
| `BLUETOOTH_SCAN` | 仅诊断页「扫描附近蓝牙设备」按钮 | 否，用户主动点击才申请 |
| `INTERNET` | 调起高德 Web URI | 不需要运行时申请 |

---

## 五、已知边界

- 隐藏 API `isConnected()` / `getConnectionState()` 属于 ROM 内部行为，不保证所有机型都可用；在当前 HyperOS 4 / Android API 36 真机上已验证有效。
- 小米手表等 BLE GATT 连接通常由小米穿戴 App 持有；标准 GATT API 对第三方不可见，只有隐藏 API 可能补回。
- 升级前的旧记录没有设备快照，无法补采；只有升级后的新记录才包含设备信息。
- 连续断连若发生在 2 秒去重窗口内，只会留下一条记录。
- 缓存位置会标注「缓存位置」，但暂不显示缓存年龄。
- 记录坐标是**手机当时的位置**，不是蓝牙设备自身的位置；设备放在盒里休眠断连、而人已走远时，坐标会偏离设备实际所在处。
- 「已断开」是相邻两条记录做差集推断出来的，不是系统直接回报的断连设备；如果整段断连窗口内一次记录都没有，就无法推断。
- HyperOS 对自动化拉起和后台定位仍可能有额外限制，需按机型真机验证。

---

## 六、本地构建

```bash
flutter pub get
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter build apk --release
```

云端 CI 环境：Flutter 3.50.2 / Java 17 / AGP 9。仓库是手写工程，CI 会先用 `flutter create --platforms=android --org com.wxy --project-name hyperos4_tracker --no-pub .` 补齐 Gradle wrapper 和启动图标等脚手架，再编译。

---

## 七、基线来源

- 工程骨架：`traceapk@v1`（sqflite、中文日期、时区栏）
- 设置逻辑：`Buletooth_device_tracer@v1.0.9`（6 位坐标、10 秒退出、切前台记录）
- 蓝牙部分：完全重新实现，不沿用两个旧仓库里的蓝牙代码
- 旧代码把蓝牙查询塞进记录卡片 `initState`，属于职责错位，已彻底移除

详细梳理见 `docs/REPOSITORY_ANALYSIS.md` 与 `docs/APP_UNDERSTANDING.md`。
