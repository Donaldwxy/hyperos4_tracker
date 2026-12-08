# 定位长期失败：根因与修复

## 现象

旧 App 被自动化唤醒后，经常「长时间没有位置」，甚至几个小时都没有新记录。新版本曾改成 8 秒超时，结果变成直接报错、同样没有记录。

## 根因（按影响排序）

### 1. `isLoading` 一次卡住，永久不再记录

旧代码和新代码都有同一行：

```dart
if (_isLoading) return;
```

如果某次定位请求没有返回（权限框没人点、定位服务被系统挂起、定位提供者无响应），`_isLoading` 永远是 `true`。之后每一次自动化唤醒走到这里都被静默丢弃——**这正好解释「长期没有记录」，而不是偶发失败**。

新版本改为：同一时刻只保留一个在途 Future，后续触发复用它，完成后自动清空；整个流程再套 12 秒硬超时，绝不永久占用。

### 2. 默认走 FusedLocationProvider，国产系统上可能长期无响应

geolocator 在 Android 上默认用 Google 的 FusedLocationProviderClient（这是定位服务，**不是 Google Maps，界面跳转始终只用高德**）。小米 HyperOS 国内版上 GMS 可能缺失或被限制，请求可能一直不回调。旧代码没有 `timeLimit`，于是无限等待。

新版本用：

```dart
AndroidSettings(
  forceLocationManager: true,
  accuracy: LocationAccuracy.high,
  timeLimit: Duration(seconds: 10),
)
```

强制走 Android 原生 `LocationManager`，绕开 GMS，并加 12 秒外层硬超时。

### 3. 超时就抛异常，一条都不留

`getCurrentPosition` 超时只抛 `TimeoutException`，**不会返回缓存位置**（geolocator 官方文档明确说明，并建议先调用 `getLastKnownPosition`）。旧代码没有回退；中间版本加了 8 秒超时后，室内冷启动基本必失败。

新版本顺序：

1. `getLastKnownPosition(forceAndroidLocationManager: true)` 取缓存，3 秒超时；
2. 立即用「触发时刻 + 缓存位置 + 设备快照」落库；
3. 再尝试精修，**更新同一条记录**，不新增记录。

因此即使精修失败，也始终有一条带设备快照的历史。来源分为 `gps` / `cached` / `none`，界面会标注「缓存位置」。

### 4. 10 秒退出会杀死尚未完成的异步写库

旧版本默认开启「10秒无操作自动退出」，启动即开始倒计时，到点 `exit(0)`。定位若超过 10 秒，进程被直接杀掉，异步写库永远不会完成。

新版本：**记录流程结束后才开始计时**。

### 5. 时间戳取在定位之后

`DateTime.now()` 原来写在 `await` 之后，定位耗时多久，断连时间就晚多久。新版本在触发瞬间取时间戳。

### 6. 权限弹窗出现在自动化路径

原代码在定位流程里遇到 `denied` 就 `requestPermission()`。静默拉起时没人点，流程卡死。新版本：自动化路径只 `checkPermission()`；权限申请只在首次手动打开 App 时执行一次。

### 7. 附带的编译错误

`home_screen.dart` 的地图回退分支引用了未定义的 `fallback` 变量，`flutter analyze` 会直接报错。已修正。

## 仍需真机确认

- HyperOS 是否把「自动化拉起」视为后台从而限制定位；
- 缓存位置的陈旧程度：界面显示「缓存位置」，但没有显示缓存年龄，如需可添加 `position_time` 的展示；
- 连续断连的去重窗口（2 秒）是否合适。
