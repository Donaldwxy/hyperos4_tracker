class LocationRecord {
  final int? id;
  final String timestamp; // ISO 8601，显示时再格式化为中文
  final double latitude;
  final double longitude;

  LocationRecord({
    this.id,
    required this.timestamp,
    required this.latitude,
    required this.longitude,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'timestamp': timestamp,
        'latitude': latitude,
        'longitude': longitude,
      };

  factory LocationRecord.fromMap(Map<String, dynamic> map) => LocationRecord(
        id: map['id'] as int?,
        timestamp: map['timestamp'] as String,
        latitude: (map['latitude'] as num).toDouble(),
        longitude: (map['longitude'] as num).toDouble(),
      );

  DateTime get dateTime => DateTime.parse(timestamp);

  @override
  String toString() =>
      'LocationRecord{id: $id, timestamp: $timestamp, latitude: $latitude, longitude: $longitude}';
}
