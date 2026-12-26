import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/gallery_models.dart';
import '../models/studio_models.dart';
import '../services/gallery_store.dart';
import '../services/people_subcategorizer.dart';
import '../widgets/photo_detail_screen.dart';
import '../widgets/photo_image.dart';
import 'video_editor_screen.dart';

class PeopleGroupDetailScreen extends StatefulWidget {
  final GalleryStore store;
  final PeopleGroupFilter group;
  final ValueChanged<String> onAskAgent;

  const PeopleGroupDetailScreen({
    super.key,
    required this.store,
    required this.group,
    required this.onAskAgent,
  });

  @override
  State<PeopleGroupDetailScreen> createState() => _PeopleGroupDetailScreenState();
}

class _PeopleGroupDetailScreenState extends State<PeopleGroupDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  DateBucketMode _dateMode = DateBucketMode.month;
  bool _newestFirst = true;
  bool _onlyFav = false;
  bool _onlySmiling = false;
  bool _onlyGps = false;
  MediaTypeFilter _kindFilter = MediaTypeFilter.all;
  String? _orientation; // null | 'Portrait' | 'Landscape'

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

  List<GalleryMedia> _baseItems() {
    final list = widget.store.itemsForPeopleGroup(widget.group);
    list.sort((a, b) => _newestFirst ? b.date.compareTo(a.date) : a.date.compareTo(b.date));
    return list;
  }

  List<GalleryMedia> _filteredAll(List<GalleryMedia> base) {
    return base.where((m) {
      if (_kindFilter == MediaTypeFilter.photos && m.isVideo) return false;
      if (_kindFilter == MediaTypeFilter.videos && !m.isVideo) return false;
      if (_onlyFav && !m.favorite) return false;
      if (_onlySmiling && !m.hasSmilingFace) return false;
      if (_onlyGps && !m.place.hasLocation) return false;
      if (_orientation != null && m.orientation != _orientation) return false;
      return true;
    }).toList();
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

  void _openSubGroup(String title, List<GalleryMedia> items, {String? personId}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _SubGroupGridScreen(
          store: widget.store,
          title: title,
          parentLabel: PeopleSubcategorizer.groupTitle(widget.group),
          initialIds: items.map((m) => m.id).toList(),
          onAskAgent: widget.onAskAgent,
        ),
      ),
    );
  }

  void _makeReel(List<GalleryMedia> items) {
    final picked = items.take(12).toList();
    if (picked.isEmpty) return;
    final clips = <TimelineClip>[
      for (var i = 0; i < picked.length; i++)
        TimelineClip(
          id: 'clip_${DateTime.now().microsecondsSinceEpoch}_$i',
          media: picked[i],
          startSec: 0,
          endSec: picked[i].isVideo ? math.max(1.0, picked[i].durationSeconds.toDouble()) : 2.2,
          sourceDurationSec: picked[i].isVideo ? math.max(1.0, picked[i].durationSeconds.toDouble()) : 2.2,
          transitionId: i == 0 ? 'cut' : 'fade',
          motion: picked[i].isVideo ? ClipMotion.none : ClipMotion.zoomIn,
        ),
    ];
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VideoEditorScreen(
          store: widget.store,
          initialClips: clips,
          aspectId: '9_16',
          initialTitle: PeopleSubcategorizer.groupTitle(widget.group).toUpperCase(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final title = PeopleSubcategorizer.groupTitle(widget.group);

    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final base = _baseItems();
        final allItems = _filteredAll(base);
        final faceGroups = PeopleSubcategorizer.byFace(base, widget.group, widget.store.people);
        final placeGroups = PeopleSubcategorizer.byPlace(base);
        final dateGroups = PeopleSubcategorizer.byDate(base, _dateMode);

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                Text(PeopleSubcategorizer.countLabel(base), style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
              ],
            ),
            actions: [
              if (base.isNotEmpty)
                IconButton(
                  tooltip: _newestFirst ? 'Newest first' : 'Oldest first',
                  icon: Icon(_newestFirst ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded, size: 20),
                  onPressed: () => setState(() => _newestFirst = !_newestFirst),
                ),
              if (base.length >= 2)
                IconButton(
                  tooltip: 'Make Reel',
                  icon: const Icon(Icons.movie_creation_outlined, size: 20),
                  onPressed: () => _makeReel(allItems.isNotEmpty ? allItems : base),
                ),
            ],
            bottom: TabBar(
              controller: _tabCtrl,
              tabs: [
                Tab(text: 'All (${base.length})'),
                const Tab(text: 'Face'),
                const Tab(text: 'Place'),
                const Tab(text: 'Date'),
              ],
            ),
          ),
          body: base.isEmpty
              ? Center(
                  child: Text('No photos or videos in $title yet.', style: TextStyle(color: scheme.onSurfaceVariant)),
                )
              : TabBarView(
                  controller: _tabCtrl,
                  children: [
                    // 1. ALL TAB (with quick filter chips + month sections)
                    _buildAllTab(context, allItems),

                    // 2. FACE TAB (Named/Pairs + Expression + Framing + Untagged)
                    _buildFaceTab(context, faceGroups),

                    // 3. PLACE TAB (GPS Cities + Folders without GPS)
                    _buildPlaceTab(context, placeGroups),

                    // 4. DATE TAB (Month / Year / Day / Time of Day / Season)
                    _buildDateTab(context, dateGroups),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildAllTab(BuildContext context, List<GalleryMedia> items) {
    final scheme = Theme.of(context).colorScheme;
    final groups = <String, List<GalleryMedia>>{};
    for (final m in items) {
      groups.putIfAbsent(GalleryStore.formatMonthYear(m.date), () => []).add(m);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('Photos', style: TextStyle(fontSize: 12)),
                selected: _kindFilter == MediaTypeFilter.photos,
                visualDensity: VisualDensity.compact,
                onSelected: (v) => setState(() => _kindFilter = v ? MediaTypeFilter.photos : MediaTypeFilter.all),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('Videos', style: TextStyle(fontSize: 12)),
                selected: _kindFilter == MediaTypeFilter.videos,
                visualDensity: VisualDensity.compact,
                onSelected: (v) => setState(() => _kindFilter = v ? MediaTypeFilter.videos : MediaTypeFilter.all),
              ),
              const SizedBox(width: 6),
              FilterChip(
                label: const Text('Favorites', style: TextStyle(fontSize: 12)),
                selected: _onlyFav,
                visualDensity: VisualDensity.compact,
                onSelected: (v) => setState(() => _onlyFav = v),
              ),
              const SizedBox(width: 6),
              if (widget.group != PeopleGroupFilter.noPeople) ...[
                FilterChip(
                  label: const Text('Smiling', style: TextStyle(fontSize: 12)),
                  selected: _onlySmiling,
                  visualDensity: VisualDensity.compact,
                  onSelected: (v) => setState(() => _onlySmiling = v),
                ),
                const SizedBox(width: 6),
              ],
              FilterChip(
                label: const Text('GPS Tagged', style: TextStyle(fontSize: 12)),
                selected: _onlyGps,
                visualDensity: VisualDensity.compact,
                onSelected: (v) => setState(() => _onlyGps = v),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('Portrait', style: TextStyle(fontSize: 12)),
                selected: _orientation == 'Portrait',
                visualDensity: VisualDensity.compact,
                onSelected: (v) => setState(() => _orientation = v ? 'Portrait' : null),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('Landscape', style: TextStyle(fontSize: 12)),
                selected: _orientation == 'Landscape',
                visualDensity: VisualDensity.compact,
                onSelected: (v) => setState(() => _orientation = v ? 'Landscape' : null),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 80),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('No items match these filters', style: TextStyle(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => setState(() {
                      _kindFilter = MediaTypeFilter.all;
                      _onlyFav = false;
                      _onlySmiling = false;
                      _onlyGps = false;
                      _orientation = null;
                    }),
                    child: const Text('Reset filters'),
                  ),
                ],
              ),
            ),
          )
        else
          for (final entry in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 12, 2, 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(entry.key, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  Text('${entry.value.length}', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
            _buildPhotoGrid(items, entry.value),
          ],
      ],
    );
  }

  Widget _buildFaceTab(BuildContext context, FaceSubGroups fg) {
    final scheme = Theme.of(context).colorScheme;
    final isTwo = widget.group == PeopleGroupFilter.twoPeople;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
      children: [
        if (fg.namedOrPairs.isNotEmpty) ...[
          _sectionHeader(context, isTwo ? 'Pairs Together' : 'Named People'),
          _bucketGrid(fg.namedOrPairs),
          const SizedBox(height: 18),
        ],
        if (fg.expressions.isNotEmpty) ...[
          _sectionHeader(context, 'By Expression'),
          _bucketGrid(fg.expressions),
          const SizedBox(height: 18),
        ],
        if (fg.framing.isNotEmpty) ...[
          _sectionHeader(context, 'By Shot / Framing'),
          _bucketGrid(fg.framing),
          const SizedBox(height: 18),
        ],
        if (fg.untagged.isNotEmpty) ...[
          Card(
            elevation: 0,
            color: scheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
            ),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: scheme.primary.withValues(alpha: 0.14),
                child: Icon(Icons.person_search_outlined, color: scheme.primary),
              ),
              title: Text('Untagged Faces (${fg.untagged.length})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              subtitle: Text(
                isTwo
                    ? 'Open to view & tag pairs by name'
                    : 'Open to view & assign a person name in bulk',
                style: const TextStyle(fontSize: 12),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openSubGroup('Untagged Faces', fg.untagged),
            ),
          ),
        ],
        if (fg.namedOrPairs.isEmpty && fg.expressions.isEmpty && fg.framing.isEmpty && fg.untagged.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 80),
            child: Center(
              child: Text('Run face scan to populate sub-groups.', style: TextStyle(color: scheme.onSurfaceVariant)),
            ),
          ),
      ],
    );
  }

  Widget _buildPlaceTab(BuildContext context, PlaceSubGroups pg) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
      children: [
        if (pg.gpsPlaces.isNotEmpty) ...[
          _sectionHeader(context, 'GPS Cities & Places (${pg.gpsPlaces.length})'),
          _bucketGrid(pg.gpsPlaces),
          const SizedBox(height: 18),
        ] else
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Card(
              elevation: 0,
              color: scheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
              ),
              child: ListTile(
                leading: Icon(Icons.location_off_outlined, color: scheme.onSurfaceVariant),
                title: const Text('No GPS tags in this group yet', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                subtitle: const Text('Grouped by phone folder below.', style: TextStyle(fontSize: 12)),
              ),
            ),
          ),
        if (pg.folders.isNotEmpty) ...[
          _sectionHeader(context, 'By Folder (${pg.folders.length})'),
          _bucketGrid(pg.folders),
        ],
      ],
    );
  }

  Widget _buildDateTab(BuildContext context, List<SubGroupBucket> buckets) {
    const modes = [
      (DateBucketMode.month, 'Month'),
      (DateBucketMode.year, 'Year'),
      (DateBucketMode.day, 'Day'),
      (DateBucketMode.timeOfDay, 'Time'),
      (DateBucketMode.season, 'Season'),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 32),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: modes
                .map((entry) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(entry.$2, style: const TextStyle(fontSize: 12)),
                        selected: _dateMode == entry.$1,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => setState(() => _dateMode = entry.$1),
                      ),
                    ))
                .toList(),
          ),
        ),
        const SizedBox(height: 12),
        _bucketGrid(buckets),
      ],
    );
  }

  Widget _sectionHeader(BuildContext context, String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
      child: Text(label, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
    );
  }

  Widget _bucketGrid(List<SubGroupBucket> buckets) {
    final scheme = Theme.of(context).colorScheme;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: buckets.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.05,
      ),
      itemBuilder: (_, i) {
        final b = buckets[i];
        return GestureDetector(
          onTap: () => _openSubGroup(b.label, b.items, personId: b.personId),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (b.cover != null)
                  DGalleryMediaImage(media: b.cover!, thumbSize: 300)
                else
                  Container(color: scheme.surfaceContainerHighest),
                Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [Color(0xDC000000), Colors.transparent],
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Icon(b.icon, size: 15, color: Colors.white),
                  ),
                ),
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 10,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5),
                      ),
                      Text(
                        b.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                      ),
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

  Widget _buildPhotoGrid(List<GalleryMedia> fullPool, List<GalleryMedia> sectionItems) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: sectionItems.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 5,
        mainAxisSpacing: 5,
      ),
      itemBuilder: (_, i) {
        final m = sectionItems[i];
        return GestureDetector(
          onTap: () => _openViewer(fullPool, m.id),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Stack(
              fit: StackFit.expand,
              children: [
                DGalleryMediaImage(media: m, thumbSize: 260),
                if (m.favorite)
                  const Positioned(
                    top: 5,
                    right: 5,
                    child: Icon(Icons.favorite, color: Color(0xFFFF5C7A), size: 15),
                  ),
                if (m.isVideo)
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(99)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 12),
                          if (m.formattedDuration.isNotEmpty) Text(m.formattedDuration, style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                if (m.hasSmilingFace && widget.group != PeopleGroupFilter.noPeople)
                  Positioned(
                    bottom: 4,
                    left: 4,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.52),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: const Icon(Icons.sentiment_satisfied_alt, size: 12, color: Colors.white),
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

class _SubGroupGridScreen extends StatefulWidget {
  final GalleryStore store;
  final String title;
  final String parentLabel;
  final List<String> initialIds;
  final ValueChanged<String> onAskAgent;

  const _SubGroupGridScreen({
    required this.store,
    required this.title,
    required this.parentLabel,
    required this.initialIds,
    required this.onAskAgent,
  });

  @override
  State<_SubGroupGridScreen> createState() => _SubGroupGridScreenState();
}

class _SubGroupGridScreenState extends State<_SubGroupGridScreen> {
  final Set<String> _selected = {};

  void _bulkTagPerson(List<String> ids) {
    if (ids.isEmpty) return;
    final newCtrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(18, 16, 18, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tag Person on ${ids.length} item${ids.length == 1 ? '' : 's'}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            if (widget.store.people.isNotEmpty) ...[
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final p in widget.store.people)
                    ActionChip(
                      avatar: const Icon(Icons.person_outline, size: 16),
                      label: Text(p.name),
                      onPressed: () {
                        widget.store.assignPersonToMediaIds(ids, p.id);
                        setState(_selected.clear);
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Tagged "${p.name}" on ${ids.length} item(s)'), behavior: SnackBarBehavior.floating),
                        );
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: newCtrl,
                    decoration: const InputDecoration(
                      labelText: 'New person name',
                      hintText: 'e.g. Mom, Rahul…',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () {
                    final name = newCtrl.text.trim();
                    if (name.isEmpty) return;
                    final firstMedia = widget.store.mediaById(ids.first);
                    final person = widget.store.createPerson(name, cover: firstMedia);
                    widget.store.assignPersonToMediaIds(ids, person.id);
                    setState(_selected.clear);
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Created "$name" & tagged ${ids.length} item(s)'), behavior: SnackBarBehavior.floating),
                    );
                  },
                  child: const Text('Add'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _createAlbumFrom(List<String> ids) {
    final ctrl = TextEditingController(text: '${widget.title} · ${widget.parentLabel}');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Album'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Album name', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final n = ctrl.text.trim();
              if (n.isEmpty) return;
              widget.store.createAlbum(n, 'From ${widget.parentLabel} → ${widget.title}', ids);
              setState(_selected.clear);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Created album "$n" (${ids.length} items)'), behavior: SnackBarBehavior.floating),
              );
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final items = widget.initialIds
            .map(widget.store.mediaById)
            .whereType<GalleryMedia>()
            .where((m) => !m.trashed && !m.archived)
            .toList();
        final activeIds = _selected.isNotEmpty ? _selected.toList() : items.map((m) => m.id).toList();

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_selected.isNotEmpty ? '${_selected.length} selected' : widget.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                Text('${widget.parentLabel} · ${PeopleSubcategorizer.countLabel(items)}', style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
              ],
            ),
            actions: [
              if (_selected.isNotEmpty)
                IconButton(
                  tooltip: 'Clear selection',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(_selected.clear),
                ),
              IconButton(
                tooltip: 'Tag Person',
                icon: const Icon(Icons.person_add_outlined, size: 20),
                onPressed: activeIds.isEmpty ? null : () => _bulkTagPerson(activeIds),
              ),
              IconButton(
                tooltip: 'Create Album',
                icon: const Icon(Icons.create_new_folder_outlined, size: 20),
                onPressed: activeIds.isEmpty ? null : () => _createAlbumFrom(activeIds),
              ),
              if (items.length >= 2)
                IconButton(
                  tooltip: 'Make Reel',
                  icon: const Icon(Icons.movie_creation_outlined, size: 20),
                  onPressed: () {
                    final pick = items.take(math.min(12, items.length)).toList();
                    final clips = [
                      for (var i = 0; i < pick.length; i++)
                        TimelineClip(
                          id: 'clip_${DateTime.now().microsecondsSinceEpoch}_$i',
                          media: pick[i],
                          startSec: 0,
                          endSec: pick[i].isVideo ? math.max(1.0, pick[i].durationSeconds.toDouble()) : 2.2,
                          sourceDurationSec: pick[i].isVideo ? math.max(1.0, pick[i].durationSeconds.toDouble()) : 2.2,
                          transitionId: i == 0 ? 'cut' : 'fade',
                          motion: pick[i].isVideo ? ClipMotion.none : ClipMotion.zoomIn,
                        ),
                    ];
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => VideoEditorScreen(
                          store: widget.store,
                          initialClips: clips,
                          aspectId: '9_16',
                          initialTitle: widget.title.toUpperCase(),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
          body: GridView.builder(
            padding: const EdgeInsets.all(8),
            itemCount: items.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 5,
              mainAxisSpacing: 5,
            ),
            itemBuilder: (_, i) {
              final m = items[i];
              final sel = _selected.contains(m.id);
              return GestureDetector(
                onLongPress: () => setState(() => sel ? _selected.remove(m.id) : _selected.add(m.id)),
                onTap: () {
                  if (_selected.isNotEmpty) {
                    setState(() => sel ? _selected.remove(m.id) : _selected.add(m.id));
                    return;
                  }
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PhotoDetailScreen(
                        store: widget.store,
                        mediaIds: items.map((e) => e.id).toList(),
                        initialIndex: i,
                        onAskAgent: widget.onAskAgent,
                      ),
                    ),
                  );
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      DGalleryMediaImage(media: m, thumbSize: 260),
                      if (m.isVideo)
                        Positioned(
                          right: 4,
                          bottom: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(99)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 12),
                                if (m.formattedDuration.isNotEmpty) Text(m.formattedDuration, style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ),
                      if (sel)
                        Container(
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.28),
                            border: Border.all(color: scheme.primary, width: 3),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          alignment: Alignment.topRight,
                          padding: const EdgeInsets.all(4),
                          child: CircleAvatar(
                            radius: 10,
                            backgroundColor: scheme.primary,
                            child: Icon(Icons.check, size: 13, color: scheme.onPrimary),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
