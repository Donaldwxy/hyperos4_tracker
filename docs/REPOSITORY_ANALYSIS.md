# 两个旧仓库的历史梳理与代码判定

分析对象：`Donaldwxy/Buletooth_device_tracer`、`Donaldwxy/traceapk`。
全程只读，没有修改、推送或删除任何已有仓库内容。

## 1. traceapk

- 默认分支 `master`，只有 4 个提交（2026-02-26 的初版与 APK 上传），代码是早期 Flutter 原型：`lib/main.dart` + `database_helper.dart` + `l10n/`。
- 关键分支是 **`v1`**（`bd0982a8ef31991cc9a75ae74bda7e6fc3faf113`，版本 1.0.28），从 1.0.1 迭代到 1.0.28，提交者包含本人与 Gemini Assistant。
- `v1` 的 `main.dart` 是可信的「位置记录」实现：
  - `sqflite` 本地库 `location_tracker.db`，表 `records(id, timestamp, latitude, longitude)`，保留最近 10 条；
  - 中文模式下日期格式 `yyyy年M月d日 HH:mm:ss` —— 与效果图完全一致；
  - 定位失败时行内显示 `Error: Location services are disabled.` —— 与效果图完全一致；
  - 底部 `时区: CST` 栏 —— 与效果图一致；
  - 国内高德（`androidamap://marker`）/ 海外 Google Maps 双通道；
  - 回前台自动记录；10 秒无操作退出（该分支 HEAD 由 `initState` 的 Timer 实现）。
- 与效果图的差异：坐标只有 4 位小数、没有两个开关、没有 `Powered By Donald.Wei`、没有深色刷新按钮与定位/隐藏图标。
- 判断：**项目结构与可编译基线用 traceapk 的 v1 分支，但不要直接用 master。**

## 2. Buletooth_device_tracer

- 默认分支 `main`，11 个提交（2026-02-28），仓库描述写着「蓝牙设备的断链记录」。
- 初始提交 `dc6822` 其实是一份干净的模块化位置记录器：`lib/src/home_screen.dart`、`providers/`、`widgets/location_card.dart`，已经包含：
  - 两个内联 `SwitchListTile`：无操作退出、前台记录；
  - 5/6 位精度切换图标（`looks_6` / `looks_5`）。
- 演进过程：
  - `v1.0.2`（`2aaf4a`）：把 `lib/src/*` 全部合并进单文件 `lib/main.dart`，拆分的架构被拍平；
  - `v1.0.3`（`f32380`）：出现文案「10秒无操作自动退出」；
  - `v1.0.9`（`e3efdc`）：加入 `gpsPrecision`（默认 6 位），与效果图的 6 位坐标一致；
  - **`v1.0.10`（`d3b48e`，HEAD）：`flutter_blue_plus` + `permission_handler` 被加入，每条记录卡片里塞入蓝牙状态查询（`Bluetooth Off` / `Connected: ...`），这就是你说的「代码乱掉」——蓝牙功能与位置记录混在了一起。** 结合用户 2026-12-08 的说明，蓝牙断连检测实际由小米 HyperOS 自动化任务完成，App 只需在被拉起时记录位置；因此 v1.0.10 的蓝牙代码不只是风格问题，而是**职责错位**，应整体丢弃。
- 额外的噪声：tag `v1.0.6` / `v1.0.7` 指向一个完全无关的「设备追踪器」（实时 GPS 流、速度/海拔/方向），不属于这条位置记录产品线。
- 判断：**`v1.0.9` 是最后一个干净的位置记录版本；HEAD 不可用于继续开发。**

## 3. 哪个才是「正确、符合效果图」的代码

严格说：**两个仓库的 HEAD 都不符合效果图，且都不干净。**

- 如果你要的是「功能与设置项最接近效果图」：`Buletooth_device_tracer@v1.0.9`（`e3efdc3f4601ff3efe32274695f519c20b9ed042`）。它有 6 位坐标、10 秒退出开关、前台记录开关、高德/Google 地图跳转。
- 如果你要的是「结构完整、能直接跑、中文界面最接近效果图」：`traceapk@v1`（`bd0982a8ef31991cc9a75ae74bda7e6fc3faf113`）。它有 sqflite、中文日期、行内错误、底部时区栏。
- 效果图本身还包含尚未进任何仓库的 UI 迭代：内联开关说明文案、深色刷新按钮、薄荷色定位 FAB、`Powered By Donald.Wei`、顶部定位/日历/隐藏三图标。这部分应作为**新设计**在本仓库落地，而不是去旧仓库里找。

### 建议的干净起点

以 `traceapk@v1` 为工程骨架（sqflite + l10n + 高德/Google），把 `Buletooth_device_tracer@v1.0.9` 的 settings provider（6 位精度、10 秒退出、前台记录）移植过来，再按效果图重做 UI 层。蓝牙相关依赖与代码全部丢弃。

## 4. 污染点清单（供后续清理核对）

| 位置 | 现象 | 处理 |
| --- | --- | --- |
| `Buletooth_device_tracer@HEAD` `lib/main.dart` | `_getBluetoothStatus()`、`FlutterBluePlus`、`Permission.bluetoothConnect` 混入 `LocationRecordCard` | 删除 |
| `Buletooth_device_tracer@HEAD` `pubspec.yaml` | `flutter_blue_plus`、`permission_handler` | 删除 |
| `traceapk@v1` `pubspec.yaml` | 同样残留 `flutter_blue_plus`、`permission_handler`，但代码未 import | 删除 |
| 两个仓库 | `gh.deb` / `gh.tar.gz` / `test_file.txt`(约 41 MB) / `build/` 产物入库 | 移出版本控制，加入 `.gitignore` |
| `Buletooth_device_tracer` tags v1.0.6/v1.0.7 | 指向无关「设备追踪器」实现 | 不作为基线 |
