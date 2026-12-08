import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';

import '../database_helper.dart';
import '../models/device_archive.dart';
import '../models/location_record.dart';
import '../services/device_snapshot.dart';

/// 断连记录：触发瞬间抓「连接中设备快照」+ 缓存位置，立即落库；
/// 再用系统 LocationManager 尝试精修同一条记录。
class LocationProvider with ChangeNotifier {
  /// 每天最多保留 50 条；超过时删除当日更早的记录，历史日期不清空。
  static const int maxRecordsPerDay = 50;

  List<LocationRecord> _all = [];
  List<LocationRecord> _filtered = [];
  List<LocationRecord> _allHistory = [];
  List<DeviceArchiveEntry> _deviceArchive = [];
  DateTime? _selectedDate;

  String status = '等待记录';
  bool isLoading = false;

  Future<void>? _active;

  List<LocationRecord> get records => _filtered;

  /// 按设备聚合的档案，来自全部历史记录，不受日期筛选影响。
  List<DeviceArchiveEntry> get deviceArchive => _deviceArchive;

  DateTime get selectedDate => _selectedDate ?? DateTime.now();
  bool get hasDateFilter => _selectedDate != null;
  bool get hasPendingRecord => _active != null;

  Future<void> load() async {
    // 一次读出全部历史：首页列表只展示最近 100 条，但设备档案必须覆盖所有日期。
    _allHistory = await DatabaseHelper.instance.getAllRecords();
    _deviceArchive = buildDeviceArchive(_allHistory);

    // 历史日期可能不在最近 100 条里，按日期筛选时直接回数据库查。
    _all = _selectedDate == null
        ? _allHistory.take(100).toList()
        : await DatabaseHelper.instance.getRecordsByDate(_selectedDate!);
    _applyFilter();
    notifyListeners();
  }

  Future<void> selectDate(DateTime? date) async {
    _selectedDate = date;
    await load();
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
      await _trimToDailyLimit();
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

  /// 按天限量：同一天保留最新 50 条，超出部分按时间从旧到新删除。
  /// 不跨天删除，因此历史日期会一直保留，可随时用日历筛选查看。
  Future<void> _trimToDailyLimit() async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'records',
      columns: ['id', 'timestamp'],
      orderBy: 'timestamp DESC, id DESC',
    );

    final counts = <String, int>{};
    final stale = <int>[];
    for (final row in rows) {
      final timestamp = (row['timestamp'] as String?) ?? '';
      final day = timestamp.length >= 10 ? timestamp.substring(0, 10) : '';
      final count = (counts[day] ?? 0) + 1;
      counts[day] = count;
      if (count > maxRecordsPerDay) {
        stale.add(row['id'] as int);
      }
    }
    if (stale.isEmpty) return;

    final batch = db.batch();
    for (final id in stale) {
      batch.delete('records', where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }

  Future<void> clearAll() async {
    await DatabaseHelper.instance.clearAll();
    await load();
  }

  String formatTime(LocationRecord record) {
    return DateFormat('yyyy年M月d日 HH:mm:ss', 'zh_CN').format(record.dateTime);
  }
}
