import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/location_record.dart';
import '../providers/location_provider.dart';
import '../providers/settings_provider.dart';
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
        title: Text(mainland ? '位置记录' : 'Location History',
            style: const TextStyle(
                fontSize: 24, fontWeight: FontWeight.w720, color: kInk)),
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
                      ? '开启后，应用启动10秒内无任何交互将自动关闭'
                      : 'Close the app after 10s of inactivity',
                  value: settings.inactivityTimeoutEnabled,
                  onChanged: settings.setInactivityTimeout,
                ),
                InlineSwitch(
                  title: mainland ? '切换前台自动记录' : 'Record on foreground',
                  description: mainland
                      ? '开启后，每次切回前台（含自动化拉起）自动记录位置'
                      : 'Record the current location each time the app resumes',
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
                      fontWeight: FontWeight.w650,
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
            return _recordCard(context, record, index + 1, mainland,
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

  Widget _recordCard(BuildContext context, LocationRecord record, int index,
      bool mainland, int precision, LocationProvider location) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: GestureDetector(
        onTap: () => _openMap(context, record, location, mainland),
        child: Row(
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
                          fontWeight: FontWeight.w650,
                          color: kInk)),
                  const SizedBox(height: 3),
                  Text(
                    '${mainland ? '纬度' : 'Lat'}: ${record.latitude.toStringAsFixed(precision)}, '
                    '${mainland ? '经度' : 'Lon'}: ${record.longitude.toStringAsFixed(precision)}',
                    style: const TextStyle(fontSize: 11, color: kInkSoft),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 18, color: kMint),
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

  Future<void> _openMap(BuildContext context, LocationRecord record,
      LocationProvider location, bool mainland) async {
    // 地图跳转实现在 main.dart 的 UrlHelper 中，这里用 Uri 直接处理。
    final lat = record.latitude;
    final lon = record.longitude;
    final uri = mainland
        ? Uri.parse('androidamap://marker?sourceApplication=hyperos4_tracker'
            '&lat=$lat&lon=$lon&name=${Uri.encodeComponent('断连位置')}&dev=1')
        : Uri.parse(
            'https://www.google.com/maps/search/?api=1&query=$lat,$lon');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      await launchUrl(fallback, mode: LaunchMode.externalApplication);
    }
  }
}
