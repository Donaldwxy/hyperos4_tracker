import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

/// HyperOS 4「生命感美学」：柔光玻璃卡片。
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool strong;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = 24,
    this.strong = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: strong
            ? const Color(0xCFFFFFFF)
            : const Color(0x9FFFFFFF),
        border: Border.all(color: const Color(0xDFFFFFFF), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x241F4A44),
            blurRadius: 26,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

const kMint = Color(0xFF1FA894);
const kMintSoft = Color(0xFF8FE6D5);
const kInk = Color(0xFF172A29);
const kInkSoft = Color(0xFF5C716F);

/// 内联开关，视觉对齐效果图。
class InlineSwitch extends StatelessWidget {
  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool> onChanged;

  const InlineSwitch({
    super.key,
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w650,
                        color: kInk)),
                const SizedBox(height: 3),
                Text(description,
                    style: const TextStyle(
                        fontSize: 11,
                        height: 1.45,
                        color: kInkSoft)),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: kMint,
            activeTrackColor: const Color(0x8055D8C4),
          ),
        ],
      ),
    );
  }
}
