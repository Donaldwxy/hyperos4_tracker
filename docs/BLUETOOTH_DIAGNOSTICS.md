# 蓝牙诊断：为什么耳机和手表看不到

## 结论：系统支持"蓝牙列表"，但不是所有层都对第三方开放

Android 把蓝牙信息分成四层，权限和可见性完全不同：

| 层 | 内容 | 第三方 App 能否读取 |
|---|---|---|
| ① 已配对列表 `getBondedDevices()` | 系统保存的所有配对记录 | ✅ 可读，需 `BLUETOOTH_CONNECT` |
| ② 经典蓝牙连接 A2DP / HEADSET | 耳机、音箱的音乐/通话连接 | ⚠️ 标准 Android 可读，国产 ROM / LE Audio 会失效 |
| ③ BLE GATT 连接 | 小米手表、手环 | ❌ 系统级私有，第三方读不到 |
| ④ 附近广播设备 | 蓝牙强度类 App 扫的东西 | ✅ 可读，但"附近"不等于"已连接" |

## 真机诊断结果（小米 23127PN0CC / HyperOS 4 / Android API 36）

用户回传的诊断页已经排除了权限问题：

- `BLUETOOTH_CONNECT`、`BLUETOOTH_SCAN` 均已授予；
- 蓝牙适配器已开启；
- `manager.getConnectedDevices(A2DP/HEADSET/SAP/HID/HEARING_AID/LE_AUDIO/...)`
  在这台机器上统一抛 `IllegalStateException`，所以标准 API 不可依赖；
- `GATT` 标准路径返回 0 台，但已配对设备里 **Xiaomi Watch S4、HUAWEI Sound Joy、
  HUAWEI FreeBuds 5** 的隐藏 `BluetoothDevice.isConnected()` 返回 `TRUE`。

也就是说：**OS 内部维护着连接状态，只是没有通过公开标准 API 暴露给普通 App。**
蓝牙强度类 App 扫的是广播层，不能据此判定"当前连接"。

## 修复策略：三层兜底

`readConnectedDevices()` 现在按以下顺序合并设备，按 MAC 地址去重：

1. `BluetoothManager.getConnectedDevices(profile)`：标准路径；
2. `BluetoothAdapter.getConnectedDevices(profile)`：旧路径，部分 ROM 仍有效；
3. 遍历 `getBondedDevices()`，用反射调用隐藏 `BluetoothDevice.isConnected()`
   或 `getConnectionState()`，取系统内部判定为连接中的设备。

第 3 层正是这次真机截图证明有效的路径；隐藏 API 属于 ROM 内部行为，
不保证所有机型都可用，但在当前 HyperOS 4 上确实能补回手表和耳机。

## 诊断面板用法

App 首页右上角蓝牙图标 → 「蓝牙诊断」，页面展示：

- **设备型号 / Android API**：确认系统版本；
- **BLUETOOTH_CONNECT 权限**：是否真的授予；
- **BLUETOOTH_SCAN 权限**：扫描权限状态；
- **蓝牙适配器**：开关状态；
- **各 Profile 当前连接（标准 API）**：逐个列出 `BluetoothManager.getConnectedDevices()` 的实际返回；
- **各 Profile 当前连接（旧 API 兜底）**：同一组 profile 走 `BluetoothAdapter.getConnectedDevices()` 的结果；
- **隐藏 API 判定为连接中的设备**：反射 `isConnected()` / `getConnectionState()` 返回 TRUE 的设备；
- **已配对设备 + 连接状态**：每台配对设备的 `bond` 状态、A2DP/HEADSET/GATT/LE_AUDIO 连接态，以及反射 `isConnected()` 是否可用；
- **扫描附近蓝牙设备**：主动点按钮才申请扫描权限并扫 6 秒，列出带 RSSI 的设备。

把诊断页整页截图发回，即可判断属于上面哪种情况，再决定修复方向。

## 关于"蓝牙强度 App 能看到设备"

这类 App 用的是第 ④ 层：`BluetoothLeScanner.startScan()` 扫周围的广播包 + RSSI。
它显示的是**附近正在广播的设备**，不是**手机当前连着谁**。已连接的耳机有的还在广播、
有的停止广播，所以它能看到设备，却回答不了"这台现在连着手机吗"。
照搬它的扫描方式解决不了断连判定。

## 权限说明

- `BLUETOOTH_CONNECT`：断连记录和诊断读取都需要，**首次手动打开 App 时授予**；
  给过之后自动化拉起不会再弹框。
- `BLUETOOTH_SCAN`（带 `neverForLocation`）：**只有诊断页的扫描按钮**会申请，
  用户主动点击才弹框，不参与任何自动化记录路径。
