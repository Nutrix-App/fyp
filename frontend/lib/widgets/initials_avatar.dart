import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// No real profile-photo asset exists by default, so every screen that
/// needs an avatar uses this consistent gradient-circle-with-initial
/// placeholder — unless [photoBytes] is supplied (local-only, in-memory
/// picked photo from Profile's camera icon), in which case that image is
/// shown instead.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({super.key, required this.name, this.size = 36, this.photoBytes});

  final String name;
  final double size;
  final Uint8List? photoBytes;

  @override
  Widget build(BuildContext context) {
    final bytes = photoBytes;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: bytes == null
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF4ADE9A), AppColors.primary],
              )
            : null,
        image: bytes != null
            ? DecorationImage(image: MemoryImage(bytes), fit: BoxFit.cover)
            : null,
      ),
      child: bytes != null
          ? null
          : Center(
              child: Text(
                name.isNotEmpty ? name[0].toUpperCase() : '?',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: size * 0.4,
                ),
              ),
            ),
    );
  }
}
