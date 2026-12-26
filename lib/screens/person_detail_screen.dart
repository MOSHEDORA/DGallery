import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/gallery_models.dart';
import '../models/studio_models.dart';
import '../services/gallery_store.dart';
import '../services/people_subcategorizer.dart';
import '../widgets/face_avatar.dart';
import '../widgets/photo_detail_screen.dart';
import '../widgets/photo_image.dart';
import 'video_editor_screen.dart';

/// Focused detail view for a single categorized person (auto-clustered or custom-named),
/// with sub-categorization into All, Together With, Places, and Dates across photos & videos.
class PersonDetailScreen extends StatefulWidget {
  final GalleryStore store;
  final String personId;
  final ValueChanged<String> onAskAgent;

  const PersonDetailScreen({
    super.key,
    required this.store,
    required this.personId,
    required this.onAskAgent,
  });

  @override
  State<PersonDetailScreen> createState() => _PersonDetailScreenState();
}

class _PersonDetailScreenState extends State<PersonDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  DateBucketMode _dateMode = DateBucketMode.month;
  MediaTypeFilter _kindFilter = MediaTypeFilter.all;
  bool _onlyFav = false;
  bool _onlySmiling = false;
  bool _onlyGps = false;
  bool _newestFirst = true;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  void _openViewer(List<GalleryMedia> pool, String mediaId) {
    final ids = pool.map((m) => m.id).toList();
    final idx = ids.indexOf(mediaId);
    if (idx < 0) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PhotoDetailScreen(
          store: widget.store,
          mediaIds: ids,
          initialIndex: idx,
          onAskAgent: widget.onAskAgent,
        ),
      ),
    );
  }

  void _openBucket(String parentName, String title, List<GalleryMedia> list) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _PersonSubBucketScreen(
          store: widget.store,
          parentName: parentName,
          title: title,
          mediaIds: list.map((m) => m.id).toList(),
          onAskAgent: widget.onAskAgent,
        ),
      ),
    );
  }

  void _rename(PersonCluster person) {
    final ctrl = TextEditingController(text: person.name);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Person'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'e.g. Mom, Rahul, Priya…'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final next = ctrl.text.trim();
              if (next.isNotEmpty) widget.store.renamePerson(person.id, next);
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _mergeSheet(PersonCluster source) {
    final others = widget.store.people.where((p) => p.id != source.id && !p.hidden).toList();
    if (others.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Need at least one other person to merge into.')),
      );
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          children: [
            Text(
              'Merge "${source.name}" into…',
              style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Combines photos, videos, face boxes, and future auto-matching into the selected person.',
              style: TextStyle(fontSize: 12.5, color: Theme.of(ctx).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            for (final target in others)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: DGalleryFaceAvatar(
                  store: widget.store,
                  person: target,
                  size: 44,
                  fallbackMedia: widget.store.itemsForPerson(target.id).firstOrNull,
                ),
                title: Text(target.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(PeopleSubcategorizer.countLabel(widget.store.itemsForPerson(target.id))),
                trailing: const Icon(Icons.merge_rounded),
                onTap: () {
                  widget.store.mergePeople(source.id, target.id);
                  Navigator.pop(ctx);
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PersonDetailScreen(
                        store: widget.store,
                        personId: target.id,
                        onAskAgent: widget.onAskAgent,
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  void _makeReel(String personName, List<GalleryMedia> items) {
    final picked = items.take(12).toList();
    if (picked.isEmpty) return;
    final clips = <TimelineClip>[
      for (var i = 0; i < picked.length; i++)
        TimelineClip(
          id: 'clip_${DateTime.now().microsecondsSinceEpoch}_$i',
          media: picked[i],
          startSec: 0,
          endSec: picked[i].isVideo ? math.max(1.0, picked[i].durationSeconds.toDouble()) : 2.2,
          sourceDurationSec:
              picked[i].isVideo ? math.max(1.0, picked[i].durationSeconds.toDouble()) : 2.2,
          transitionId: i == 0 ? 'cut' : 'fade',
          motion: picked[i].isVideo ? ClipMotion.none : ClipMotion.zoomIn,
        ),
    ];
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VideoEditorScreen(
          initialClips: clips,
          aspectId: '9_16',
          initialTitle: '$personName Highlights'.toUpperCase(),
          store: widget.store,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final person = widget.store.personById(widget.personId);
        if (person == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Person')),
            body: const Center(child: Text('This person was removed or merged.')),
          );
        }

        final scheme = Theme.of(context).colorScheme;
        final base = widget.store.itemsForPerson(person.id)
          ..sort((a, b) => _newestFirst ? b.date.compareTo(a.date) : a.date.compareTo(b.date));

        final filteredAll = base.where((m) {
          if (_kindFilter == MediaTypeFilter.photos && m.isVideo) return false;
          if (_kindFilter == MediaTypeFilter.videos && !m.isVideo) return false;
          if (_onlyFav && !m.favorite) return false;
          if (_onlySmiling && !m.hasSmilingFace) return false;
          if (_onlyGps && !m.place.hasLocation) return false;
          return true;
        }).toList();

        // Build "Together With" co-occurrence buckets + Solo bucket
        final soloItems = base.where((m) => (m.faceCount ?? 1) == 1).toList();
        final coMap = <String, List<GalleryMedia>>{};
        for (final m in base) {
          for (final pid in m.personIds) {
            if (pid == person.id) continue;
            if (widget.store.personById(pid) == null) continue;
            coMap.putIfAbsent(pid, () => []).add(m);
          }
        }
        final coEntries = coMap.entries.toList()
          ..sort((a, b) => b.value.length.compareTo(a.value.length));

        final placeGroups = PeopleSubcategorizer.byPlace(base);
        final dateGroups = PeopleSubcategorizer.byDate(base, _dateMode);

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Row(
              children: [
                DGalleryFaceAvatar(
                  store: widget.store,
                  person: person,
                  size: 36,
                  fallbackMedia: base.firstOrNull,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        person.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${PeopleSubcategorizer.countLabel(base)}${person.autoGenerated ? ' · Auto' : ''}',
                        style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              if (base.isNotEmpty)
                IconButton(
                  tooltip: 'Make Highlight Reel',
                  icon: const Icon(Icons.movie_creation_outlined),
                  onPressed: () => _makeReel(person.name, base),
                ),
              PopupMenuButton<String>(
                onSelected: (v) {
                  switch (v) {
                    case 'rename':
                      _rename(person);
                    case 'merge':
                      _mergeSheet(person);
                    case 'hide':
                      widget.store.toggleHidePerson(person.id);
                    case 'delete':
                      widget.store.deletePerson(person.id);
                      Navigator.pop(context);
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'rename', child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('Rename'), dense: true)),
                  const PopupMenuItem(value: 'merge', child: ListTile(leading: Icon(Icons.merge_rounded), title: Text('Merge with…'), dense: true)),
                  PopupMenuItem(
                    value: 'hide',
                    child: ListTile(
                      leading: Icon(person.hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      title: Text(person.hidden ? 'Unhide person' : 'Hide person'),
                      dense: true,
                    ),
                  ),
                  const PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete_outline), title: Text('Delete'), dense: true)),
                ],
              ),
            ],
            bottom: TabBar(
              controller: _tabCtrl,
              tabs: const [
                Tab(text: 'All'),
                Tab(text: 'Together'),
                Tab(text: 'Places'),
                Tab(text: 'Dates'),
              ],
            ),
          ),
          body: base.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No photos or videos assigned to ${person.name} yet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
                )
              : TabBarView(
                  controller: _tabCtrl,
                  children: [
                    // Tab 1: All items with quick filters
                    Column(
                      children: [
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                          child: Row(
                            children: [
                              FilterChip(
                                label: const Text('All'),
                                selected: _kindFilter == MediaTypeFilter.all,
                                onSelected: (_) => setState(() => _kindFilter = MediaTypeFilter.all),
                              ),
                              const SizedBox(width: 6),
                              FilterChip(
                                label: const Text('Photos'),
                                selected: _kindFilter == MediaTypeFilter.photos,
                                onSelected: (_) => setState(() => _kindFilter = MediaTypeFilter.photos),
                              ),
                              const SizedBox(width: 6),
                              FilterChip(
                                label: const Text('Videos'),
                                selected: _kindFilter == MediaTypeFilter.videos,
                                onSelected: (_) => setState(() => _kindFilter = MediaTypeFilter.videos),
                              ),
                              const SizedBox(width: 6),
                              FilterChip(
                                label: const Text('Smiling'),
                                selected: _onlySmiling,
                                onSelected: (v) => setState(() => _onlySmiling = v),
                              ),
                              const SizedBox(width: 6),
                              FilterChip(
                                label: const Text('Favorites'),
                                selected: _onlyFav,
                                onSelected: (v) => setState(() => _onlyFav = v),
                              ),
                              const SizedBox(width: 6),
                              FilterChip(
                                label: const Text('GPS'),
                                selected: _onlyGps,
                                onSelected: (v) => setState(() => _onlyGps = v),
                              ),
                              const SizedBox(width: 6),
                              ActionChip(
                                avatar: Icon(_newestFirst ? Icons.arrow_downward : Icons.arrow_upward, size: 15),
                                label: Text(_newestFirst ? 'Newest' : 'Oldest'),
                                onPressed: () => setState(() => _newestFirst = !_newestFirst),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: _PersonMediaGrid(
                            items: filteredAll,
                            onTap: (m) => _openViewer(filteredAll, m.id),
                          ),
                        ),
                      ],
                    ),

                    // Tab 2: Together With (Solo + co-occurring people)
                    ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        if (soloItems.isNotEmpty) ...[
                          _CoCard(
                            leading: CircleAvatar(
                              radius: 26,
                              backgroundColor: scheme.secondaryContainer,
                              child: Icon(Icons.person_outline, color: scheme.onSecondaryContainer),
                            ),
                            title: 'Solo Shots',
                            subtitle: PeopleSubcategorizer.countLabel(soloItems),
                            cover: soloItems.first,
                            onTap: () => _openBucket(person.name, '${person.name} · Solo', soloItems),
                          ),
                          const SizedBox(height: 10),
                        ],
                        if (coEntries.isEmpty && soloItems.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 28),
                            child: Center(
                              child: Text(
                                'No co-appearing people detected yet.',
                                style: TextStyle(color: scheme.onSurfaceVariant),
                              ),
                            ),
                          ),
                        if (coEntries.isNotEmpty) ...[
                          Text(
                            'Appears With',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          for (final entry in coEntries) ...[
                            Builder(builder: (_) {
                              final other = widget.store.personById(entry.key)!;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _CoCard(
                                  leading: DGalleryFaceAvatar(
                                    store: widget.store,
                                    person: other,
                                    size: 52,
                                    fallbackMedia: entry.value.first,
                                  ),
                                  title: '${person.name} + ${other.name}',
                                  subtitle: PeopleSubcategorizer.countLabel(entry.value),
                                  cover: entry.value.first,
                                  onTap: () => _openBucket(
                                    person.name,
                                    '${person.name} + ${other.name}',
                                    entry.value,
                                  ),
                                ),
                              );
                            }),
                          ],
                        ],
                      ],
                    ),

                    // Tab 3: Places
                    ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        if (placeGroups.gpsPlaces.isNotEmpty) ...[
                          Text('GPS Locations', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          _BucketGrid(
                            buckets: placeGroups.gpsPlaces,
                            onTap: (b) => _openBucket(person.name, b.label, b.items),
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (placeGroups.folders.isNotEmpty) ...[
                          Text('Device Folders', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          _BucketGrid(
                            buckets: placeGroups.folders,
                            onTap: (b) => _openBucket(person.name, b.label, b.items),
                          ),
                        ],
                      ],
                    ),

                    // Tab 4: Dates
                    ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final mode in DateBucketMode.values) ...[
                                ChoiceChip(
                                  label: Text(switch (mode) {
                                    DateBucketMode.month => 'Month',
                                    DateBucketMode.year => 'Year',
                                    DateBucketMode.day => 'Day',
                                    DateBucketMode.timeOfDay => 'Time of Day',
                                    DateBucketMode.season => 'Season',
                                  }),
                                  selected: _dateMode == mode,
                                  onSelected: (_) => setState(() => _dateMode = mode),
                                ),
                                const SizedBox(width: 6),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        _BucketGrid(
                          buckets: dateGroups,
                          onTap: (b) => _openBucket(person.name, b.label, b.items),
                        ),
                      ],
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _CoCard extends StatelessWidget {
  final Widget leading;
  final String title;
  final String subtitle;
  final GalleryMedia cover;
  final VoidCallback onTap;

  const _CoCard({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.cover,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(width: 52, height: 52, child: DGalleryMediaImage(media: cover, thumbSize: 180)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BucketGrid extends StatelessWidget {
  final List<SubGroupBucket> buckets;
  final ValueChanged<SubGroupBucket> onTap;

  const _BucketGrid({required this.buckets, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: buckets.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.08,
      ),
      itemBuilder: (_, i) {
        final b = buckets[i];
        return GestureDetector(
          onTap: () => onTap(b),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (b.cover != null)
                  DGalleryMediaImage(media: b.cover!, thumbSize: 300)
                else
                  Container(color: Theme.of(context).colorScheme.surfaceContainerHighest),
                Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [Color(0xD8000000), Colors.transparent],
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 10,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(b.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5)),
                      Text(b.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PersonMediaGrid extends StatelessWidget {
  final List<GalleryMedia> items;
  final ValueChanged<GalleryMedia> onTap;

  const _PersonMediaGrid({required this.items, required this.onTap});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Center(
        child: Text(
          'No matching items for the active filter.',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 24),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 3,
        mainAxisSpacing: 3,
      ),
      itemBuilder: (_, i) {
        final m = items[i];
        return GestureDetector(
          onTap: () => onTap(m),
          child: Stack(
            fit: StackFit.expand,
            children: [
              DGalleryMediaImage(media: m, thumbSize: 280),
              if (m.isVideo)
                Positioned(
                  right: 5,
                  bottom: 5,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
                    child: Text(
                      m.formattedDuration.isNotEmpty ? m.formattedDuration : 'VIDEO',
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              if (m.favorite)
                const Positioned(top: 5, right: 5, child: Icon(Icons.favorite, color: Color(0xFFFF5C7A), size: 15)),
            ],
          ),
        );
      },
    );
  }
}

class _PersonSubBucketScreen extends StatelessWidget {
  final GalleryStore store;
  final String parentName;
  final String title;
  final List<String> mediaIds;
  final ValueChanged<String> onAskAgent;

  const _PersonSubBucketScreen({
    required this.store,
    required this.parentName,
    required this.title,
    required this.mediaIds,
    required this.onAskAgent,
  });

  @override
  Widget build(BuildContext context) {
    final items = mediaIds.map(store.mediaById).whereType<GalleryMedia>().toList();
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            Text(
              '$parentName · ${PeopleSubcategorizer.countLabel(items)}',
              style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
      body: _PersonMediaGrid(
        items: items,
        onTap: (m) {
          final ids = items.map((e) => e.id).toList();
          final idx = ids.indexOf(m.id);
          if (idx < 0) return;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PhotoDetailScreen(
                store: store,
                mediaIds: ids,
                initialIndex: idx,
                onAskAgent: onAskAgent,
              ),
            ),
          );
        },
      ),
    );
  }
}
