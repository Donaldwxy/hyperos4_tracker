import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/location_record.dart';
import '../providers/location_provider.dart';
import '../providers/settings_provider.dart';
import '../services/device_snapshot.dart';
import '../widgets/glass_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final location = context.watch<LocationProvider>();
    final mainland = settings.isMainlandChina;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(mainland ? '断连记录' : 'Disconnect log',
            style: const TextStyle(
                fontSize: 24, fontWeight: FontWeight.w700, color: kInk)),
        actions: [
          _icon(Icons.my_location, '记录', () => location.record()),
          _icon(Icons.calendar_today, '按日期', () => _pickDate(context)),
          _icon(mainland ? Icons.public_off : Icons.public,
              mainland ? '切换到海外' : '切换到国内', () {
            settings.setMainlandChina(!mainland);
          }),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
        children: [
          GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                InlineSwitch(
                  title: mainland ? '10秒无操作自动退出' : 'Auto-exit after 10s',
                  description: mainland
                      ? '记录完成后开始计时，无交互则自动关闭'
                      : 'Close the app 10s after recording',
                  value: settings.inactivityTimeoutEnabled,
                  onChanged: settings.setInactivityTimeout,
                ),
                InlineSwitch(
                  title: mainland ? '切换前台自动记录' : 'Record on foreground',
                  description: mainland
                      ? '开启后，每次切回前台（含自动化拉起）自动记录'
                      : 'Record on each app resume',
                  value: settings.recordOnForegroundEnabled,
                  onChanged: settings.setRecordOnForeground,
                ),
              ],
            ),
          ),

          if (location.status.startsWith('Error'))
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF1DE),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      size: 18, color: Color(0xFF9A6428)),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(location.status,
                        style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF9A6428))),
                  ),
                ],
              ),
            ),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(mainland ? '最近记录' : 'Recent records',
                  style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: kInkSoft)),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xA6FFFFFF),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: Colors.white),
                ),
                child: Text('${location.records.length}',
                    style: const TextStyle(
                        fontSize: 11, color: Color(0xFF3D8B80))),
              ),
            ],
          ),
          const SizedBox(height: 8),

          if (location.records.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 60),
              child: Center(
                child: Text(
                  mainland ? '暂无记录' : 'No records yet',
                  style: const TextStyle(color: kInkSoft, fontSize: 13),
                ),
              ),
            ),
          ...List.generate(location.records.length, (index) {
            final record = location.records[index];
            final previous = index + 1 < location.records.length
                ? location.records[index + 1]
                : null;
            return _recordCard(
                context, record, previous, index + 1, mainland,
                settings.gpsPrecision, location);
          }),
        ],
      ),
    );
  }

  Widget _icon(IconData icon, String tooltip, VoidCallback onPressed) {
    return IconButton(
      icon: Icon(icon, size: 20, color: const Color(0xFF245A54)),
      tooltip: tooltip,
      onPressed: onPressed,
    );
  }

  Widget _recordCard(
    BuildContext context,
    LocationRecord record,
    LocationRecord? previous,
    int index,
    bool mainland,
    int precision,
    LocationProvider location,
  ) {
    final snapshot = DeviceSnapshot.fromJson(record.devicesJson);
    final previousSnapshot = previous == null
        ? const DeviceSnapshot(devices: [])
        : DeviceSnapshot.fromJson(previous.devicesJson);
    final currentIds = snapshot.devices.map((d) => d.id).toSet();
    final disappeared = previousSnapshot.devices
        .where((d) => !currentIds.contains(d.id))
        .toList();

    final coordText = record.hasCoordinates
        ? '${mainland ? '纬度' : 'Lat'}: ${record.latitude.toStringAsFixed(precision)}, '
            '${mainland ? '经度' : 'Lon'}: ${record.longitude.toStringAsFixed(precision)}'
            '${record.locationSource == 'cached' ? (mainland ? ' · 缓存位置' : ' · cached') : ''}'
        : (mainland ? '定位失败 · 已保存连接设备快照' : 'No fix · device snapshot saved');

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: GestureDetector(
        onTap: () => record.hasCoordinates
            ? _openMap(context, record, mainland)
            : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [kMintSoft, Color(0xFFC9F6EC)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Center(
                child: Text('$index',
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1A7B6E))),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(location.formatTime(record, mainland),
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: kInk)),
                  const SizedBox(height: 3),
                  Text(coordText,
                      style: const TextStyle(fontSize: 11, color: kInkSoft),
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final d in snapshot.devices)
                        _chip(d.displayName, Icons.bluetooth_connected,
                            mainland ? '当时连接中' : 'connected then', kMint),
                      for (final d in disappeared)
                        _chip('${d.displayName} · 已断开', Icons.link_off,
                            mainland ? '上一条连接，本条已断开' : 'connected in previous record',
                            const Color(0xFFC88A3A)),
                      if (snapshot.isEmpty && disappeared.isEmpty)
                        _chip(mainland ? '当时无设备连接' : 'no connected device',
                            Icons.bluetooth_disabled, '', kMintSoft),
                    ],
                  ),
                ],
              ),
            ),
            if (record.hasCoordinates)
              const Icon(Icons.chevron_right, size: 18, color: kMint),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, IconData icon, String tooltip, Color color) {
    return Tooltip(
      message: tooltip,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
            Text(label,
                style: TextStyle(fontSize: 10.5, color: color),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate(BuildContext context) async {
    final location = context.read<LocationProvider>();
    final picked = await showDatePicker(
      context: context,
      initialDate: location.selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    location.selectDate(picked);
  }

  Future<void> _openMap(
      BuildContext context, LocationRecord record, bool mainland) async {
    final lat = record.latitude;
    final lon = record.longitude;
    final uri = mainland
        ? Uri.parse('androidamap://marker?sourceApplication=hyperos4_tracker'
            '&lat=$lat&lon=$lon&name=${Uri.encodeComponent('断连位置')}&dev=1')
        : Uri.parse(
            'https://www.google.com/maps/search/?api=1&query=$lat,$lon');
    final fallback = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$lat,$lon');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      await launchUrl(fallback, mode: LaunchMode.externalApplication);
    }
  }
}
