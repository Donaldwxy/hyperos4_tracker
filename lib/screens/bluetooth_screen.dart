import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/bluetooth_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/glass_card.dart';

/// 蓝牙设备页：已配对/已连接设备列表，与位置记录解耦。
class BluetoothScreen extends StatelessWidget {
  const BluetoothScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bt = context.watch<BluetoothProvider>();
    final mainland = context.watch<SettingsProvider>().isMainlandChina;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(mainland ? '蓝牙设备' : 'Bluetooth devices',
            style: const TextStyle(
                fontSize: 24, fontWeight: FontWeight.w720, color: kInk)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, size: 20, color: Color(0xFF245A54)),
            tooltip: mainland ? '重新读取' : 'Refresh',
            onPressed: bt.isLoading ? null : bt.load,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
        children: [
          GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [kMintSoft, Color(0xFFC9F6EC)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: const Icon(Icons.bluetooth,
                      color: Color(0xFF1A7B6E), size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mainland ? '已连接 ${bt.connectedCount} 台' :
                            '${bt.connectedCount} connected',
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w650,
                            color: kInk),
                      ),
                      const SizedBox(height: 3),
                      Text(bt.status,
                          style: const TextStyle(fontSize: 11, color: kInkSoft)),
                    ],
                  ),
                ),
                if (bt.isLoading)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.5, color: kMint),
                  ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Text(
              mainland ? '设备列表' : 'Devices',
              style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w650,
                  color: kInkSoft),
            ),
          ),

          if (bt.devices.isEmpty && !bt.isLoading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: Text(
                  mainland ? '没有已配对或已连接的设备' : 'No paired or connected devices',
                  style: const TextStyle(fontSize: 13, color: kInkSoft),
                ),
              ),
            ),

          ...List.generate(bt.devices.length, (index) {
            final d = bt.devices[index];
            final connected = d.connectedToApp || d.systemConnected;
            return GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: connected
                          ? const Color(0xFFC9F6EC)
                          : const Color(0xE8F2F0),
                    ),
                    child: Icon(Icons.bluetooth_rounded,
                        size: 18,
                        color: connected ? const Color(0xFF1A7B6E) : kInkSoft),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(d.displayName,
                            style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w650,
                                color: kInk),
                            overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 3),
                        Text(d.id,
                            style: const TextStyle(fontSize: 11, color: kInkSoft),
                            overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: connected
                          ? const Color(0xFFD9F6EE)
                          : const Color(0xE8F2F0),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      d.connectedToApp
                          ? (mainland ? '本应用' : 'This app')
                          : d.systemConnected
                              ? (mainland ? '系统' : 'System')
                              : (mainland ? '已配对' : 'Paired'),
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: connected
                              ? const Color(0xFF1A7B6E)
                              : kInkSoft),
                    ),
                  ),
                ],
              ),
            );
          }),

          const SizedBox(height: 8),
          GlassCard(
            padding: const EdgeInsets.all(14),
            child: Text(
              mainland
                  ? '说明：这里只读取系统已配对/已连接的蓝牙设备，不扫描周围设备，也不会自动连接。蓝牙断连由小米自动化任务检测，本 App 只负责在被拉起时记录位置。'
                  : 'Note: shows devices already paired/connected to the system. No scanning, no auto-connect. Bluetooth disconnect is detected by HyperOS automation; this app only records the location when launched.',
              style: const TextStyle(
                  fontSize: 11.5, height: 1.6, color: kInkSoft),
            ),
          ),
        ],
      ),
    );
  }
}
