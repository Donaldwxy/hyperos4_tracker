import 'location_record.dart';
import '../services/device_snapshot.dart';

/// 一台设备在单条记录里的状态。
enum DeviceEventKind { connected, disconnected }

/// 设备档案中的一条事件。记录的是「触发时刻手机所在的位置」。
class DeviceEvent {
  final LocationRecord record;
  final DeviceEventKind kind;

  const DeviceEvent({required this.record, required this.kind});

  bool get isConnected => kind == DeviceEventKind.connected;
}

/// 按设备聚合后的档案。
///
/// 每条事件都指向一条真实记录：
/// - connected：这条记录的快照里能看到这台设备；
/// - disconnected：上一条（更早）记录里有它，这条里消失了。
///
/// 注意「已断开」是对比推断出来的，不是系统直接报告的断连设备。
class DeviceArchiveEntry {
  final String id;
  String name;
  final List<DeviceEvent> events;

  DeviceArchiveEntry({
    required this.id,
    required this.name,
    List<DeviceEvent>? events,
  }) : events = events ?? <DeviceEvent>[];

  String get displayName => name.isNotEmpty ? name : id;

  int get connectedCount =>
      events.where((e) => e.kind == DeviceEventKind.connected).length;

  int get disconnectedCount =>
      events.where((e) => e.kind == DeviceEventKind.disconnected).length;

  /// 最新一条事件是 connected，说明这台设备最后一次出现时还连着手机。
  bool get isCurrentlyConnected =>
      events.isNotEmpty && events.first.kind == DeviceEventKind.connected;

  LocationRecord? get lastConnected {
    for (final e in events) {
      if (e.isConnected) return e.record;
    }
    return null;
  }

  LocationRecord? get lastDisconnected {
    for (final e in events) {
      if (!e.isConnected) return e.record;
    }
    return null;
  }
}

/// 把全部历史记录（时间倒序）聚合成设备档案。
///
/// 记录按 timestamp DESC 排列；下标 i 的「更早一条」是 i + 1。
/// 这与首页卡片里「上一条连接，本条已断开」的判定保持一致，
/// 但基于全部记录，不受「最近 100 条」或日期筛选影响。
List<DeviceArchiveEntry> buildDeviceArchive(List<LocationRecord> recordsDesc) {
  final entries = <String, DeviceArchiveEntry>{};

  DeviceArchiveEntry entryFor(String id, String name) {
    var entry = entries[id];
    if (entry == null) {
      entry = DeviceArchiveEntry(
        id: id,
        name: name.isNotEmpty ? name : id,
      );
      entries[id] = entry;
    } else if ((entry.name == entry.id || entry.name.isEmpty) && name.isNotEmpty) {
      // 较新的快照没带名字时，用较旧那条里的名字补上。
      entry.name = name;
    }
    return entry;
  }

  for (var i = 0; i < recordsDesc.length; i++) {
    final current = recordsDesc[i];
    final currentSnapshot = DeviceSnapshot.fromJson(current.devicesJson);
    final currentIds = currentSnapshot.devices.map((d) => d.id).toSet();

    for (final device in currentSnapshot.devices) {
      entryFor(device.id, device.name).events.add(
            DeviceEvent(record: current, kind: DeviceEventKind.connected),
          );
    }

    if (i + 1 < recordsDesc.length) {
      final olderSnapshot =
          DeviceSnapshot.fromJson(recordsDesc[i + 1].devicesJson);
      for (final device in olderSnapshot.devices) {
        if (!currentIds.contains(device.id)) {
          entryFor(device.id, device.name).events.add(
                DeviceEvent(record: current, kind: DeviceEventKind.disconnected),
              );
        }
      }
    }
  }

  final result = entries.values.toList();
  result.sort((a, b) {
    final aTime = a.events.isEmpty
        ? DateTime.fromMillisecondsSinceEpoch(0)
        : a.events.first.record.dateTime;
    final bTime = b.events.isEmpty
        ? DateTime.fromMillisecondsSinceEpoch(0)
        : b.events.first.record.dateTime;
    return bTime.compareTo(aTime);
  });
  return result;
}
