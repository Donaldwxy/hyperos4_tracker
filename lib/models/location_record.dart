class LocationRecord {
  final int? id;
  final String timestamp; // 触发时刻（ISO 8601），不是定位完成时刻
  final double latitude;
  final double longitude;

  /// 连接中设备快照（JSON）。旧记录为空字符串。
  final String devicesJson;

  /// gps = 新定位；cached = 系统缓存位置；none = 完全没拿到位置
  final String locationSource;

  /// 定位本身的采样时刻；拿不到位置时为空。
  final String? positionTime;

  LocationRecord({
    this.id,
    required this.timestamp,
    required this.latitude,
    required this.longitude,
    this.devicesJson = '',
    this.locationSource = 'gps',
    this.positionTime,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'timestamp': timestamp,
        'latitude': latitude,
        'longitude': longitude,
        'devices_json': devicesJson,
        'location_source': locationSource,
        'position_time': positionTime,
      };

  factory LocationRecord.fromMap(Map<String, dynamic> map) => LocationRecord(
        id: map['id'] as int?,
        timestamp: map['timestamp'] as String,
        latitude: (map['latitude'] as num).toDouble(),
        longitude: (map['longitude'] as num).toDouble(),
        devicesJson: (map['devices_json'] as String?) ?? '',
        locationSource: (map['location_source'] as String?) ?? 'gps',
        positionTime: map['position_time'] as String?,
      );

  DateTime get dateTime => DateTime.parse(timestamp);

  bool get hasCoordinates =>
      locationSource != 'none' && (latitude != 0 || longitude != 0);

  @override
  String toString() =>
      'LocationRecord{id: $id, timestamp: $timestamp, latitude: $latitude, '
      'longitude: $longitude, source: $locationSource}';
}
