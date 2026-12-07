# 设备快照：实现与边界

## 你要的语义

一条断连记录保存：**触发的那一刻，系统里仍处于连接状态的蓝牙设备列表**。不是附近扫描结果，也不是配对列表。

所以断连的那一台**不会出现在快照里**。要识别它是谁，需要把本条快照与上一条对比：上一条里在、这一条里不在的设备，界面上标为「已断开」，它就是本次断连的嫌疑设备。

## 为什么不用配对列表

- 配对（bonded）是长期关系，即使设备不在身边、早就关机的设备也会一直在列表里；
- 你关心的是「断连现场」，只有连接状态有区分度；
- `FlutterBluePlus.bondedDevices` 虽然可用，但对这个判断没有帮助，因此没有采用。

## 实际调用

```dart
FlutterBluePlus.connectedSystemDevices
```

- 返回**系统当前连接的设备**，包括其他 App 建立的连接，不只是本 App 的；
- `FlutterBluePlus.connectedDevices` 只返回本 App 自己连接的设备，本场景几乎永远为空，不用；
- 不调用 `startScan()`，因此不需要 `BLUETOOTH_SCAN`，也不需要「附近设备」扫描权限；
- 已有 `BLUETOOTH_CONNECT` 权限声明；首次手动打开 App 时申请一次，之后只检查。

快照加了 3 秒硬超时。权限被拒、蓝牙关闭、查询失败时，快照为空但**不会阻断位置记录**。

## 存储与展示

- 数据库 v2 增加 `devices_json`，v1 旧库通过 `ALTER TABLE` 兼容；
- 每条卡片列出连接中的设备名；
- 与上一条对比，消失的设备用琥珀色「已断开」标签显示。

## 已知限制

1. 配对列表不等于「在附近」，本方案不试图判断距离；
2. 经典蓝牙音频（A2DP / HEADSET）是否出现在 `connectedSystemDevices` 需真机确认。如果没有，补一个 MethodChannel 调 `BluetoothManager.getConnectedDevices(BluetoothProfile.HEADSET)` 即可，不影响其余逻辑；
3. 如果连续两次断连发生在 2 秒去重窗口内，只会留下一条记录，短时断连的对比可能丢失。
