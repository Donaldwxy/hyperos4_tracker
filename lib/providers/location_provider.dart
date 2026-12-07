import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';

import '../database_helper.dart';
import '../models/location_record.dart';
import '../services/device_snapshot.dart';

/// 断连记录：触发瞬间抓「连接中设备快照」+ 缓存位置，立即落库；
/// 再用系统 LocationManager 尝试精修同一条记录。
class LocationProvider with ChangeNotifier {
  List<LocationRecord> _all = [];
  List<LocationRecord> _filtered = [];
  DateTime? _selectedDate;

  String status = '等待记录';
  bool isLoading = false;

  Future<void>? _active;

  List<LocationRecord> get records => _filtered;
  DateTime get selectedDate => _selectedDate ?? DateTime.now();
  bool get hasDateFilter => _selectedDate != null;
  bool get hasPendingRecord => _active != null;

  Future<void> load() async {
    _all = await DatabaseHelper.instance.getRecentRecords(limit: 100);
    _applyFilter();
    notifyListeners();
  }

  void selectDate(DateTime? date) {
    _selectedDate = date;
    _applyFilter();
    notifyListeners();
  }

  void _applyFilter() {
    if (_selectedDate == null) {
      _filtered = List.from(_all);
      return;
    }
    final d = _selectedDate!;
    _filtered = _all
        .where((r) => r.dateTime.year == d.year &&
            r.dateTime.month == d.month &&
            r.dateTime.day == d.day)
        .toList();
  }

  /// 一次触发只有一条在途记录；后续触发复用同一个 Future，
  /// 不再用「isLoading 就静默 return」——那会让一次卡住导致永久不再记录。
  Future<void> record({bool showErrors = true}) {
    final running = _active;
    if (running != null) return running;

    final future = _recordInternal(showErrors);
    _active = future;
    future.whenComplete(() {
      if (identical(_active, future)) _active = null;
    });
    return future;
  }

  Future<void> _recordInternal(bool showErrors) async {
    // 时间戳必须是触发时刻，而不是定位完成时刻。
    final triggeredAt = DateTime.now();
    isLoading = true;
    if (showErrors) {
      status = 'Getting your current location...';
      notifyListeners();
    }

    try {
      // 1) 连接中设备快照（不扫描、不弹权限框）。
      final snapshot = await DeviceSnapshot.capture();

      // 2) 系统缓存位置：毫秒级，保证「一定有可落库的东西」。
      Position? cached;
      try {
        cached = await Geolocator.getLastKnownPosition(
          forceAndroidLocationManager: true,
        ).timeout(const Duration(seconds: 3));
      } catch (_) {
        cached = null;
      }

      // 3) 权限只检查，不在自动化路径里弹框。
      final permissionError = await _checkReady();

      final saved = await DatabaseHelper.instance.create(
        LocationRecord(
          timestamp: triggeredAt.toIso8601String(),
          latitude: cached?.latitude ?? 0,
          longitude: cached?.longitude ?? 0,
          devicesJson: snapshot.toJson(),
          locationSource: cached == null ? 'none' : 'cached',
          positionTime: cached?.timestamp.toIso8601String(),
        ),
      );
      await _trimToTen();
      await load();

      if (permissionError != null) {
        status = 'Error: $permissionError（设备快照已保存）';
        return;
      }

      // 4) 精修：强制 Android LocationManager，绕开国产系统上不可靠的
      //    FusedLocationProvider；硬超时 12 秒，失败也保留已落库记录。
      try {
        final fresh = await Geolocator.getCurrentPosition(
          locationSettings: AndroidSettings(
            forceLocationManager: true,
            accuracy: LocationAccuracy.high,
            timeLimit: const Duration(seconds: 10),
          ),
        ).timeout(const Duration(seconds: 12));

        if (saved.id != null) {
          await DatabaseHelper.instance.updatePosition(
            saved.id!,
            latitude: fresh.latitude,
            longitude: fresh.longitude,
            positionTime: fresh.timestamp.toIso8601String(),
            source: 'gps',
          );
          await load();
        }
        status = snapshot.isEmpty
            ? 'Successfully recorded your location!'
            : 'Successfully recorded your location!（${snapshot.devices.length} 台设备连接中）';
      } catch (e) {
        status = 'Error: ${_clean(e)}（已保存${cached == null ? '设备快照' : '缓存位置与设备快照'}）';
      }
    } catch (e) {
      status = 'Error: ${_clean(e)}';
      if (kDebugMode) debugPrint('record() failed: $e');
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// 首次由用户手动打开时授予一次；之后自动化路径只检查不申请。
  Future<void> requestPermissionsOnce() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (!kIsWeb && Platform.isAndroid) {
        final bt = await Permission.bluetoothConnect.status;
        if (!bt.isGranted) await Permission.bluetoothConnect.request();
      }
    } catch (e) {
      if (kDebugMode) debugPrint('permission request failed: $e');
    }
  }

  Future<String?> _checkReady() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return 'Location services are disabled.';
    }
    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      return 'Location permissions are denied.';
    }
    if (permission == LocationPermission.deniedForever) {
      return 'Location permissions are permanently denied.';
    }
    return null;
  }

  static String _clean(Object e) =>
      e.toString().replaceAll('Exception: ', '').replaceAll('TimeoutException', '定位超时');

  Future<void> _trimToTen() async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'records',
      columns: ['id'],
      orderBy: 'timestamp DESC, id DESC',
    );
    if (rows.length <= 10) return;
    final stale = rows.skip(10).map((r) => r['id'] as int).toList();
    for (final id in stale) {
      await db.delete('records', where: 'id = ?', whereArgs: [id]);
    }
  }

  Future<void> clearAll() async {
    await DatabaseHelper.instance.clearAll();
    await load();
  }

  String formatTime(LocationRecord record, bool mainland) {
    final fmt = mainland ? 'yyyy年M月d日 HH:mm:ss' : 'MMM d, yyyy - hh:mm:ss a';
    return DateFormat(fmt, mainland ? 'zh_CN' : 'en_US').format(record.dateTime);
  }
}
