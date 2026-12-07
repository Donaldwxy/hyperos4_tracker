import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

/// 一条蓝牙设备记录。
class BtDeviceInfo {
  final String id; // Android 上是 MAC，iOS 上是随机 UUID
  final String name;
  final bool connectedToApp;
  final bool systemConnected;

  const BtDeviceInfo({
    required this.id,
    required this.name,
    required this.connectedToApp,
    required this.systemConnected,
  });

  String get displayName => name.isNotEmpty ? name : id;
}

/// 已配对/已连接设备列表。
///
/// 与旧代码最大的不同：
/// 1. 不扫描（不调用 startScan），因此不需要 BLUETOOTH_SCAN / 定位权限；
/// 2. 不把查询塞进每条位置记录卡片，职责独立；
/// 3. adapterState.first 加超时，权限异常时不会永久挂起；
/// 4. systemDevices 与 connectedDevices 合并去重。
class BluetoothProvider with ChangeNotifier {
  List<BtDeviceInfo> _devices = [];
  String _status = '尚未加载';
  bool _isLoading = false;

  List<BtDeviceInfo> get devices => _devices;
  String get status => _status;
  bool get isLoading => _isLoading;
  int get connectedCount =>
      _devices.where((d) => d.connectedToApp || d.systemConnected).length;

  Future<void> load() async {
    if (_isLoading) return;
    _isLoading = true;
    _status = '正在读取设备…';
    notifyListeners();

    try {
      if (!await _ensurePermission()) {
        _devices = [];
        _status = 'Bluetooth permission denied.';
        return;
      }

      final adapterOn = await _isAdapterOn();
      if (!adapterOn) {
        _devices = [];
        _status = 'Bluetooth Off';
        return;
      }

      // systemDevices：被系统/其他 App 连接的设备（Android 上参数被忽略）
      final systemDevices = await FlutterBluePlus.systemDevices(const []);

      // connectedDevices：本 App 已连接的设备（同步 getter）
      final appConnected = FlutterBluePlus.connectedDevices;
      final appConnectedIds =
          appConnected.map((d) => d.remoteId.toString()).toSet();

      final merged = <String, BtDeviceInfo>{};
      for (final d in systemDevices) {
        final id = d.remoteId.toString();
        merged[id] = BtDeviceInfo(
          id: id,
          name: d.platformName,
          connectedToApp: appConnectedIds.contains(id),
          systemConnected: true,
        );
      }
      for (final d in appConnected) {
        final id = d.remoteId.toString();
        final existing = merged[id];
        if (existing == null) {
          merged[id] = BtDeviceInfo(
            id: id,
            name: d.platformName,
            connectedToApp: true,
            systemConnected: false,
          );
        } else {
          merged[id] = BtDeviceInfo(
            id: id,
            name: existing.name.isNotEmpty ? existing.name : d.platformName,
            connectedToApp: true,
            systemConnected: true,
          );
        }
      }

      _devices = merged.values.toList()
        ..sort((a, b) {
          final aOn = a.connectedToApp || a.systemConnected ? 0 : 1;
          final bOn = b.connectedToApp || b.systemConnected ? 0 : 1;
          final byState = aOn.compareTo(bOn);
          return byState != 0 ? byState : a.displayName.compareTo(b.displayName);
        });
      _status = _devices.isEmpty ? 'No connected devices' : '${_devices.length} 台设备';
    } catch (e) {
      _devices = [];
      _status = 'Error: ${e.toString().replaceAll('Exception: ', '')}';
      if (kDebugMode) debugPrint('bluetooth load failed: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> _ensurePermission() async {
    if (kIsWeb) return false;
    if (Platform.isAndroid) {
      final status = await Permission.bluetoothConnect.request();
      return status.isGranted;
    }
    // iOS/macOS 不需要运行时蓝牙权限，系统弹窗由插件触发
    return true;
  }

  /// 关键修复：不要用裸 `await FlutterBluePlus.adapterState.first`。
  /// 权限异常时状态可能停在 unauthorized，裸 await 会永久挂起。
  Future<bool> _isAdapterOn() async {
    final state = await FlutterBluePlus.adapterState
        .first
        .timeout(const Duration(seconds: 3), onTimeout: () => BluetoothAdapterState.unknown);
    return state == BluetoothAdapterState.on;
  }
}
