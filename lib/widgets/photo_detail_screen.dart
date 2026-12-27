import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/gallery_models.dart';
import '../models/studio_models.dart';
import '../screens/photo_editor_screen.dart';
import '../screens/video_editor_screen.dart';
import '../services/gallery_store.dart';
import '../services/smart_category_service.dart';
import 'photo_image.dart';

class PhotoDetailScreen extends StatefulWidget {
  final GalleryStore store;
  final List<String> mediaIds;
  final int initialIndex;
  final ValueChanged<String> onAskAgent;

  const PhotoDetailScreen({
    super.key,
    required this.store,
    required this.mediaIds,
    required this.initialIndex,
    required this.onAskAgent,
  });

  @override
  State<PhotoDetailScreen> createState() => _PhotoDetailScreenState();
}

class _PhotoDetailScreenState extends State<PhotoDetailScreen> {
  late PageController _pageCtrl;
  late int _index;
  bool _showFaceBoxes = false;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.mediaIds.length - 1);
    _pageCtrl = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  GalleryMedia? get _current => widget.store.mediaById(widget.mediaIds[_index]);

  void _showSetLocationDialog(GalleryMedia media) {
    final cityCtrl = TextEditingController(text: media.place.city ?? '');
    final countryCtrl = TextEditingController(text: media.place.country ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Set Location'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: cityCtrl,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'City / Place', hintText: 'e.g. Hyderabad', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: countryCtrl,
              decoration: const InputDecoration(labelText: 'Country (optional)', hintText: 'e.g. India', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (cityCtrl.text.trim().isNotEmpty) {
                widget.store.setManualLocation(media.id, cityCtrl.text, countryCtrl.text);
                Navigator.pop(ctx);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _openInspectorSheet(GalleryMedia media) {
    final tagCtrl = TextEditingController();
    final titleCtrl = TextEditingController(text: media.title);
    final newPersonCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return AnimatedBuilder(
          animation: widget.store,
          builder: (context, _) {
            final m = widget.store.mediaById(media.id) ?? media;
            final scheme = Theme.of(context).colorScheme;
            return DraggableScrollableSheet(
              initialChildSize: 0.74,
              minChildSize: 0.45,
              maxChildSize: 0.94,
              expand: false,
              builder: (_, sc) => ListView(
                controller: sc,
                padding: EdgeInsets.fromLTRB(18, 12, 18, 24 + MediaQuery.of(ctx).viewInsets.bottom),
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(color: scheme.outlineVariant, borderRadius: BorderRadius.circular(99)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: titleCtrl,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder()),
                    onSubmitted: (v) => widget.store.renameMedia(m.id, v),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${m.isVideo ? 'Video (${m.formattedDuration})' : 'Photo'} · ${GalleryStore.formatShortDate(m.date)} · ${m.timeOfDay} · ${m.season}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),

                  // Auto-detected face classification + deep multi-angle/multi-frame re-scan + manual override
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Chip(
                        avatar: const Icon(Icons.face_outlined, size: 16),
                        label: Text(m.peopleGroupLabel),
                        visualDensity: VisualDensity.compact,
                      ),
                      if (m.hasSmilingFace)
                        const Chip(
                          avatar: Icon(Icons.sentiment_satisfied_alt, size: 16),
                          label: Text('Smiling'),
                          visualDensity: VisualDensity.compact,
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.radar, size: 15),
                        label: Text(m.isVideo ? 'Deep Video Scan' : 'Deep Re-scan', style: const TextStyle(fontSize: 12)),
                        visualDensity: VisualDensity.compact,
                        onPressed: () async {
                          final res = await widget.store.rescanSinglePhotoFaces(m.id, deepScan: true);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              content: Text(
                                res.failed
                                    ? 'Face scan failed: ${res.errorMessage ?? 'unreadable media'}'
                                    : res.faceCount == 0
                                        ? (m.isVideo
                                            ? 'No faces detected across sampled video frames.'
                                            : 'No faces detected even after 0°/90°/180°/270° scan.')
                                        : 'Detected ${res.faceCount} face${res.faceCount == 1 ? '' : 's'}!',
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Auto-detected smart content categories (Aadhaar, PAN, QR, Bills, Scenes)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final cid in m.smartCategories)
                        Builder(builder: (_) {
                          final meta = SmartCategoryCatalog.byId(cid);
                          return InputChip(
                            avatar: Icon(meta?.icon ?? Icons.label_outline, size: 15, color: meta?.color),
                            label: Text(meta?.shortLabel ?? cid, style: const TextStyle(fontSize: 11.5)),
                            visualDensity: VisualDensity.compact,
                            onDeleted: () => widget.store.toggleSmartCategoryOnMedia(m.id, cid, false),
                          );
                        }),
                      ActionChip(
                        avatar: const Icon(Icons.auto_awesome_mosaic_outlined, size: 15),
                        label: Text(m.smartScanned ? 'Re-scan Category' : 'Scan Category', style: const TextStyle(fontSize: 11.5)),
                        visualDensity: VisualDensity.compact,
                        onPressed: () async {
                          final res = await widget.store.rescanSingleSmartCategory(m.id);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              content: Text(
                                res.failed
                                    ? 'Category scan failed: ${res.errorMessage ?? 'unreadable media'}'
                                    : res.categories.isEmpty
                                        ? 'No specific smart categories detected.'
                                        : 'Categories: ${res.categories.map(SmartCategoryCatalog.shortLabelFor).join(', ')}',
                              ),
                            ),
                          );
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.add_circle_outline, size: 15),
                        label: const Text('Category', style: TextStyle(fontSize: 11.5)),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => showModalBottomSheet<void>(
                          context: context,
                          showDragHandle: true,
                          builder: (ctx) => SafeArea(
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                              children: [
                                Text('Assign Smart Categories', style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final meta in SmartCategoryCatalog.all)
                                      FilterChip(
                                        avatar: Icon(meta.icon, size: 16, color: meta.color),
                                        label: Text(meta.shortLabel),
                                        selected: m.smartCategories.contains(meta.id),
                                        onSelected: (sel) {
                                          widget.store.toggleSmartCategoryOnMedia(m.id, meta.id, sel);
                                          Navigator.pop(ctx);
                                        },
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('No People', style: TextStyle(fontSize: 11.5)),
                        visualDensity: VisualDensity.compact,
                        selected: m.faceCount == 0,
                        onSelected: (_) => widget.store.setManualFaceCount(m.id, 0),
                      ),
                      ChoiceChip(
                        label: const Text('Single (1)', style: TextStyle(fontSize: 11.5)),
                        visualDensity: VisualDensity.compact,
                        selected: m.faceCount == 1,
                        onSelected: (_) => widget.store.setManualFaceCount(m.id, 1),
                      ),
                      ChoiceChip(
                        label: const Text('Two (2)', style: TextStyle(fontSize: 11.5)),
                        visualDensity: VisualDensity.compact,
                        selected: m.faceCount == 2,
                        onSelected: (_) => widget.store.setManualFaceCount(m.id, 2),
                      ),
                      ChoiceChip(
                        label: const Text('Group (3+)', style: TextStyle(fontSize: 11.5)),
                        visualDensity: VisualDensity.compact,
                        selected: (m.faceCount ?? 0) >= 3,
                        onSelected: (_) => widget.store.setManualFaceCount(m.id, 3),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Location & Folder
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Location & Folder', style: Theme.of(context).textTheme.labelLarge),
                      TextButton(
                        onPressed: () => _showSetLocationDialog(m),
                        child: Text(m.place.hasLocation ? 'Edit' : 'Set Location', style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(m.place.hasLocation ? Icons.location_on_outlined : Icons.folder_outlined),
                    title: Text(m.place.hasLocation ? m.place.displayPlace : m.deviceAlbum),
                    subtitle: Text(
                      m.place.hasLocation && m.place.lat != null && m.place.lng != null
                          ? 'GPS: ${m.place.lat!.toStringAsFixed(5)}, ${m.place.lng!.toStringAsFixed(5)} · Folder: ${m.deviceAlbum}'
                          : m.place.hasLocation
                              ? 'Manually set · Folder: ${m.deviceAlbum}'
                              : 'No GPS EXIF in file · Tap Set Location to add',
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      Navigator.pop(context);
                      if (m.place.city != null) {
                        widget.store.applyFilter(ActiveFilter(city: m.place.city));
                      } else {
                        widget.store.applyFilter(ActiveFilter(deviceAlbum: m.deviceAlbum));
                      }
                    },
                  ),
                  const SizedBox(height: 12),

                  // People Tagging
                  Text('People Tagged', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final p in widget.store.people)
                        FilterChip(
                          label: Text(p.name),
                          selected: m.personIds.contains(p.id),
                          onSelected: (v) => widget.store.togglePersonOnMedia(m.id, p.id, v),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: newPersonCtrl,
                          decoration: const InputDecoration(hintText: 'Add person name…', isDense: true, border: OutlineInputBorder()),
                          onSubmitted: (v) {
                            if (v.trim().isNotEmpty) {
                              final p = widget.store.createPerson(v, cover: m);
                              widget.store.togglePersonOnMedia(m.id, p.id, true);
                              newPersonCtrl.clear();
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonal(
                        onPressed: () {
                          if (newPersonCtrl.text.trim().isNotEmpty) {
                            final p = widget.store.createPerson(newPersonCtrl.text, cover: m);
                            widget.store.togglePersonOnMedia(m.id, p.id, true);
                            newPersonCtrl.clear();
                          }
                        },
                        child: const Text('Tag'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Tags
                  Text('Category & Custom Tags', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      Chip(label: Text(m.category), visualDensity: VisualDensity.compact),
                      Chip(label: Text(m.orientation), visualDensity: VisualDensity.compact),
                      ...m.tags.map((t) => InputChip(
                            label: Text('#$t'),
                            visualDensity: VisualDensity.compact,
                            onDeleted: () => widget.store.removeTag(m.id, t),
                          )),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: tagCtrl,
                          decoration: const InputDecoration(hintText: 'Add tag…', isDense: true, border: OutlineInputBorder()),
                          onSubmitted: (v) {
                            widget.store.addTag(m.id, v);
                            tagCtrl.clear();
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonal(
                        onPressed: () {
                          widget.store.addTag(m.id, tagCtrl.text);
                          tagCtrl.clear();
                        },
                        child: const Text('Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Custom Albums
                  Text('Custom Albums', style: Theme.of(context).textTheme.labelLarge),
                  if (widget.store.albums.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text('No custom albums yet.', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5)),
                    )
                  else
                    ...widget.store.albums.map((alb) => CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(alb.name),
                          value: alb.mediaIds.contains(m.id),
                          onChanged: (v) => widget.store.toggleMediaInAlbum(m.id, alb.id, v ?? false),
                        )),
                  const SizedBox(height: 14),

                  Text('File Details', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
                  _InfoRow('Type', m.mimeType ?? (m.isVideo ? 'Video' : 'Image')),
                  if (m.width > 0 && m.height > 0) _InfoRow('Resolution', '${m.width} × ${m.height}'),
                  if (m.isVideo && m.durationSeconds > 0) _InfoRow('Duration', m.formattedDuration),
                  _InfoRow('Captured', '${m.date.toLocal()}'.split('.').first),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final media = _current;
        if (media == null) {
          return const Scaffold(
            backgroundColor: Colors.black,
            body: Center(child: Text('Item removed', style: TextStyle(color: Colors.white))),
          );
        }

        return Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black.withValues(alpha: 0.72),
            foregroundColor: Colors.white,
            title: Text('${_index + 1} / ${widget.mediaIds.length}', style: const TextStyle(fontSize: 15)),
            actions: [
              if (!media.isVideo && (media.detectedFaces.isNotEmpty))
                TextButton.icon(
                  onPressed: () => setState(() => _showFaceBoxes = !_showFaceBoxes),
                  icon: Icon(_showFaceBoxes ? Icons.face_retouching_off : Icons.face, color: Colors.white, size: 18),
                  label: Text(_showFaceBoxes ? 'Hide' : 'Faces (${media.detectedFaces.length})', style: const TextStyle(color: Colors.white)),
                ),
              IconButton(
                tooltip: 'Details',
                onPressed: () => _openInspectorSheet(media),
                icon: const Icon(Icons.info_outline),
              ),
            ],
          ),
          body: PageView.builder(
            controller: _pageCtrl,
            itemCount: widget.mediaIds.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) {
              final m = widget.store.mediaById(widget.mediaIds[i]);
              if (m == null) return const SizedBox.shrink();
              if (m.isVideo) return _DeviceVideoPlayerView(media: m);

              return Center(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: AspectRatio(
                    aspectRatio: m.aspectRatio.clamp(0.45, 2.2),
                    child: LayoutBuilder(
                      builder: (context, box) => Stack(
                        fit: StackFit.expand,
                        children: [
                          DGalleryMediaImage(media: m, isOriginal: true, fit: BoxFit.contain),
                          if (_showFaceBoxes)
                            for (var fi = 0; fi < m.detectedFaces.length; fi++)
                              Positioned(
                                left: m.detectedFaces[fi].x * box.maxWidth,
                                top: m.detectedFaces[fi].y * box.maxHeight,
                                width: m.detectedFaces[fi].w * box.maxWidth,
                                height: m.detectedFaces[fi].h * box.maxHeight,
                                child: GestureDetector(
                                  onTap: () => _openInspectorSheet(m),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: m.detectedFaces[fi].smiling ? Colors.greenAccent : Colors.amberAccent,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          bottomNavigationBar: SafeArea(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              color: Colors.black.withValues(alpha: 0.88),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _BarBtn(
                    icon: Icons.tune_rounded,
                    color: const Color(0xFF14B8A6),
                    label: 'Edit',
                    onTap: () {
                      if (media.isVideo) {
                        final dur = media.durationSeconds > 0 ? media.durationSeconds.toDouble() : 3.0;
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => VideoEditorScreen(
                              store: widget.store,
                              initialClips: [
                                TimelineClip(
                                  id: 'clip_${DateTime.now().microsecondsSinceEpoch}',
                                  media: media,
                                  startSec: 0,
                                  endSec: dur,
                                  sourceDurationSec: dur,
                                ),
                              ],
                              aspectId: 'orig',
                            ),
                          ),
                        );
                      } else {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PhotoEditorScreen(media: media, store: widget.store),
                          ),
                        );
                      }
                    },
                  ),
                  _BarBtn(
                    icon: media.favorite ? Icons.favorite : Icons.favorite_border,
                    color: media.favorite ? const Color(0xFFFF5C7A) : Colors.white,
                    label: 'Favorite',
                    onTap: () => widget.store.toggleFavorite(media.id),
                  ),
                  _BarBtn(
                    icon: Icons.auto_awesome,
                    color: Colors.white,
                    label: 'Agent',
                    onTap: () {
                      Navigator.pop(context);
                      widget.onAskAgent(media.place.city != null
                          ? 'Show photos from ${media.place.city}'
                          : 'Show items from ${media.deviceAlbum}');
                    },
                  ),
                  _BarBtn(
                    icon: Icons.info_outline,
                    color: Colors.white,
                    label: 'Details',
                    onTap: () => _openInspectorSheet(media),
                  ),
                  _BarBtn(
                    icon: media.trashed ? Icons.restore_from_trash : Icons.delete_outline,
                    color: media.trashed ? Colors.tealAccent : Colors.redAccent,
                    label: media.trashed ? 'Restore' : 'Trash',
                    onTap: () {
                      widget.store.toggleTrash(media.id);
                      Navigator.pop(context);
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DeviceVideoPlayerView extends StatefulWidget {
  final GalleryMedia media;
  const _DeviceVideoPlayerView({required this.media});

  @override
  State<_DeviceVideoPlayerView> createState() => _DeviceVideoPlayerViewState();
}

class _DeviceVideoPlayerViewState extends State<_DeviceVideoPlayerView> {
  VideoPlayerController? _controller;
  bool _loading = true;
  bool _error = false;
  bool _muted = false;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    try {
      final file = widget.media.assetEntity != null ? await widget.media.assetEntity!.file : null;
      if (file == null) {
        if (mounted) setState(() { _error = true; _loading = false; });
        return;
      }
      final ctrl = VideoPlayerController.file(file);
      await ctrl.initialize();
      ctrl.addListener(() {
        if (mounted) setState(() {});
      });
      await ctrl.play();
      if (mounted) setState(() { _controller = ctrl; _loading = false; });
    } catch (_) {
      if (mounted) setState(() { _error = true; _loading = false; });
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Stack(
        alignment: Alignment.center,
        children: [
          DGalleryMediaImage(media: widget.media, fit: BoxFit.contain),
          const CircularProgressIndicator(color: Colors.white),
        ],
      );
    }
    if (_error || _controller == null) {
      return const Center(child: Text('Unable to play this video format on device.', style: TextStyle(color: Colors.white70)));
    }
    final c = _controller!;
    return GestureDetector(
      onTap: () => c.value.isPlaying ? c.pause() : c.play(),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Center(child: AspectRatio(aspectRatio: c.value.aspectRatio > 0 ? c.value.aspectRatio : 16 / 9, child: VideoPlayer(c))),
          if (!c.value.isPlaying)
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
              child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 40),
            ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  Text(_fmt(c.value.position), style: const TextStyle(color: Colors.white, fontSize: 12)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: VideoProgressIndicator(
                      c,
                      allowScrubbing: true,
                      colors: const VideoProgressColors(
                        playedColor: Color(0xFF14B8A6),
                        bufferedColor: Colors.white38,
                        backgroundColor: Colors.white24,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(_fmt(c.value.duration), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      setState(() => _muted = !_muted);
                      c.setVolume(_muted ? 0 : 1);
                    },
                    icon: Icon(_muted ? Icons.volume_off : Icons.volume_up, color: Colors.white, size: 18),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BarBtn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  const _BarBtn({required this.icon, required this.color, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 3),
            Text(label, style: TextStyle(color: color.withValues(alpha: 0.9), fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String k;
  final String v;
  const _InfoRow(this.k, this.v);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12.5)),
          Flexible(child: Text(v, textAlign: TextAlign.right, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }
}
