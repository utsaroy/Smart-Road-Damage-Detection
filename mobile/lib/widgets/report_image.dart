import 'dart:io';
import 'package:flutter/material.dart';
import '../core/theme.dart';

/// Reusable image display widget that seamlessly handles:
/// 1. Cloud URLs from Supabase Storage (`https://...`)
/// 2. Local device files (`/data/user/...` or storage paths)
/// 3. Offline/missing file fallbacks with graceful placeholder states
class ReportImage extends StatelessWidget {
  final String? imagePath;
  final BoxFit fit;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;

  const ReportImage({
    super.key,
    required this.imagePath,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    Widget content;

    if (imagePath == null || imagePath!.isEmpty) {
      content = _buildPlaceholder();
    } else if (imagePath!.startsWith('http://') || imagePath!.startsWith('https://')) {
      content = Image.network(
        imagePath!,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (context, error, stackTrace) =>
            _buildPlaceholder(icon: Icons.broken_image_outlined),
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Container(
            width: width,
            height: height,
            color: AppTheme.cardBackground,
            child: const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppTheme.accentCyan,
                ),
              ),
            ),
          );
        },
      );
    } else {
      final file = File(imagePath!);
      content = Image.file(
        file,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (context, error, stackTrace) =>
            _buildPlaceholder(icon: Icons.image_not_supported_outlined),
      );
    }

    if (borderRadius != null) {
      return ClipRRect(
        borderRadius: borderRadius!,
        child: content,
      );
    }

    return content;
  }

  Widget _buildPlaceholder({IconData icon = Icons.image_outlined}) {
    return Container(
      width: width,
      height: height,
      color: AppTheme.chipBackground,
      child: Center(
        child: Icon(
          icon,
          size: 22,
          color: AppTheme.textMuted,
        ),
      ),
    );
  }
}
