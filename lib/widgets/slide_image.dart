import 'dart:io';

import 'package:flutter/material.dart';

/// Shows a slide image from disk, or a placeholder if the file is missing
/// (e.g. a slide imported from a QR code carries info only).
class SlideImage extends StatelessWidget {
  const SlideImage(
    this.path, {
    super.key,
    this.fit = BoxFit.cover,
    this.height,
    this.width,
    this.cacheWidth,
  });

  final String path;
  final BoxFit fit;
  final double? height;
  final double? width;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    if (path.isEmpty || !File(path).existsSync()) {
      return Container(
        height: height,
        width: width,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Center(child: Icon(Icons.biotech_outlined, size: 32)),
      );
    }
    return Image.file(
      File(path),
      fit: fit,
      height: height,
      width: width,
      cacheWidth: cacheWidth,
    );
  }
}
