import 'package:material_ui/material_ui.dart';

import '../models/gallery_models.dart';
import '../services/gallery_store.dart';
import 'photo_image.dart';

class PhotoDetailScreen extends StatefulWidget {
  final GalleryStore store;
  final List<String> photoIds;
  final int initialIndex;
  final ValueChanged<String> onAskAgent;

  const PhotoDetailScreen({
    super.key,
    required this.store,
    required this.photoIds,
    required this.initialIndex,
    required this.onAskAgent,
  });

  @override
  State<PhotoDetailScreen> createState() => _PhotoDetailScreenState();
}

class _PhotoDetailScreenState extends State<PhotoDetailScreen> {
  late PageController _pageCtrl;
  late int _index;
  bool _showFaces = false;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.photoIds.length - 1);
    _pageCtrl = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  GalleryPhoto? get _current => widget.store.photoById(widget.photoIds[_index]);

  void _openInspectorSheet(GalleryPhoto photo) {
    final tagCtrl = TextEditingController();
    final titleCtrl = TextEditingController(text: photo.title);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return AnimatedBuilder(
          animation: widget.store,
          builder: (context, _) {
            final p = widget.store.photoById(photo.id) ?? photo;
            final scheme = Theme.of(context).colorScheme;
            return DraggableScrollableSheet(
              initialChildSize: 0.72,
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
                    onSubmitted: (v) => widget.store.renamePhoto(p.id, v),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${GalleryStore.formatShortDate(p.date)} · ${p.timeOfDay} · ${p.season}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  Text(p.caption, style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 16),

                  // People
                  Text('People (${p.faces.length})', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  if (p.faces.isEmpty)
                    Text('No faces detected', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13))
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: p.faces.map((fc) {
                        final person = widget.store.personById(fc.personId);
                        if (person == null) return const SizedBox.shrink();
                        return ActionChip(
                          avatar: ClipOval(
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: DGalleryImage(path: person.avatarPath, isLocalFile: person.isLocalAvatar),
                            ),
                          ),
                          label: Text(person.name),
                          onPressed: () {
                            Navigator.pop(ctx);
                            Navigator.pop(context);
                            widget.store.applyFilter(ActiveFilter(personId: person.id));
                          },
                        );
                      }).toList(),
                    ),
                  const SizedBox(height: 16),

                  // Place
                  Text('Place', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.location_on_outlined),
                    title: Text('${p.place.venue} — ${p.place.city}, ${p.place.country}'),
                    subtitle: Text('${p.place.lat.toStringAsFixed(4)}° N, ${p.place.lng.toStringAsFixed(4)}° E'),
                    onTap: () {
                      Navigator.pop(ctx);
                      Navigator.pop(context);
                      widget.store.applyFilter(ActiveFilter(place: p.place.city));
                    },
                  ),
                  const SizedBox(height: 12),

                  // Palette
                  Text('Dominant Palette · ${p.colorFamily}', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  Row(
                    children: p.palette
                        .map((hex) => Expanded(
                              child: Container(
                                margin: const EdgeInsets.only(right: 6),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: scheme.outlineVariant),
                                ),
                                child: Column(
                                  children: [
                                    Container(
                                      height: 28,
                                      decoration: BoxDecoration(
                                        color: parseHexColor(hex),
                                        borderRadius: const BorderRadius.vertical(top: Radius.circular(9)),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 3),
                                      child: Text(hex, style: const TextStyle(fontSize: 10, fontFamily: 'monospace')),
                                    ),
                                  ],
                                ),
                              ),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 16),

                  // AI Tags & Objects
                  Text('AI Tags, Scene & Objects', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      Chip(label: Text(p.category), visualDensity: VisualDensity.compact),
                      Chip(label: Text(p.scene), visualDensity: VisualDensity.compact),
                      Chip(label: Text(p.mood), visualDensity: VisualDensity.compact),
                      ...p.objects.map((o) => Chip(label: Text(o), visualDensity: VisualDensity.compact)),
                      ...p.tags.map((t) => InputChip(
                            label: Text('#$t'),
                            visualDensity: VisualDensity.compact,
                            onDeleted: () => widget.store.removeTag(p.id, t),
                          )),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: tagCtrl,
                          decoration: const InputDecoration(hintText: 'Add custom tag…', isDense: true, border: OutlineInputBorder()),
                          onSubmitted: (v) {
                            widget.store.addTag(p.id, v);
                            tagCtrl.clear();
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonal(
                        onPressed: () {
                          widget.store.addTag(p.id, tagCtrl.text);
                          tagCtrl.clear();
                        },
                        child: const Text('Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Albums
                  Text('Albums', style: Theme.of(context).textTheme.labelLarge),
                  ...widget.store.albums.map((alb) => CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(alb.name),
                        value: alb.photoIds.contains(p.id),
                        onChanged: (v) => widget.store.togglePhotoInAlbum(p.id, alb.id, v ?? false),
                      )),
                  const SizedBox(height: 16),

                  // Quality & EXIF
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Quality Score', style: Theme.of(context).textTheme.labelLarge),
                      Text('${p.qualityScore}/100', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(value: p.qualityScore / 100, minHeight: 6),
                  ),
                  const SizedBox(height: 12),
                  _ExifRow('Camera', p.exif.camera),
                  _ExifRow('Lens', p.exif.lens),
                  _ExifRow('Exposure', '${p.exif.aperture} · ${p.exif.shutter}'),
                  _ExifRow('ISO / Size', 'ISO ${p.exif.iso} · ${p.sizeMb} MB'),
                  _ExifRow('Dimensions', '${p.width} × ${p.height}'),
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
        final photo = _current;
        if (photo == null) {
          return const Scaffold(backgroundColor: Colors.black, body: Center(child: Text('Photo removed', style: TextStyle(color: Colors.white))));
        }

        return Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black.withValues(alpha: 0.65),
            foregroundColor: Colors.white,
            title: Text(
              '${_index + 1} / ${widget.photoIds.length}',
              style: const TextStyle(fontSize: 15),
            ),
            actions: [
              if (photo.faces.isNotEmpty)
                TextButton.icon(
                  onPressed: () => setState(() => _showFaces = !_showFaces),
                  icon: Icon(_showFaces ? Icons.face_retouching_off : Icons.face, color: Colors.white, size: 18),
                  label: Text(_showFaces ? 'Hide' : 'Faces (${photo.faces.length})', style: const TextStyle(color: Colors.white)),
                ),
              IconButton(
                tooltip: 'Details & EXIF',
                onPressed: () => _openInspectorSheet(photo),
                icon: const Icon(Icons.info_outline),
              ),
            ],
          ),
          body: PageView.builder(
            controller: _pageCtrl,
            itemCount: widget.photoIds.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) {
              final p = widget.store.photoById(widget.photoIds[i]);
              if (p == null) return const SizedBox.shrink();
              return Center(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: AspectRatio(
                    aspectRatio: p.aspectRatio.clamp(0.55, 2.0),
                    child: LayoutBuilder(
                      builder: (context, box) {
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            DGalleryImage(path: p.path, isLocalFile: p.isLocalFile, fit: BoxFit.contain),
                            if (_showFaces)
                              for (final fc in p.faces)
                                Positioned(
                                  left: (fc.x / 100) * box.maxWidth,
                                  top: (fc.y / 100) * box.maxHeight,
                                  width: (fc.w / 100) * box.maxWidth,
                                  height: (fc.h / 100) * box.maxHeight,
                                  child: GestureDetector(
                                    onTap: () {
                                      Navigator.pop(context);
                                      widget.store.applyFilter(ActiveFilter(personId: fc.personId));
                                    },
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Container(
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: Colors.amberAccent, width: 2),
                                          ),
                                        ),
                                        Positioned(
                                          left: -12,
                                          right: -12,
                                          bottom: -22,
                                          child: Center(
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(alpha: 0.85),
                                                borderRadius: BorderRadius.circular(99),
                                              ),
                                              child: Text(
                                                widget.store.personById(fc.personId)?.name ?? 'Unknown',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              );
            },
          ),
          bottomNavigationBar: SafeArea(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              color: Colors.black.withValues(alpha: 0.85),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _BarBtn(
                    icon: photo.favorite ? Icons.favorite : Icons.favorite_border,
                    color: photo.favorite ? const Color(0xFFFF5C7A) : Colors.white,
                    label: 'Favorite',
                    onTap: () => widget.store.toggleFavorite(photo.id),
                  ),
                  _BarBtn(
                    icon: Icons.auto_awesome,
                    color: Colors.white,
                    label: 'Ask Agent',
                    onTap: () {
                      Navigator.pop(context);
                      widget.onAskAgent('Tell me about ${photo.title}');
                    },
                  ),
                  _BarBtn(
                    icon: Icons.info_outline,
                    color: Colors.white,
                    label: 'Details',
                    onTap: () => _openInspectorSheet(photo),
                  ),
                  _BarBtn(
                    icon: photo.archived ? Icons.unarchive_outlined : Icons.archive_outlined,
                    color: Colors.white,
                    label: photo.archived ? 'Restore' : 'Archive',
                    onTap: () {
                      widget.store.toggleArchive(photo.id);
                      Navigator.pop(context);
                    },
                  ),
                  _BarBtn(
                    icon: photo.trashed ? Icons.restore_from_trash : Icons.delete_outline,
                    color: photo.trashed ? Colors.tealAccent : Colors.redAccent,
                    label: photo.trashed ? 'Restore' : 'Trash',
                    onTap: () {
                      widget.store.toggleTrash(photo.id);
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

class _ExifRow extends StatelessWidget {
  final String k;
  final String v;
  const _ExifRow(this.k, this.v);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12.5)),
          Text(v, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
