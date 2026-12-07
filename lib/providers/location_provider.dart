import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';

import '../database_helper.dart';
import '../models/location_record.dart';

/// 位置记录：自动化拉起 App 后调用 record() 落一条记录。
class LocationProvider with ChangeNotifier {
  List<LocationRecord> _all = [];
  List<LocationRecord> _filtered = [];
  DateTime? _selectedDate;

  String status = '等待记录';
  bool isLoading = false;

  List<LocationRecord> get records => _filtered;
  DateTime get selectedDate => _selectedDate ?? DateTime.now();
  bool get hasDateFilter => _selectedDate != null;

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

  /// 由前台自动记录 / 手动按钮 / 冷启动调用。
  /// 时间戳取“被触发的时刻”，坐标取“拿到定位的时刻”，两者接近即可。
  Future<void> record({bool showErrors = true}) async {
    if (isLoading) return;
    isLoading = true;
    if (showErrors) {
      status = 'Getting your current location...';
      notifyListeners();
    }

    try {
      final position = await _getPosition();
      final now = DateTime.now();
      await DatabaseHelper.instance.create(
        LocationRecord(
          timestamp: now.toIso8601String(),
          latitude: position.latitude,
          longitude: position.longitude,
        ),
      );
      // 保证台账只保留最近 10 条
      await _trimToTen();
      await load();
      status = 'Successfully recorded your location!';
    } catch (e) {
      // 效果图里的行内错误提示文案：Error: Location services are disabled.
      status = 'Error: ${e.toString().replaceAll('Exception: ', '')}';
      if (kDebugMode) debugPrint('record() failed: $e');
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<Position> _getPosition() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw 'Location services are disabled.';
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw 'Location permissions are denied.';
    }
    if (permission == LocationPermission.deniedForever) {
      throw 'Location permissions are permanently denied.';
    }

    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 8),
      ),
    );
  }

  Future<void> _trimToTen() async {
    // 取多几条再截断：Common 数据库不支持 DELETE ... LIMIT 子查询时，
    // 用主键逐条删除最稳。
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
