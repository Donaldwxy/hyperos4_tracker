# HyperOS4 Tracker · 干净基线

**蓝牙断连地点记录 + 已配对/已连接蓝牙设备列表**，按小米 HyperOS 4「生命感美学」设计的可编译 Flutter 工程。

> 本仓库是全新独立仓库，**没有修改** `Donaldwxy/Buletooth_device_tracer` 与 `Donaldwxy/traceapk` 中的任何代码。那两个仓库只做只读分析。

## 完整工作流

```
蓝牙设备断连
   ↓  小米 HyperOS 自动化任务检测到断连
自动化打开本 App
   ↓  「切换前台自动记录」触发
App 记录当前位置（中文时间 + 6 位坐标）存入本地
   ↓  用户点记录
跳高德 / Google Maps，看到「断连地点」
```

**App 本身不检测蓝牙断连**——那是系统自动化的职责。App 只做两件事：记录位置、列出已配对/已连接设备。

## 目录

| 路径 | 内容 |
| --- | --- |
| `lib/main.dart` | App 壳：生命周期、前台自动记录、10 秒退出、双页面 Dock |
| `lib/providers/location_provider.dart` | 位置记录、权限、地图文案 |
| `lib/providers/bluetooth_provider.dart` | 已配对/已连接设备列表（本次新功能） |
| `lib/providers/settings_provider.dart` | 两个开关 + 精度 + 地区 |
| `lib/database_helper.dart` | sqflite `records` 表，保留最近 10 条 |
| `lib/screens/` | 位置记录页、蓝牙设备页 |
| `lib/widgets/glass_card.dart` | HyperOS 4 柔光玻璃组件 |
| `android/app/src/main/AndroidManifest.xml` | 蓝牙/定位权限声明（关键修复） |
| `design/hyperos4-location-mockup.html` | 位置记录效果图 |
| `design/hyperos4-bluetooth-mockup.html` | 蓝牙设备效果图 |
| `docs/REPOSITORY_ANALYSIS.md` | 两个旧仓库的历史梳理与污染点 |
| `docs/APP_UNDERSTANDING.md` | App 定位、数据、交互理解 |
| `docs/BLUETOOTH_FIX.md` | 旧代码为什么失败、新实现怎么做 |

## 基线选择

- 工程骨架：`traceapk@v1`（sqflite、中文日期、行内错误、时区栏）
- 设置逻辑：`Buletooth_device_tracer@v1.0.9`（6 位坐标、10 秒退出、前台记录）
- 蓝牙功能：**重新实现**，不沿用两个仓库里的代码
- 效果图里新增的 UI（内联开关说明、深色刷新按钮、Powered By、定位/隐藏图标）在此落地

## 编译说明

本机没有 Flutter SDK，代码按可编译标准编写但未在本地跑过 `flutter build`。拿到装有 Flutter 的环境后：

```bash
flutter pub get
flutter analyze
flutter run
```

注意：Android 目录需要 `android/local.properties` 指向本机 Flutter SDK，且首次构建会生成 `android/gradle/wrapper` 等文件。

## 待验证点

- HyperOS 对自动化拉起、后台定位、蓝牙权限的额外限制需在真机验证；
- 冷启动首次定位与 `resumed` 可能重复，已用 2 秒去重，真机确认间隔是否合适；
- 短时间连续断连/重连时是否需要「一分钟内不重复记录」策略。
