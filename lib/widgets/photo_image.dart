import 'dart:io';

import 'package:material_ui/material_ui.dart';

Color parseHexColor(String hex, [Color fallback = const Color(0xFF7A8599)]) {
  final clean = hex.replaceAll('#', '').trim();
  if (clean.length == 6) {
    final val = int.tryParse('FF$clean', radix: 16);
    if (val != null) return Color(val);
  }
  return fallback;
}

class DGalleryImage extends StatelessWidget {
  final String path;
  final bool isLocalFile;
  final BoxFit fit;

  const DGalleryImage({
    super.key,
    required this.path,
    this.isLocalFile = false,
    this.fit = BoxFit.cover,
  });

  @override
  Widget build(BuildContext context) {
    if (isLocalFile) {
      return Image.file(
        File(path),
        fit: fit,
        errorBuilder: (_, _, _) => const _BrokenThumb(),
      );
    }
    return Image.asset(
      path,
      fit: fit,
      errorBuilder: (_, _, _) => const _BrokenThumb(),
    );
  }
}

class _BrokenThumb extends StatelessWidget {
  const _BrokenThumb();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        Icons.broken_image_outlined,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}
