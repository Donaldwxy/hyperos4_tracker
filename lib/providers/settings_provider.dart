import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 效果图里的两个开关 + 精度 + 地区。默认值与效果图一致。
class SettingsProvider with ChangeNotifier {
  static const _kInactivity = 'inactivityTimeoutEnabled';
  static const _kForeground = 'recordOnForegroundEnabled';
  static const _kPrecision = 'gpsPrecision';
  static const _kMainland = 'isMainlandChina';

  bool _inactivityTimeoutEnabled = false; // 效果图：关闭
  bool _recordOnForegroundEnabled = true; // 效果图：开启（自动化触发的关键）
  int _gpsPrecision = 6; // 效果图：6 位小数
  bool _isMainlandChina = true;

  bool get inactivityTimeoutEnabled => _inactivityTimeoutEnabled;
  bool get recordOnForegroundEnabled => _recordOnForegroundEnabled;
  int get gpsPrecision => _gpsPrecision;
  bool get isMainlandChina => _isMainlandChina;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _inactivityTimeoutEnabled = prefs.getBool(_kInactivity) ?? false;
    _recordOnForegroundEnabled = prefs.getBool(_kForeground) ?? true;
    _gpsPrecision = prefs.getInt(_kPrecision) ?? 6;
    _isMainlandChina = prefs.getBool(_kMainland) ?? true;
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

  Future<void> setMainlandChina(bool value) async {
    _isMainlandChina = value;
    await (await SharedPreferences.getInstance()).setBool(_kMainland, value);
    notifyListeners();
  }

  Locale get locale => _isMainlandChina ? const Locale('zh') : const Locale('en');
}
