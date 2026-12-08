# HyperOS4 Tracker · 干净基线

**断连地点记录 + 当时连接中的蓝牙设备快照**，按小米 HyperOS 4「生命感美学」设计的可编译 Flutter 工程。

> 本仓库是全新独立仓库，**没有修改** `Donaldwxy/Buletooth_device_tracer` 与 `Donaldwxy/traceapk` 中的任何代码。那两个仓库只做只读分析。

## 完整工作流

```
蓝牙设备断连
   ↓  小米 HyperOS 自动化任务检测到断连
自动化打开本 App
   ↓  「切换前台自动记录」触发（触发瞬间取时间戳）
App 立刻保存：系统缓存位置 + 当时连接中的蓝牙设备快照
   ↓  后台用 Android LocationManager 精修同一条记录
用户点记录 → 高德地图查看断连地点
记录卡上的「已断开」标签 → 看出是哪台设备断连
```

**App 本身不检测蓝牙断连**——那是系统自动化的职责。App 只做一件事：把断连现场（时间、位置、当时连接中的设备）存成一条记录。

## 目录

| 路径 | 内容 |
| --- | --- |
| `lib/main.dart` | App 壳：生命周期触发、记录完成后才启动 10 秒退出 |
| `lib/providers/location_provider.dart` | 断连记录主流程：缓存优先 + 精修 + 硬超时 |
| `lib/services/device_snapshot.dart` | 连接中设备快照 + 诊断数据读取（Android 原生通道） |
| `lib/screens/bluetooth_diagnostics_screen.dart` | 蓝牙诊断页：展示系统实际暴露的四层蓝牙数据 |
| `lib/providers/settings_provider.dart` | 两个开关 + 精度 |
| `lib/database_helper.dart` | sqflite v2：记录含 `devices_json` / `location_source` |
| `lib/screens/home_screen.dart` | 记录列表：坐标 + 连接设备 + 与上次对比的「已断开」；仅高德地图 |
| `lib/widgets/glass_card.dart` | HyperOS 4 柔光玻璃组件 |
| `android/app/src/main/kotlin/.../MainActivity.kt` | 原生蓝牙读取：遍历 A2DP/HEADSET/HID/HEARING_AID/LE_AUDIO/GATT 等 profile |
| `android/app/src/main/AndroidManifest.xml` | 定位 / 蓝牙权限声明 |
| `design/hyperos4-location-mockup.html` / `.png` | 单页效果图 |
| `docs/DEVICE_SNAPSHOT.md` | 设备快照的实现与边界 |
| `docs/BLUETOOTH_DIAGNOSTICS.md` | 耳机/手表看不到的根因与诊断面板用法 |
| `docs/LOCATION_RELIABILITY.md` | 定位长期失败的根因与修复 |
| `docs/REPOSITORY_ANALYSIS.md` | 两个旧仓库的历史梳理与污染点 |
| `docs/APP_UNDERSTANDING.md` | App 定位、数据、交互理解 |

## 基线选择

- 工程骨架：`traceapk@v1`（sqflite、中文日期、时区栏）
- 设置逻辑：`Buletooth_device_tracer@v1.0.9`（6 位坐标、10 秒退出、前台记录）
- 蓝牙部分：**重新实现**，不沿用两个仓库里的代码
- 旧代码里的蓝牙查询曾塞在记录卡片中，属于职责错位，已彻底移除

## 直接下载 APK（云端编译）

仓库已配置 GitHub Actions：推送到 `main` 后自动编译，并把 APK 发布到 Releases。

- 下载地址：https://github.com/Donaldwxy/hyperos4_tracker/releases/tag/latest-build
- 也可以在仓库 **Actions → Build Android APK → Run workflow** 手动触发一次编译。
- 每次构建会用提交短号重命名 APK，方便区分版本。
- 编译在 GitHub Actions 上完成，本机不需要 Flutter SDK。

首次安装后请**手动打开一次 App**，授予定位与「附近的设备」（`BLUETOOTH_CONNECT`）权限；之后自动化拉起不会再弹权限框。

## 地图：只用高德

- 不再调用 Google Maps，也没有 Google Maps 回退；
- 使用高德 Web URI `https://uri.amap.com/marker?...&coordinate=wgs84&callnative=1`；
- `coordinate=wgs84` 让高德把 GPS 原始坐标纠偏到 GCJ-02，避免中国大陆偏移；
- 高德 App 已安装则直接调起，未安装则打开高德网页，仍不会跳 Google。

## 权限前提（重要）

首次请**手动打开一次 App**，授予定位权限和「附近的设备」权限。之后自动化拉起时代码只检查权限、不弹窗。权限没提前给，定位与设备快照都会是空的。

注意：旧版本用 `flutter_blue_plus.systemDevices()` 只查 GATT，因此保存的记录里耳机不会显示；升级后**新记录**才会正确包含经典蓝牙耳机。

## 待真机验证

- HyperOS 对自动化拉起、后台定位的额外限制；
- 当前设备快照已覆盖 A2DP/HEADSET/LE Audio 等 profile，仍需确认你的 HUAWEI FreeBuds 5 在真机上被正确列出；
- 连续断连的去重间隔（目前 2 秒）。
