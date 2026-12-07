import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

/// 断连现场的连接中设备快照。
///
/// 注意：这里只取「当前仍连接在系统上的设备」，不取配对列表、不扫描附近设备。
/// 断连的那一台不会出现在快照里，需要与上一条记录对比才能识别。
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
  static Future<DeviceSnapshot> capture() async {
    if (kIsWeb || !Platform.isAndroid) {
      return const DeviceSnapshot(devices: [], error: '仅 Android 支持');
    }
    try {
      if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
        return const DeviceSnapshot(devices: []);
      }
      final connected = await FlutterBluePlus.systemDevices(const [])
          .timeout(const Duration(seconds: 3), onTimeout: () => <BluetoothDevice>[]);
      final devices = connected
          .map((d) => ConnectedDevice(
                id: d.remoteId.toString(),
                name: d.platformName,
              ))
          .toList()
        ..sort((a, b) => a.displayName.compareTo(b.displayName));
      return DeviceSnapshot(devices: devices);
    } catch (e) {
      return DeviceSnapshot(devices: [], error: e.toString());
    }
  }
}
