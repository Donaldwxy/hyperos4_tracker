import 'package:flutter/material.dart';

import '../services/app_runtime.dart';
import '../services/device_snapshot.dart';
import '../widgets/glass_card.dart';

/// 蓝牙诊断页：把 Android 实际暴露的每一层蓝牙信息原样展示。
/// 仅用于真机排查「耳机/手表看不到」的根因，不参与断连记录逻辑。
class BluetoothDiagnosticsScreen extends StatefulWidget {
  const BluetoothDiagnosticsScreen({super.key});

  @override
  State<BluetoothDiagnosticsScreen> createState() =>
      _BluetoothDiagnosticsScreenState();
}

class _BluetoothDiagnosticsScreenState
    extends State<BluetoothDiagnosticsScreen> {
  Map<String, String>? _info;
  List<String>? _scanResult;
  bool _scanning = false;

  static const _order = [
    'device',
    'sdk',
    'connectPermission',
    'scanPermission',
    'adapter',
    'connectedProfiles',
    'legacyConnectedProfiles',
    'reflectConnectedDevices',
    'bondedDevices',
  ];

  static const _labels = {
    'device': '设备型号',
    'sdk': 'Android API 级别',
    'connectPermission': 'BLUETOOTH_CONNECT 权限',
    'scanPermission': 'BLUETOOTH_SCAN 权限',
    'adapter': '蓝牙适配器',
    'connectedProfiles': '各 Profile 当前连接（标准 API）',
    'legacyConnectedProfiles': '各 Profile 当前连接（旧 API 兜底）',
    'reflectConnectedDevices': '隐藏 API 判定为连接中的设备',
    'bondedDevices': '已配对设备 + 连接状态',
    'error': '读取失败',
  };

  @override
  void initState() {
    super.initState();
    AppRuntime.diagnosticsActive = true;
    _load();
  }

  @override
  void dispose() {
    AppRuntime.diagnosticsActive = false;
    super.dispose();
  }

  Future<void> _load() async {
    final info = await DeviceSnapshot.diagnose();
    if (!mounted) return;
    setState(() => _info = info);
  }

  Future<void> _scan() async {
    setState(() => _scanning = true);
    final result = await DeviceSnapshot.scanNearby();
    if (!mounted) return;
    setState(() {
      _scanResult = result;
      _scanning = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F5),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('蓝牙诊断',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: kInk)),
      ),
      body: info == null
          ? const Center(child: CircularProgressIndicator())
          : _buildContent(info),
    );
  }

  Widget _buildContent(Map<String, String> info) {
    final keys = <String>[
      for (final key in _order)
        if (info.containsKey(key)) key,
      for (final entry in info.entries)
        if (!_order.contains(entry.key)) entry.key,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
      children: [
        GlassCard(
          padding: const EdgeInsets.all(14),
          child: const Text(
            '这里的数值是 Android 系统实际返回的内容。HyperOS 上标准 API 可能显示“不支持”，请继续看旧 API 兜底和隐藏 API 两段；把整页截图发我即可判断根因。',
            style: TextStyle(fontSize: 12, color: kInkSoft, height: 1.6),
          ),
        ),
        const SizedBox(height: 12),
        for (final key in keys) ...[
          _section(_labels[key] ?? key, info[key] ?? ''),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 4),
        GlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                onPressed: _scanning ? null : _scan,
                icon: _scanning
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.radar, size: 18),
                label: Text(_scanning ? '扫描中（约 6 秒）…' : '扫描附近蓝牙设备'),
              ),
              const SizedBox(height: 8),
              const Text(
                '蓝牙强度类 App 用的就是这一层：扫附近正在广播的设备。它能证明"设备存在"，但不能证明"手机此刻连着它"。',
                style: TextStyle(fontSize: 11.5, color: kInkSoft, height: 1.6),
              ),
              if (_scanResult != null) ...[
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 10),
                for (final line in _scanResult!) _scanLine(line),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _section(String title, String value) {
    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w700, color: kInk)),
          const SizedBox(height: 7),
          SelectableText(
            value.isEmpty ? '（空）' : value,
            style: const TextStyle(
              fontSize: 11.5,
              color: kInkSoft,
              fontFamily: 'monospace',
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }

  Widget _scanLine(String line) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SelectableText(
        line,
        style: const TextStyle(
          fontSize: 11.5,
          color: kInkSoft,
          fontFamily: 'monospace',
        ),
      ),
    );
  }
}
