import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/device_archive.dart';
import '../models/location_record.dart';
import '../providers/location_provider.dart';
import '../services/app_runtime.dart';
import '../services/map_launcher.dart';
import '../widgets/glass_card.dart';

/// 按设备聚合全部历史记录。停留期间暂停自动退出。
class DeviceArchiveScreen extends StatefulWidget {
  const DeviceArchiveScreen({super.key});

  @override
  State<DeviceArchiveScreen> createState() => _DeviceArchiveScreenState();
}

class _DeviceArchiveScreenState extends State<DeviceArchiveScreen> {
  @override
  void initState() {
    super.initState();
    AppRuntime.archiveActive = true;
  }

  @override
  void dispose() {
    AppRuntime.archiveActive = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final location = context.watch<LocationProvider>();
    final entries = location.deviceArchive;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F5),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('设备档案',
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.w700, color: kInk)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('按设备查看最后出现的时间与地点',
                    style: TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600, color: kInk)),
                const SizedBox(height: 6),
                Text(
                  '「连接中」表示这台设备当时连着手机；「已断开」表示上一条记录还有它、这一条已经消失。'
                  '坐标记录的是手机当时的位置，不是设备自身的位置。',
                  style: const TextStyle(
                      fontSize: 11.5, height: 1.6, color: kInkSoft),
                ),
              ],
            ),
          ),
          if (entries.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: Center(
                child: Text('还没有设备记录，先记录一次位置吧',
                    style: TextStyle(color: kInkSoft, fontSize: 13)),
              ),
            )
          else
            ...List.generate(entries.length, (index) {
              return _entryCard(context, entries[index], location);
            }),
        ],
      ),
    );
  }

  Widget _entryCard(
    BuildContext context,
    DeviceArchiveEntry entry,
    LocationProvider location,
  ) {
    final lastConnected = entry.lastConnected;
    final lastDisconnected = entry.lastDisconnected;
    final statusColor = entry.isCurrentlyConnected ? kMint : const Color(0xFFC88A3A);

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => DeviceTimelineScreen(entry: entry),
            ),
          );
        },
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0x9FF4FFFB),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white),
              ),
              child: const Icon(Icons.bluetooth_connected,
                  size: 19, color: Color(0xFF1A7B6E)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.displayName,
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: kInk),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      _statusChip(
                          entry.isCurrentlyConnected ? '最后出现时仍连接' : '最后出现后已断开',
                          statusColor),
                      const SizedBox(width: 6),
                      Text('连接 ${entry.connectedCount} 次 · 断开 ${entry.disconnectedCount} 次',
                          style: const TextStyle(fontSize: 10.5, color: kInkSoft)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    lastConnected == null
                        ? '暂无连接记录'
                        : '最后连接 ${location.formatTime(lastConnected)}',
                    style: const TextStyle(fontSize: 11, color: kInkSoft),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (lastDisconnected != null)
                    Text('最后断开 ${location.formatTime(lastDisconnected)}',
                        style: const TextStyle(
                            fontSize: 11, color: Color(0xFFB27A32)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 18, color: kMint),
          ],
        ),
      ),
    );
  }

  Widget _statusChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(label,
          style: TextStyle(fontSize: 10, color: color)),
    );
  }
}

/// 单台设备的时间线：最新在前。
class DeviceTimelineScreen extends StatelessWidget {
  final DeviceArchiveEntry entry;

  const DeviceTimelineScreen({super.key, required this.entry});

  @override
  Widget build(BuildContext context) {
    final location = context.watch<LocationProvider>();
    // 从 provider 取最新对象，避免新记录写入后详情页停留在旧快照。
    final current = location.deviceArchive.firstWhere(
      (item) => item.id == entry.id,
      orElse: () => entry,
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F5),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(current.displayName,
            style: const TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: kInk),
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('最后一次使用',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: kInk)),
                const SizedBox(height: 6),
                Text(
                  current.lastConnected == null
                      ? '暂无'
                      : location.formatTime(current.lastConnected!),
                  style: const TextStyle(fontSize: 12, color: kInkSoft),
                ),
                const SizedBox(height: 4),
                Text(_coordText(current.lastConnected, location),
                    style: const TextStyle(fontSize: 11, color: kInkSoft)),
                if (current.lastDisconnected != null) ...[
                  const SizedBox(height: 12),
                  const Text('最后一次断开',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFB27A32))),
                  const SizedBox(height: 6),
                  Text(location.formatTime(current.lastDisconnected!),
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFFB27A32))),
                  const SizedBox(height: 4),
                  Text(_coordText(current.lastDisconnected, location),
                      style: const TextStyle(
                          fontSize: 11, color: Color(0xFFB27A32))),
                ],
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text('全部事件',
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: kInkSoft)),
          ),
          ...List.generate(current.events.length, (index) {
            return _eventCard(context, current.events[index], location);
          }),
        ],
      ),
    );
  }

  String _coordText(LocationRecord? record, LocationProvider location) {
    if (record == null) return '暂无坐标';
    if (!record.hasCoordinates) return '定位失败 · 已保存设备快照';
    return '纬度 ${record.latitude.toStringAsFixed(6)}，'
        '经度 ${record.longitude.toStringAsFixed(6)}'
        '${record.locationSource == 'cached' ? ' · 缓存位置' : ''}';
  }

  Widget _eventCard(
    BuildContext context,
    DeviceEvent event,
    LocationProvider location,
  ) {
    final connected = event.isConnected;
    final color = connected ? kMint : const Color(0xFFC88A3A);

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => openAmap(context, event.record),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: Icon(
                connected ? Icons.bluetooth_connected : Icons.link_off,
                size: 16,
                color: color,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(location.formatTime(event.record),
                      style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: kInk)),
                  const SizedBox(height: 4),
                  Text(connected ? '当时连接中' : '上一条连接，本条已断开',
                      style: TextStyle(fontSize: 11, color: color)),
                  const SizedBox(height: 4),
                  Text(_coordText(event.record, location),
                      style: const TextStyle(fontSize: 11, color: kInkSoft),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            if (event.record.hasCoordinates)
              const Icon(Icons.chevron_right, size: 18, color: kMint),
          ],
        ),
      ),
    );
  }
}
