import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'database_helper.dart';
import 'providers/location_provider.dart';
import 'providers/settings_provider.dart';
import 'screens/home_screen.dart';
import 'services/app_runtime.dart';
import 'widgets/glass_card.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  await DatabaseHelper.instance.database;

  final settings = SettingsProvider();
  await settings.load();
  final location = LocationProvider();
  await location.load();

  // 首次手动打开时申请一次权限；自动化路径不会弹框。
  location.requestPermissionsOnce();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: location),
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
      supportedLocales: const [Locale('zh')],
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

/// 应用外壳：生命周期触发记录；退出计时器只在记录完成后启动。
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => AppShellState();
}

class AppShellState extends State<AppShell> with WidgetsBindingObserver {
  Timer? _exitTimer;
  DateTime _lastTriggerAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _triggerRecord());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) _triggerRecord();
  }

  void _triggerRecord() {
    final settings = context.read<SettingsProvider>();
    // 「切换前台自动记录」是总开关；关掉后冷启动与切前台都不再自动记录，
    // 底部手动记录按钮仍可使用。
    if (!settings.recordOnForegroundEnabled) return;

    final now = DateTime.now();
    // 2 秒去重：避免冷启动时 postFrameCallback 与 resumed 各记一次。
    if (now.difference(_lastTriggerAt) < const Duration(seconds: 2)) return;
    _lastTriggerAt = now;

    final pending = context.read<LocationProvider>().record(showErrors: false);
    pending.whenComplete(() {
      if (!mounted) return;
      if (settings.inactivityTimeoutEnabled) _armTimer();
    });
  }

  void _armTimer() {
    _exitTimer?.cancel();
    // 诊断页停留期间不自动退出，否则用户还没看完就被杀进程。
    if (AppRuntime.diagnosticsActive) return;
    _exitTimer = Timer(const Duration(seconds: 10), () {
      if (mounted && !AppRuntime.diagnosticsActive) exit(0);
    });
  }

  void _onInteraction([_]) {
    if (_exitTimer != null && context.read<SettingsProvider>().inactivityTimeoutEnabled) {
      _armTimer();
    }
  }

  @override
  void dispose() {
    _exitTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
            const SafeArea(child: HomeScreen()),
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: _Dock(
                loading: location.isLoading,
                onRecord: () => location.record(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Dock extends StatelessWidget {
  final bool loading;
  final VoidCallback onRecord;

  const _Dock({
    required this.loading,
    required this.onRecord,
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
          const SizedBox(width: 46),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('时区: CST',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF35544F))),
              const Text('Powered By Donald.Wei',
                  style: TextStyle(fontSize: 10, color: Color(0xFF879A96))),
            ],
          ),
          SizedBox(
            width: 46,
            height: 46,
            child: Material(
              color: kMintSoft,
              shape: const CircleBorder(),
              child: IconButton(
                icon: Icon(loading ? Icons.hourglass_top : Icons.my_location,
                    color: kInk),
                tooltip: '记录当前位置',
                onPressed: onRecord,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
