import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';

import '../models/gallery_models.dart';
import '../services/gallery_store.dart';

/// Circular avatar for a [PersonCluster] that zooms cleanly around their detected
/// face box when available, otherwise falls back to the cover thumbnail or initial.
class DGalleryFaceAvatar extends StatelessWidget {
  final GalleryStore store;
  final PersonCluster person;
  final double size;
  final GalleryMedia? fallbackMedia;

  const DGalleryFaceAvatar({
    super.key,
    required this.store,
    required this.person,
    this.size = 64,
    this.fallbackMedia,
  });

  GalleryMedia? _resolveCoverMedia() {
    if (person.coverAssetId != null) {
      for (final m in store.items) {
        if (m.assetId == person.coverAssetId) return m;
      }
    }
    if (person.coverFilePath != null) {
      for (final m in store.items) {
        if (m.localFilePath == person.coverFilePath) return m;
      }
    }
    return fallbackMedia;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final media = _resolveCoverMedia();

    Widget fallbackInitial() => Container(
          width: size,
          height: size,
          color: scheme.primaryContainer,
          alignment: Alignment.center,
          child: Text(
            person.name.trim().isNotEmpty ? person.name.trim()[0].toUpperCase() : '?',
            style: TextStyle(
              fontSize: size * 0.38,
              fontWeight: FontWeight.w700,
              color: scheme.onPrimaryContainer,
            ),
          ),
        );

    if (media == null) {
      return ClipOval(child: fallbackInitial());
    }

    Widget imageWidget;
    if (media.assetEntity != null) {
      final thumbPx = math.max(180, (size * 3.5).round());
      final safeFrame = media.isVideo ? (person.coverVideoFrameUs ?? 0).clamp(0, 2000000000) : 0;
      imageWidget = AssetEntityImage(
        media.assetEntity!,
        isOriginal: false,
        thumbnailSize: ThumbnailSize.square(thumbPx),
        thumbnailFormat: ThumbnailFormat.jpeg,
        fit: BoxFit.cover,
        frame: safeFrame,
        errorBuilder: (_, _, _) => fallbackInitial(),
      );
    } else if (media.localFilePath != null && media.localFilePath!.isNotEmpty && !media.isVideo) {
      imageWidget = Image.file(
        File(media.localFilePath!),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallbackInitial(),
      );
    } else {
      return ClipOval(child: fallbackInitial());
    }

    // If we have normalized face box coordinates, zoom & center around the face
    if (person.hasFaceCrop) {
      final cx = (person.coverX! + person.coverW! * 0.5).clamp(0.05, 0.95);
      final cy = (person.coverY! + person.coverH! * 0.5).clamp(0.05, 0.95);
      final boxSide = math.max(person.coverW!, person.coverH!).clamp(0.08, 1.0);
      final zoom = (1.0 / (boxSide * 1.45)).clamp(1.25, 4.5);
      // Alignment maps normalized 0..1 to -1..1
      final alignX = ((cx - 0.5) * 2.0).clamp(-1.0, 1.0);
      final alignY = ((cy - 0.5) * 2.0).clamp(-1.0, 1.0);

      return ClipOval(
        child: SizedBox(
          width: size,
          height: size,
          child: Transform.scale(
            scale: zoom,
            alignment: Alignment(alignX, alignY),
            child: imageWidget,
          ),
        ),
      );
    }

    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: imageWidget,
      ),
    );
  }
}
