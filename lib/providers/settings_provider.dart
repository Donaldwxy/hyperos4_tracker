import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 效果图里的两个开关 + 精度。地图固定使用高德，不再提供国内/海外切换。
class SettingsProvider with ChangeNotifier {
  static const _kInactivity = 'inactivityTimeoutEnabled';
  static const _kForeground = 'recordOnForegroundEnabled';
  static const _kPrecision = 'gpsPrecision';

  bool _inactivityTimeoutEnabled = false; // 效果图：关闭
  bool _recordOnForegroundEnabled = true; // 效果图：开启（自动化触发的关键）
  int _gpsPrecision = 6; // 效果图：6 位小数

  bool get inactivityTimeoutEnabled => _inactivityTimeoutEnabled;
  bool get recordOnForegroundEnabled => _recordOnForegroundEnabled;
  int get gpsPrecision => _gpsPrecision;

  /// 界面固定中文；地图永远走高德，避免中文环境下误跳 Google Maps。
  Locale get locale => const Locale('zh');

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _inactivityTimeoutEnabled = prefs.getBool(_kInactivity) ?? false;
    _recordOnForegroundEnabled = prefs.getBool(_kForeground) ?? true;
    _gpsPrecision = prefs.getInt(_kPrecision) ?? 6;
    notifyListeners();
  }

  Future<void> setInactivityTimeout(bool value) async {
    _inactivityTimeoutEnabled = value;
    await (await SharedPreferences.getInstance()).setBool(_kInactivity, value);
    notifyListeners();
  }

  Future<void> setRecordOnForeground(bool value) async {
    _recordOnForegroundEnabled = value;
    await (await SharedPreferences.getInstance()).setBool(_kForeground, value);
    notifyListeners();
  }

  Future<void> setGpsPrecision(int value) async {
    _gpsPrecision = value == 6 ? 6 : 5;
    await (await SharedPreferences.getInstance()).setInt(_kPrecision, _gpsPrecision);
    notifyListeners();
  }
}
