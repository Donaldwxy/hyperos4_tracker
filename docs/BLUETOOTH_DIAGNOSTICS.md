# 蓝牙诊断：为什么耳机和手表看不到

## 结论：系统支持"蓝牙列表"，但不是所有层都对第三方开放

Android 把蓝牙信息分成四层，权限和可见性完全不同：

| 层 | 内容 | 第三方 App 能否读取 |
|---|---|---|
| ① 已配对列表 `getBondedDevices()` | 系统保存的所有配对记录 | ✅ 可读，需 `BLUETOOTH_CONNECT` |
| ② 经典蓝牙连接 A2DP / HEADSET | 耳机、音箱的音乐/通话连接 | ⚠️ 标准 Android 可读，国产 ROM / LE Audio 会失效 |
| ③ BLE GATT 连接 | 小米手表、手环 | ❌ 系统级私有，第三方读不到 |
| ④ 附近广播设备 | 蓝牙强度类 App 扫的东西 | ✅ 可读，但"附近"不等于"已连接" |

## 两个现象的根因

### 小米手表看不到 —— 系统限制，普通 App 无解

手表走 BLE GATT，连接由小米穿戴 App 持有。Android 8.0 起规定
`getConnectedDevices(GATT)` 只返回**本 App 自己建立的** GATT 连接，
别的 App 持有的连接一律不可见。这是隐私设计，除非系统签名或 root，无法绕过。

### 耳机看不到 —— 三种可能，需要真机数据区分

1. `BLUETOOTH_CONNECT` 权限没真正授予；
2. 耳机走的是 **LE Audio**（`LE_AUDIO` / `LE_AUDIO_GROUP` profile），不走 A2DP；
3. HyperOS 改了 `getConnectedDevices()` 的行为，返回空。

## 诊断面板用法

App 首页右上角蓝牙图标 → 「蓝牙诊断」，页面展示：

- **设备型号 / Android API**：确认系统版本；
- **BLUETOOTH_CONNECT 权限**：是否真的授予；
- **BLUETOOTH_SCAN 权限**：扫描权限状态；
- **蓝牙适配器**：开关状态；
- **各 Profile 当前连接**：逐个列出 A2DP / HEADSET / GATT / HID / HEARING_AID / LE_AUDIO / LE_AUDIO_GROUP 的实际返回；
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
