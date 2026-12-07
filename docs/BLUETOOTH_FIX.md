# 蓝牙设备列表：为什么旧代码失败，新实现怎么做

用户原话：「获取当前蓝牙设备的列表。但是这个功能之前代码实现一直实现不了。」

目标已确认：**已配对 / 已连接设备**（不是扫描周围设备）。

## 一、旧代码（`Buletooth_device_tracer@v1.0.10`）的三处硬伤

### 1. 权限声明与运行时申请不匹配

`AndroidManifest.xml` 只写了：

```xml
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
```

Android 12+ 读取系统已配对设备，`BLUETOOTH_CONNECT` 是必需权限；但旧代码只在记录卡片的 `initState` 里调了 `Permission.bluetoothConnect.request()`，而：

- 请求时机错误：权限弹窗出现在「历史记录卡片」里，用户往往看不到或点掉；
- Android 11 以下的 legacy 权限（`BLUETOOTH` / `BLUETOOTH_ADMIN`，`maxSdkVersion=30`）没有声明；
- 没有 `minSdk` 约束，`flutter.minSdkVersion` 随 Flutter 版本漂移，可能低于插件要求。

### 2. `await FlutterBluePlus.adapterState.first` 会永久挂起

旧代码：

```dart
if (await FlutterBluePlus.adapterState.first != BluetoothAdapterState.on) {
  return 'Bluetooth Off';
}
```

`adapterState` 是一个持续广播的 Stream。权限异常时它停在 `unauthorized`、初始化未完成时停在 `unknown`，`await .first` 就会一直等下去——表现就是「一直实现不了」、卡片永远显示 `Checking Bluetooth...`。

### 3. API 与架构双重错位

- `systemDevices([])` 取的是**系统/其他 App 已连接的设备**，不是「附近扫描结果」。如果用户想要附近设备，应该用 `startScan` + `scanResults`；而用户要的是已配对/已连接，这个函数方向是对的，但旧代码把它和「蓝牙开关状态」混在一条字符串里返回，无法展示成列表。
- 查询被塞进 `LocationRecordCard.initState`，每条历史记录都重新查一次蓝牙，造成重复权限请求、重复查询、信息互相覆盖。

## 二、新实现（`lib/providers/bluetooth_provider.dart`）

### 职责分离

蓝牙列表独立成 `BluetoothProvider` + `BluetoothScreen`，位置记录卡片完全不感知蓝牙。

### 权限（只需 CONNECT，无需 SCAN）

```xml
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />
<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30" />
```

因为不扫描周围设备，所以**不需要** `BLUETOOTH_SCAN`，也不需要「附近设备」权限和基于此的定位声明。定位权限只用于记录位置。

### 超时保护

```dart
final state = await FlutterBluePlus.adapterState.first
    .timeout(const Duration(seconds: 3),
      onTimeout: () => BluetoothAdapterState.unknown);
return state == BluetoothAdapterState.on;
```

### 两个来源合并去重

```dart
final systemDevices = await FlutterBluePlus.systemDevices(const []);
final appConnected = FlutterBluePlus.connectedDevices; // 同步 getter
```

按 `remoteId.toString()` 去重，合并成 `BtDeviceInfo`，标注「本应用 / 系统 / 已配对」。

### API 对照（flutter_blue_plus 2.x）

| 用途 | 调用 |
| --- | --- |
| 系统/其他 App 已连接设备 | `await FlutterBluePlus.systemDevices(const [])` |
| 本 App 已连接设备 | `FlutterBluePlus.connectedDevices`（同步 `List`） |
| 设备名 | `device.platformName` |
| 设备地址 | `device.remoteId.toString()`（Android 为 MAC） |
| 蓝牙开关状态流 | `FlutterBluePlus.adapterState.listen(...)` |

## 三、与系统自动化的边界

- 蓝牙断连检测：小米 HyperOS 自动化任务
- 打开 App 后的位置记录：本 App 的「切换前台自动记录」
- 蓝牙设备列表：用户主动查看或排查时用，不参与自动化触发链

这三层职责不能合并。把蓝牙检测塞回 App 会重新引入旧仓库的混乱。
