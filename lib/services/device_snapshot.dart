import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 断连现场的连接中设备快照。
///
/// 只取「当前仍连接在系统上的设备」，不取配对列表、不扫描附近设备。
/// 断连的那一台不会出现在快照里，需要与上一条记录对比才能识别。
///
/// 实现走 Android 原生 MethodChannel，依次尝试：
/// 1. BluetoothManager.getConnectedDevices()（标准 API）；
/// 2. BluetoothAdapter.getConnectedDevices()（旧 API 兜底）；
/// 3. 已配对设备上反射 BluetoothDevice.isConnected() / getConnectionState()。
/// HyperOS 4 实测第 1 层会抛异常、第 2/3 层仍能补全手表和耳机。
/// 不用 flutter_blue_plus：它的 systemDevices() 底层只查 GATT，看不到经典蓝牙耳机。
class ConnectedDevice {
  final String id;
  final String name;

  const ConnectedDevice({required this.id, required this.name});

  String get displayName => name.isNotEmpty ? name : id;

  Map<String, dynamic> toMap() => {'id': id, 'name': name};

  factory ConnectedDevice.fromMap(Map<String, dynamic> map) => ConnectedDevice(
        id: (map['id'] ?? '').toString(),
        name: (map['name'] ?? '').toString(),
      );
}

class DeviceSnapshot {
  final List<ConnectedDevice> devices;
  final String? error;

  const DeviceSnapshot({required this.devices, this.error});

  bool get isEmpty => devices.isEmpty;

  String toJson() => jsonEncode(<String, dynamic>{
        'devices': devices.map((d) => d.toMap()).toList(),
        if (error != null) 'error': error,
      });

  static DeviceSnapshot fromJson(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const DeviceSnapshot(devices: []);
    }
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final list = (decoded['devices'] as List? ?? [])
          .whereType<Map>()
          .map((m) => ConnectedDevice.fromMap(Map<String, dynamic>.from(m)))
          .toList();
      return DeviceSnapshot(devices: list, error: decoded['error'] as String?);
    } catch (_) {
      return const DeviceSnapshot(devices: [], error: '快照解析失败');
    }
  }

  /// 只读取系统连接状态，绝不弹权限框——自动化拉起时没有人可以点。
  static const MethodChannel _channel =
      MethodChannel('com.wxy.hyperos4_tracker/bluetooth');

  /// 诊断：读取原生侧导出的各层蓝牙信息（全部为字符串，避免嵌套类型转换）。
  /// 这是用户主动点开诊断页时调用，不会在自动化路径触发。
  static Future<Map<String, String>> diagnose() async {
    if (kIsWeb) return {'error': 'Web 不支持'};
    try {
      final raw = await _channel.invokeMapMethod<String, String>('diagnose');
      return raw ?? {'error': '原生通道返回空'};
    } on MissingPluginException {
      return {'error': '原生蓝牙通道未就绪'};
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  /// 诊断：申请「附近设备」权限并扫描 6 秒，返回带 RSSI 的字符串列表。
  static Future<List<String>> scanNearby() async {
    if (kIsWeb) return const ['Web 不支持'];
    try {
      final raw = await _channel.invokeListMethod<String>('scanNearby');
      return raw ?? const ['原生通道返回空'];
    } on MissingPluginException {
      return const ['原生蓝牙通道未就绪'];
    } catch (e) {
      return [e.toString()];
    }
  }

  static Future<DeviceSnapshot> capture() async {
    if (kIsWeb) {
      return const DeviceSnapshot(devices: [], error: 'Web 不支持');
    }
    try {
      final raw = await _channel
          .invokeListMethod<Map<dynamic, dynamic>>('getConnectedDevices')
          .timeout(const Duration(seconds: 3), onTimeout: () => null);
      if (raw == null) {
        return const DeviceSnapshot(devices: []);
      }
      final devices = raw
          .map((m) => ConnectedDevice(
                id: (m['address'] ?? '').toString(),
                name: (m['name'] ?? '').toString(),
              ))
          .where((d) => d.id.isNotEmpty)
          .toList()
        ..sort((a, b) => a.displayName.compareTo(b.displayName));
      return DeviceSnapshot(devices: devices);
    } on MissingPluginException {
      return const DeviceSnapshot(
          devices: [], error: '原生蓝牙通道未就绪');
    } catch (e) {
      return DeviceSnapshot(devices: [], error: e.toString());
    }
  }
}
