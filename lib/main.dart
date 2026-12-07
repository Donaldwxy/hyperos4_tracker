import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'database_helper.dart';
import 'providers/bluetooth_provider.dart';
import 'providers/location_provider.dart';
import 'providers/settings_provider.dart';
import 'screens/bluetooth_screen.dart';
import 'screens/home_screen.dart';
import 'widgets/glass_card.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  await DatabaseHelper.instance.database;

  final settings = SettingsProvider();
  await settings.load();
  final location = LocationProvider();
  await location.load();
  final bluetooth = BluetoothProvider();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: location),
        ChangeNotifierProvider.value(value: bluetooth),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    return MaterialApp(
      title: 'HyperOS4 Tracker',
      debugShowCheckedModeBanner: false,
      locale: settings.locale,
      supportedLocales: const [Locale('zh'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: kMint),
        scaffoldBackgroundColor: const Color(0xFFF4F7F5),
      ),
      home: const AppShell(),
    );
  }
}

/// 应用外壳：持有生命周期监听、10 秒自动退出、两个页面与底部 Dock。
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => AppShellState();
}

class AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _page = 0;
  Timer? _exitTimer;
  bool _armed = false;
  bool _didInitialRecord = false;
  DateTime _lastRecordAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final settings = context.read<SettingsProvider>();
      if (settings.inactivityTimeoutEnabled) _armTimer();
    // 冷启动首次定位：自动化从“未运行”拉起时也必须记一条。
    // 用时间戳去重，避免冷启动时 postFrameCallback 与 resumed 各记一条。
    final now = DateTime.now();
    if (settings.recordOnForegroundEnabled &&
        !_didInitialRecord &&
        now.difference(_lastRecordAt) > const Duration(seconds: 2)) {
      _didInitialRecord = true;
      _lastRecordAt = now;
      context.read<LocationProvider>().record(showErrors: false);
    }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    final settings = context.read<SettingsProvider>();
    if (settings.inactivityTimeoutEnabled) _armTimer();
    // 从后台回前台（包括自动化再次拉起）：补记一条，2 秒内去重。
    if (settings.recordOnForegroundEnabled) {
      final now = DateTime.now();
      if (now.difference(_lastRecordAt) > const Duration(seconds: 2)) {
        _lastRecordAt = now;
        context.read<LocationProvider>().record(showErrors: false);
      }
    }
  }

  void _armTimer() {
    _exitTimer?.cancel();
    _armed = true;
    _exitTimer = Timer(const Duration(seconds: 10), () {
      if (mounted) exit(0);
    });
  }

  void _onInteraction([_]) {
    if (_armed) _armTimer();
  }

  void _toggleTimer(bool enabled) {
    if (enabled) {
      _armTimer();
    } else {
      _exitTimer?.cancel();
      _armed = false;
    }
  }

  @override
  void dispose() {
    _exitTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _setPage(int index) {
    setState(() => _page = index);
    if (index == 1) context.read<BluetoothProvider>().load();
  }

  @override
  Widget build(BuildContext context) {
    final mainland = context.watch<SettingsProvider>().isMainlandChina;
    final location = context.watch<LocationProvider>();

    return Listener(
      onPointerDown: _onInteraction,
      child: Scaffold(
        body: Stack(
          children: [
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFF7FAF8), Color(0xFFE8EEF4)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
            SafeArea(
              child: IndexedStack(
                index: _page,
                children: const [HomeScreen(), BluetoothScreen()],
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: _Dock(
                page: _page,
                mainland: mainland,
                loading: location.isLoading,
                onRecord: () => location.record(),
                onTogglePage: () => _setPage(_page == 0 ? 1 : 0),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Dock extends StatelessWidget {
  final int page;
  final bool mainland;
  final bool loading;
  final VoidCallback onRecord;
  final VoidCallback onTogglePage;

  const _Dock({
    required this.page,
    required this.mainland,
    required this.loading,
    required this.onRecord,
    required this.onTogglePage,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 66,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: const Color(0xB8FFFFFF),
        border: Border.all(color: const Color(0xE6FFFFFF)),
        boxShadow: const [
          BoxShadow(
              color: Color(0x291E4642), blurRadius: 28, offset: Offset(0, 10))
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _roundButton(
            icon: page == 0 ? Icons.bluetooth : Icons.location_on,
            dark: true,
            tooltip: page == 0 ? '蓝牙设备' : '位置记录',
            onPressed: onTogglePage,
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(mainland ? '时区: CST' : 'Timezone: CST',
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w650,
                      color: Color(0xFF35544F))),
              const Text('Powered By Donald.Wei',
                  style: TextStyle(
                      fontSize: 10, color: Color(0xFF879A96))),
            ],
          ),
          _roundButton(
            icon: loading ? Icons.hourglass_top : Icons.my_location,
            dark: false,
            tooltip: mainland ? '记录当前位置' : 'Record location',
            onPressed: onRecord,
          ),
        ],
      ),
    );
  }

  Widget _roundButton({
    required IconData icon,
    required bool dark,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      width: 46,
      height: 46,
      child: Material(
        color: dark ? const Color(0xFF354745) : kMintSoft,
        shape: const CircleBorder(),
        child: IconButton(
          icon: Icon(icon, color: dark ? const Color(0xFFEAF6F2) : kInk),
          tooltip: tooltip,
          onPressed: onPressed,
        ),
      ),
    );
  }
}
