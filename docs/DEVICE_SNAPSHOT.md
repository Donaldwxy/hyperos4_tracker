# 设备快照：实现与边界

## 你要的语义

一条断连记录保存：**触发的那一刻，系统里仍处于连接状态的蓝牙设备列表**。不是附近扫描结果，也不是配对列表。

所以断连的那一台**不会出现在快照里**。要识别它是谁，需要把本条快照与上一条对比：上一条里在、这一条里不在的设备，界面上标为「已断开」，它就是本次断连的嫌疑设备。

## 为什么不用配对列表

- 配对（bonded）是长期关系，即使设备不在身边、早就关机的设备也会一直在列表里；
- 你关心的是「断连现场」，只有连接状态有区分度；
- 因此没有采用 `bondedDevices`。

## 为什么不再用 flutter_blue_plus

`FlutterBluePlus.systemDevices()` 底层调用的是：

```java
mBluetoothManager.getConnectedDevices(BluetoothProfile.GATT)
```

也就是**只查 BLE GATT 连接**。HUAWEI FreeBuds 5 这类经典蓝牙耳机走的是 A2DP / HEADSET profile，所以系统设置里显示「已连接」，但 App 快照里看不到——这正是你截图里「当时无设备连接」的原因。

`connectedSystemDevices` 更窄，等价于 `systemDevices([Guid("1800")])`，只查 BLE Generic Access service，同样看不到经典耳机。

## 现在的实际实现

Dart 侧通过 `MethodChannel('com.wxy.hyperos4_tracker/bluetooth')` 调用原生方法 `getConnectedDevices`。

原生侧（`MainActivity.kt`）遍历以下 profile 的 `BluetoothManager.getConnectedDevices(profile)`，按 MAC 地址合并去重：

| Profile | 常量值 | 覆盖 |
| --- | --- | --- |
| HEADSET | 1 | 通话 / 免提 |
| A2DP | 2 | 音乐耳机，如 FreeBuds |
| GATT | 7 | BLE 设备 |
| GATT_SERVER | 8 | BLE Server |
| SAP | 10 | SIM Access |
| HID_DEVICE | 19 | 键鼠 / 手表 |
| HEARING_AID | 21 | 助听器（Android 9+） |
| LE_AUDIO | 22 | LE Audio（Android 13+） |

- 返回**系统当前连接的设备**，包括其他 App 建立的连接，不只是本 App 的；
- 不调用 `startScan()`，因此不需要 `BLUETOOTH_SCAN`，也不需要「附近设备」扫描权限；
- 已有 `BLUETOOTH_CONNECT` 权限；首次手动打开 App 时授予一次，之后代码只检查、不弹窗；
- 权限被拒时直接返回空列表，**绝不弹权限框**，避免自动化拉起时卡住；
- 查询有 3 秒硬超时，失败不会阻断位置记录。

## 存储与展示

- 数据库 v2 增加 `devices_json`，v1 旧库通过 `ALTER TABLE` 兼容；
- 每条卡片列出连接中的设备名；
- 与上一条对比，消失的设备用琥珀色「已断开」标签显示。

## 已知限制

1. 配对列表不等于「在附近」，本方案不试图判断距离；
2. 旧版本（使用 `systemDevices`）生成的记录里不会有经典耳机；升级后**新记录**才会正确采集；
3. 如果连续两次断连发生在 2 秒去重窗口内，只会留下一条记录，短时断连的对比可能丢失；
4. 仍需在真机上确认 HUAWEI FreeBuds 5 的 A2DP/HEADSET 连接会被 `getConnectedDevices()` 列出。
