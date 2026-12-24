import 'package:flutter/material.dart';

/// Pastille d'identité de Lou.
class LouAvatar extends StatelessWidget {
  final Color accent;
  final double size;
  const LouAvatar({super.key, required this.accent, this.size = 36});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [accent, Color.lerp(accent, const Color(0xFF0F172A), 0.45)!],
        ),
      ),
      child: Icon(Icons.auto_awesome_rounded, color: Colors.white, size: size * 0.52),
    );
  }
}
