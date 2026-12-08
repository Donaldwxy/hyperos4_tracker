import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/location_record.dart';

/// 只用高德：Web URI 支持 coordinate=wgs84，由高德把 GPS 原始坐标纠偏到 GCJ-02。
/// callnative=1 会尝试调起高德 App；未安装时留在高德网页，绝不回退 Google Maps。
Future<void> openAmap(BuildContext context, LocationRecord record) async {
  if (!record.hasCoordinates) return;
  final uri = Uri.parse(
    'https://uri.amap.com/marker'
    '?position=${record.longitude},${record.latitude}'
    '&name=${Uri.encodeComponent('断连位置')}'
    '&src=hyperos4_tracker'
    '&coordinate=wgs84'
    '&callnative=1',
  );
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('无法打开高德地图，请检查浏览器或高德地图是否安装')),
    );
  }
}
