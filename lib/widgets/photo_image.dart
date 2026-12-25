import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';

import '../models/gallery_models.dart';

class DGalleryMediaImage extends StatelessWidget {
  final GalleryMedia media;
  final bool isOriginal;
  final int thumbSize;
  final BoxFit fit;

  const DGalleryMediaImage({
    super.key,
    required this.media,
    this.isOriginal = false,
    this.thumbSize = 360,
    this.fit = BoxFit.cover,
  });

  @override
  Widget build(BuildContext context) {
    if (media.assetEntity != null) {
      return AssetEntityImage(
        media.assetEntity!,
        isOriginal: isOriginal && !media.isVideo,
        thumbnailSize: ThumbnailSize.square(isOriginal ? 1080 : thumbSize),
        fit: fit,
        errorBuilder: (_, _, _) => _BrokenThumb(isVideo: media.isVideo),
      );
    }

    if (media.localFilePath != null && media.localFilePath!.isNotEmpty) {
      if (media.isVideo) {
        return Container(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          alignment: Alignment.center,
          child: Icon(
            Icons.videocam_rounded,
            size: 32,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        );
      }
      return Image.file(
        File(media.localFilePath!),
        fit: fit,
        errorBuilder: (_, _, _) => _BrokenThumb(isVideo: media.isVideo),
      );
    }

    return _BrokenThumb(isVideo: media.isVideo);
  }
}

class _BrokenThumb extends StatelessWidget {
  final bool isVideo;
  const _BrokenThumb({this.isVideo = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        isVideo ? Icons.videocam_off_outlined : Icons.broken_image_outlined,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}
