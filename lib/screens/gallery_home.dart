import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/gallery_models.dart';
import '../services/gallery_store.dart';
import '../widgets/agent_sheet.dart';
import '../widgets/photo_detail_screen.dart';
import '../widgets/photo_image.dart';
import '../widgets/world_map_card.dart';

class DGalleryHomeScreen extends StatefulWidget {
  final GalleryStore store;
  const DGalleryHomeScreen({super.key, required this.store});

  @override
  State<DGalleryHomeScreen> createState() => _DGalleryHomeScreenState();
}

class _DGalleryHomeScreenState extends State<DGalleryHomeScreen> {
  final _searchCtrl = TextEditingController();
  bool _showSearch = false;

  GalleryStore get store => widget.store;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openPhoto(String photoId, [List<String>? customPool]) {
    final pool = customPool ?? store.filteredPhotos.map((p) => p.id).toList();
    final idx = pool.indexOf(photoId);
    final finalPool = idx >= 0 ? pool : [photoId];
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PhotoDetailScreen(
          store: store,
          photoIds: finalPool,
          initialIndex: idx >= 0 ? idx : 0,
          onAskAgent: (prompt) => _openAgent(initialPrompt: prompt),
        ),
      ),
    );
  }

  void _openAgent({String? initialPrompt}) {
    AgentSheet.show(
      context,
      store: store,
      onInspectPhoto: (id) => _openPhoto(id, store.photos.map((p) => p.id).toList()),
      onRenamePerson: _showRenamePersonDialog,
      initialPrompt: initialPrompt,
    );
  }

  void _showImportSheet() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Pick from Gallery'),
                subtitle: const Text('Auto-tags time of day, season & category'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final added = await store.importFromDevice(ImageSource.gallery);
                  if (mounted && added != null) _snack('Imported "${added.title}"');
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Take a Photo'),
                subtitle: const Text('Capture & analyze immediately'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final added = await store.importFromDevice(ImageSource.camera);
                  if (mounted && added != null) _snack('Captured "${added.title}"');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showRenamePersonDialog(String personId) {
    final person = store.personById(personId);
    if (person == null) return;
    final ctrl = TextEditingController(text: person.unnamed ? '' : person.name);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Name Face Cluster'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipOval(
              child: SizedBox(
                width: 72,
                height: 72,
                child: DGalleryImage(path: person.avatarPath, isLocalFile: person.isLocalAvatar),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Full name',
                hintText: 'e.g. Kenji Sato',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) {
                store.renamePerson(personId, ctrl.text);
                Navigator.pop(ctx);
                _snack('Renamed face to "${ctrl.text.trim()}"');
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showCreateAlbumDialog([List<String> initialIds = const []]) {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Album'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Album name', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: descCtrl,
              decoration: const InputDecoration(labelText: 'Description (optional)', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (nameCtrl.text.trim().isNotEmpty) {
                store.createAlbum(nameCtrl.text, descCtrl.text, initialIds);
                Navigator.pop(ctx);
                _snack('Created album "${nameCtrl.text.trim()}"');
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        action: store.canUndo
            ? SnackBarAction(label: 'Undo', onPressed: () => store.undoLast())
            : null,
      ),
    );
  }

  String _appBarTitle() {
    switch (store.currentTab) {
      case 1:
        return 'People & Faces';
      case 2:
        return 'Places & Map';
      case 3:
        return 'Explore';
      case 4:
        return 'Albums & Library';
      default:
        if (store.filter.albumId != null) return store.albumById(store.filter.albumId!)?.name ?? 'Album';
        switch (store.section) {
          case LibrarySection.favorites:
            return 'Favorites';
          case LibrarySection.archive:
            return 'Archive';
          case LibrarySection.trash:
            return 'Trash';
          case LibrarySection.all:
            return 'DGallery';
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final isSelecting = store.selectedIds.isNotEmpty;
        final unnamedCount = store.people.where((p) => p.unnamed).length;

        return Scaffold(
          appBar: isSelecting
              ? AppBar(
                  leading: IconButton(icon: const Icon(Icons.close), onPressed: store.clearSelection),
                  title: Text('${store.selectedIds.length} selected'),
                  actions: [
                    IconButton(
                      tooltip: 'Favorite',
                      icon: const Icon(Icons.favorite_border),
                      onPressed: () {
                        store.bulkFavorite();
                        _snack('Added to Favorites');
                      },
                    ),
                    IconButton(
                      tooltip: 'New Album',
                      icon: const Icon(Icons.create_new_folder_outlined),
                      onPressed: () => _showCreateAlbumDialog(store.selectedIds.toList()),
                    ),
                    IconButton(
                      tooltip: 'Archive',
                      icon: const Icon(Icons.archive_outlined),
                      onPressed: () {
                        store.bulkArchive();
                        _snack('Updated Archive');
                      },
                    ),
                    IconButton(
                      tooltip: store.section == LibrarySection.trash ? 'Restore' : 'Trash',
                      icon: Icon(store.section == LibrarySection.trash ? Icons.restore_from_trash : Icons.delete_outline),
                      onPressed: () {
                        store.bulkTrash();
                        _snack('Updated selection');
                      },
                    ),
                  ],
                )
              : AppBar(
                  title: _showSearch
                      ? TextField(
                          controller: _searchCtrl,
                          autofocus: true,
                          decoration: const InputDecoration(
                            hintText: 'Search faces, places, objects, colors…',
                            border: InputBorder.none,
                          ),
                          onChanged: store.setSearch,
                          onSubmitted: (val) {
                            final q = val.trim();
                            if (RegExp(r'\b(rename|favorite|create|delete|trash|move|add|archive|tag|who|how many|when|where|summarize|stats|undo)\b', caseSensitive: false).hasMatch(q)) {
                              _searchCtrl.clear();
                              store.setSearch('');
                              setState(() => _showSearch = false);
                              _openAgent(initialPrompt: q);
                            }
                          },
                        )
                      : Row(
                          children: [
                            if (store.currentTab == 0 && store.section == LibrarySection.all && store.filter.albumId == null) ...[
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: scheme.primary,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(Icons.auto_awesome, color: scheme.onPrimary, size: 17),
                              ),
                              const SizedBox(width: 9),
                            ],
                            Flexible(
                              child: Text(
                                _appBarTitle(),
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                  actions: [
                    IconButton(
                      tooltip: _showSearch ? 'Close search' : 'Search',
                      icon: Icon(_showSearch ? Icons.close : Icons.search),
                      onPressed: () {
                        setState(() => _showSearch = !_showSearch);
                        if (!_showSearch) {
                          _searchCtrl.clear();
                          store.setSearch('');
                        }
                      },
                    ),
                    IconButton(
                      tooltip: 'Import photo',
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      onPressed: _showImportSheet,
                    ),
                    if (store.currentTab == 0)
                      PopupMenuButton<GallerySort>(
                        tooltip: 'Sort & grid',
                        icon: const Icon(Icons.tune),
                        onSelected: store.setSort,
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: GallerySort.newest, child: Text('Newest first')),
                          const PopupMenuItem(value: GallerySort.oldest, child: Text('Oldest first')),
                          const PopupMenuItem(value: GallerySort.quality, child: Text('Highest quality')),
                          const PopupMenuItem(value: GallerySort.title, child: Text('Title A–Z')),
                        ],
                      ),
                  ],
                ),
          body: IndexedStack(
            index: store.currentTab,
            children: [
              _PhotosTab(
                store: store,
                onOpenPhoto: _openPhoto,
                onShowImport: _showImportSheet,
              ),
              _PeopleTab(
                store: store,
                onRenamePerson: _showRenamePersonDialog,
                onAskAgent: (prompt) => _openAgent(initialPrompt: prompt),
              ),
              _PlacesTab(store: store),
              _ExploreTab(store: store),
              _AlbumsTab(
                store: store,
                onCreateAlbum: () => _showCreateAlbumDialog(),
                onSnack: _snack,
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _openAgent,
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Ask Agent'),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: store.currentTab,
            onDestinationSelected: store.setTab,
            destinations: [
              const NavigationDestination(icon: Icon(Icons.photo_library_outlined), selectedIcon: Icon(Icons.photo_library), label: 'Photos'),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: unnamedCount > 0,
                  label: Text('$unnamedCount'),
                  child: const Icon(Icons.people_outline),
                ),
                selectedIcon: const Icon(Icons.people),
                label: 'People',
              ),
              const NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'Places'),
              const NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore), label: 'Explore'),
              const NavigationDestination(icon: Icon(Icons.folder_outlined), selectedIcon: Icon(Icons.folder), label: 'Albums'),
            ],
          ),
        );
      },
    );
  }
}

// =========================================================================
// TAB 0: PHOTOS TIMELINE
// =========================================================================
class _PhotosTab extends StatelessWidget {
  final GalleryStore store;
  final void Function(String id, [List<String>? pool]) onOpenPhoto;
  final VoidCallback onShowImport;

  const _PhotosTab({required this.store, required this.onOpenPhoto, required this.onShowImport});

  List<String> _buildActiveChipLabels() {
    final f = store.filter;
    final list = <String>[];
    if (f.personId != null) list.add('Face: ${store.personById(f.personId!)?.name ?? 'Person'}');
    if (f.personIds != null && f.personIds!.isNotEmpty) {
      list.add('Together: ${f.personIds!.map((id) => store.personById(id)?.name.split(' ').first ?? id).join(' & ')}');
    }
    if (f.place != null) list.add('Place: ${f.place}');
    if (f.country != null) list.add('Country: ${f.country}');
    if (f.timeOfDay != null) list.add('Time: ${f.timeOfDay}');
    if (f.season != null) list.add('Season: ${f.season}');
    if (f.monthLabel != null) list.add(f.monthLabel!);
    if (f.scene != null) list.add('Scene: ${f.scene}');
    if (f.object != null) list.add('Object: ${f.object}');
    if (f.mood != null) list.add('Mood: ${f.mood}');
    if (f.colorFamily != null) list.add('Color: ${f.colorFamily}');
    if (f.category != null) list.add('Type: ${f.category}');
    if (f.qualityFlag != null) list.add('Quality: ${f.qualityFlag}');
    if (f.camera != null) list.add(f.camera!);
    if (f.photoIds != null) list.add(f.label ?? 'Agent selection (${f.photoIds!.length})');
    if (store.searchQuery.trim().isNotEmpty) list.add('"${store.searchQuery.trim()}"');
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final list = store.filteredPhotos;
    final chips = _buildActiveChipLabels();
    final scheme = Theme.of(context).colorScheme;
    final crossCount = store.compactGrid ? 3 : 2;
    final poolIds = list.map((p) => p.id).toList();

    return Column(
      children: [
        // Active filter chips + trash actions + density toggle
        if (chips.isNotEmpty || store.section != LibrarySection.all || store.filter.albumId != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4))),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (store.section == LibrarySection.trash && list.isNotEmpty) ...[
                  FilledButton.tonalIcon(
                    onPressed: store.restoreAllTrash,
                    icon: const Icon(Icons.restore_from_trash, size: 16),
                    label: const Text('Restore All', style: TextStyle(fontSize: 12)),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: store.emptyTrash,
                    icon: const Icon(Icons.delete_forever, size: 16),
                    label: const Text('Empty', style: TextStyle(fontSize: 12)),
                  ),
                ],
                for (final label in chips)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(label, style: const TextStyle(fontSize: 12)),
                    backgroundColor: scheme.primaryContainer.withValues(alpha: 0.65),
                  ),
                TextButton(
                  onPressed: store.clearFilters,
                  child: const Text('Clear all', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),

        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.photo_library_outlined, size: 48, color: scheme.onSurfaceVariant),
                        const SizedBox(height: 12),
                        Text('No photos match this view', style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text(
                          'Try clearing filters, importing from your phone, or asking DGallery Agent.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          children: [
                            if (!store.filter.isEmpty || store.searchQuery.isNotEmpty)
                              FilledButton(onPressed: store.clearFilters, child: const Text('Clear filters')),
                            OutlinedButton.icon(onPressed: onShowImport, icon: const Icon(Icons.add), label: const Text('Import')),
                          ],
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 92),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${list.length} ${list.length == 1 ? 'photo' : 'photos'}',
                          style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: store.compactGrid ? 'Standard grid' : 'Compact grid',
                          icon: Icon(store.compactGrid ? Icons.grid_view : Icons.view_module, size: 20),
                          onPressed: store.toggleGridDensity,
                        ),
                      ],
                    ),
                    ..._buildGroupedSections(context, list, crossCount, poolIds),
                  ],
                ),
        ),
      ],
    );
  }

  List<Widget> _buildGroupedSections(BuildContext context, List<GalleryPhoto> list, int cols, List<String> poolIds) {
    if (store.sort == GallerySort.newest || store.sort == GallerySort.oldest) {
      final groups = <String, List<GalleryPhoto>>{};
      for (final p in list) {
        final key = GalleryStore.formatMonthYear(p.date);
        groups.putIfAbsent(key, () => []).add(p);
      }
      return groups.entries.expand((entry) => [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 12, 2, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(entry.key, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              Text('${entry.value.length}', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ],
          ),
        ),
        _PhotoGrid(store: store, photos: entry.value, crossAxisCount: cols, poolIds: poolIds, onOpenPhoto: onOpenPhoto),
      ]).toList();
    }
    return [_PhotoGrid(store: store, photos: list, crossAxisCount: cols, poolIds: poolIds, onOpenPhoto: onOpenPhoto)];
  }
}

class _PhotoGrid extends StatelessWidget {
  final GalleryStore store;
  final List<GalleryPhoto> photos;
  final int crossAxisCount;
  final List<String> poolIds;
  final void Function(String id, [List<String>? pool]) onOpenPhoto;

  const _PhotoGrid({
    required this.store,
    required this.photos,
    required this.crossAxisCount,
    required this.poolIds,
    required this.onOpenPhoto,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: photos.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: crossAxisCount == 3 ? 1.0 : 0.92,
      ),
      itemBuilder: (_, i) {
        final p = photos[i];
        final selected = store.selectedIds.contains(p.id);
        final inSelectMode = store.selectedIds.isNotEmpty;
        return GestureDetector(
          onTap: () => inSelectMode ? store.toggleSelect(p.id) : onOpenPhoto(p.id, poolIds),
          onLongPress: () => store.toggleSelect(p.id),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              fit: StackFit.expand,
              children: [
                DGalleryImage(path: p.path, isLocalFile: p.isLocalFile),
                if (selected)
                  Container(
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.28),
                      border: Border.all(color: scheme.primary, width: 3),
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(8, 22, 8, 7),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [Color(0xC8000000), Colors.transparent],
                      ),
                    ),
                    child: crossAxisCount == 3
                        ? const SizedBox.shrink()
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                              Text(
                                p.place.city,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white70, fontSize: 11),
                              ),
                            ],
                          ),
                  ),
                ),
                if (p.favorite)
                  const Positioned(
                    top: 7,
                    right: 7,
                    child: Icon(Icons.favorite, color: Color(0xFFFF5C7A), size: 18),
                  ),
                if (selected)
                  Positioned(
                    top: 7,
                    left: 7,
                    child: CircleAvatar(
                      radius: 11,
                      backgroundColor: scheme.primary,
                      child: Icon(Icons.check, color: scheme.onPrimary, size: 14),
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

// =========================================================================
// TAB 1: PEOPLE & FACES
// =========================================================================
class _PeopleTab extends StatelessWidget {
  final GalleryStore store;
  final ValueChanged<String> onRenamePerson;
  final ValueChanged<String> onAskAgent;

  const _PeopleTab({required this.store, required this.onRenamePerson, required this.onAskAgent});

  @override
  Widget build(BuildContext context) {
    final active = store.activePhotos;
    final scheme = Theme.of(context).colorScheme;

    // Co-appearances
    final pairs = <String, int>{};
    for (final p in active) {
      final ids = p.faces.map((f) => f.personId).toSet().toList()..sort();
      for (var i = 0; i < ids.length; i++) {
        for (var j = i + 1; j < ids.length; j++) {
          final k = '${ids[i]}|${ids[j]}';
          pairs[k] = (pairs[k] ?? 0) + 1;
        }
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
      children: [
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: store.people.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.88,
          ),
          itemBuilder: (_, i) {
            final person = store.people[i];
            final count = active.where((ph) => ph.faces.any((f) => f.personId == person.id)).length;
            return Card(
              elevation: 0,
              color: scheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: person.unnamed ? Colors.amber : scheme.outlineVariant.withValues(alpha: 0.6)),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => store.applyFilter(ActiveFilter(personId: person.id)),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ClipOval(
                        child: SizedBox(
                          width: 78,
                          height: 78,
                          child: DGalleryImage(path: person.avatarPath, isLocalFile: person.isLocalAvatar),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(person.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('$count ${count == 1 ? 'photo' : 'photos'}', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                      const SizedBox(height: 6),
                      if (person.unnamed)
                        FilledButton.tonal(
                          style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                          onPressed: () => onRenamePerson(person.id),
                          child: const Text('Name face', style: TextStyle(fontSize: 12)),
                        )
                      else
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Rename',
                              icon: const Icon(Icons.edit_outlined, size: 17),
                              onPressed: () => onRenamePerson(person.id),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Ask Agent',
                              icon: const Icon(Icons.auto_awesome, size: 17),
                              onPressed: () => onAskAgent('Tell me about photos with ${person.name}'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 22),
        Text('Appears Together', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: pairs.entries.map((e) {
            final ids = e.key.split('|');
            final pa = store.personById(ids[0]);
            final pb = store.personById(ids[1]);
            if (pa == null || pb == null) return const SizedBox.shrink();
            return ActionChip(
              label: Text('${pa.name.split(' ').first} & ${pb.name.split(' ').first} · ${e.value}'),
              onPressed: () => store.applyFilter(ActiveFilter(personIds: ids)),
            );
          }).toList(),
        ),
      ],
    );
  }
}

// =========================================================================
// TAB 2: PLACES & MAP
// =========================================================================
class _PlacesTab extends StatelessWidget {
  final GalleryStore store;
  const _PlacesTab({required this.store});

  @override
  Widget build(BuildContext context) {
    final active = store.activePhotos;
    final placeMap = <String, List<GalleryPhoto>>{};
    for (final p in active) {
      final k = '${p.place.city}, ${p.place.country}';
      placeMap.putIfAbsent(k, () => []).add(p);
    }
    final sorted = placeMap.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length));
    final pins = sorted
        .map((e) => MapPinData(
              city: e.value.first.place.city,
              country: e.value.first.place.country,
              mapX: e.value.first.place.mapX,
              mapY: e.value.first.place.mapY,
              count: e.value.length,
            ))
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
      children: [
        WorldMapCard(
          pins: pins,
          onCityTap: (city) => store.applyFilter(ActiveFilter(place: city)),
        ),
        const SizedBox(height: 18),
        Text('Cities & Destinations', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: sorted.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.15,
          ),
          itemBuilder: (_, i) {
            final photos = sorted[i].value;
            final first = photos.first;
            return GestureDetector(
              onTap: () => store.applyFilter(ActiveFilter(place: first.place.city)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DGalleryImage(path: first.path, isLocalFile: first.isLocalFile),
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
                          Text(first.place.city, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
                          Text('${first.place.country} · ${photos.length}', style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

// =========================================================================
// TAB 3: EXPLORE (TIME, MOMENTS & AI CATEGORIES)
// =========================================================================
class _ExploreTab extends StatelessWidget {
  final GalleryStore store;
  const _ExploreTab({required this.store});

  Map<String, List<GalleryPhoto>> _tally(List<GalleryPhoto> list, List<String> Function(GalleryPhoto) fn) {
    final map = <String, List<GalleryPhoto>>{};
    for (final p in list) {
      for (final key in fn(p)) {
        map.putIfAbsent(key, () => []).add(p);
      }
    }
    final entries = map.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length));
    return Map.fromEntries(entries);
  }

  @override
  Widget build(BuildContext context) {
    final active = store.activePhotos;
    final scheme = Theme.of(context).colorScheme;
    final timeCounts = _tally(active, (p) => [p.timeOfDay]);
    final seasons = _tally(active, (p) => [p.season]);
    final colors = _tally(active, (p) => [p.colorFamily]);
    final cats = _tally(active, (p) => [p.category]);
    final scenes = _tally(active, (p) => [p.scene]);
    final moods = _tally(active, (p) => [p.mood]);
    final objects = _tally(active, (p) => p.objects);
    final cameras = _tally(active, (p) => [p.exif.camera]);

    final swatchHex = {
      'Warm Amber': '#b97a45',
      'Ocean Blue': '#4d8ec7',
      'Forest Green': '#4e8a6b',
      'Coral Sunset': '#d17c6e',
      'Neutral Linen': '#b8afa1',
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
      children: [
        // Time of Day
        Text('Time of Day', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: timeCounts.entries
              .map((e) => ActionChip(
                    label: Text('${e.key} · ${e.value.length}'),
                    onPressed: () => store.applyFilter(ActiveFilter(timeOfDay: e.key)),
                  ))
              .toList(),
        ),
        const SizedBox(height: 18),

        // Seasons
        Text('Seasons', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: seasons.entries
              .map((e) => ActionChip(
                    label: Text('${e.key} · ${e.value.length}'),
                    onPressed: () => store.applyFilter(ActiveFilter(season: e.key)),
                  ))
              .toList(),
        ),
        const SizedBox(height: 18),

        // Dominant Colors
        Text('Color Palettes', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: colors.entries
              .map((e) => ActionChip(
                    avatar: CircleAvatar(
                      backgroundColor: parseHexColor(swatchHex[e.key] ?? e.value.first.palette.first),
                      radius: 8,
                    ),
                    label: Text('${e.key} · ${e.value.length}'),
                    onPressed: () => store.applyFilter(ActiveFilter(colorFamily: e.key)),
                  ))
              .toList(),
        ),
        const SizedBox(height: 18),

        // Media Types
        Text('Categories', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        SizedBox(
          height: 100,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: cats.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final e = cats.entries.elementAt(i);
              return GestureDetector(
                onTap: () => store.applyFilter(ActiveFilter(category: e.key)),
                child: SizedBox(
                  width: 112,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        DGalleryImage(path: e.value.first.path, isLocalFile: e.value.first.isLocalFile),
                        Container(color: Colors.black.withValues(alpha: 0.36)),
                        Center(
                          child: Text(
                            '${e.key}\n${e.value.length}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 18),

        // Scenes
        Text('Scenes', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: scenes.entries
              .map((e) => ActionChip(
                    label: Text('${e.key} · ${e.value.length}'),
                    onPressed: () => store.applyFilter(ActiveFilter(scene: e.key)),
                  ))
              .toList(),
        ),
        const SizedBox(height: 18),

        // Moods
        Text('Mood & Vibe', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: moods.entries
              .map((e) => ActionChip(
                    label: Text('${e.key} · ${e.value.length}'),
                    onPressed: () => store.applyFilter(ActiveFilter(mood: e.key)),
                  ))
              .toList(),
        ),
        const SizedBox(height: 18),

        // Detected Objects
        Text('Detected Objects', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: objects.entries
              .map((e) => ActionChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(e.key, style: const TextStyle(fontSize: 12)),
                    backgroundColor: scheme.surfaceContainerLow,
                    onPressed: () => store.applyFilter(ActiveFilter(object: e.key)),
                  ))
              .toList(),
        ),
        const SizedBox(height: 18),

        // Cameras
        Text('Cameras & Devices', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: cameras.entries
              .map((e) => ActionChip(
                    avatar: const Icon(Icons.camera_alt_outlined, size: 15),
                    label: Text('${e.key} · ${e.value.length}'),
                    onPressed: () => store.applyFilter(ActiveFilter(camera: e.key)),
                  ))
              .toList(),
        ),
      ],
    );
  }
}

// =========================================================================
// TAB 4: ALBUMS & LIBRARY
// =========================================================================
class _AlbumsTab extends StatelessWidget {
  final GalleryStore store;
  final VoidCallback onCreateAlbum;
  final ValueChanged<String> onSnack;

  const _AlbumsTab({required this.store, required this.onCreateAlbum, required this.onSnack});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final favCount = store.activePhotos.where((p) => p.favorite).length;
    final archCount = store.photos.where((p) => p.archived && !p.trashed).length;
    final trashCount = store.photos.where((p) => p.trashed).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
      children: [
        // Quick Library Shortcuts
        Row(
          children: [
            _ShortcutCard(
              icon: Icons.favorite_outline,
              label: 'Favorites',
              count: favCount,
              onTap: () => store.openSection(LibrarySection.favorites),
            ),
            const SizedBox(width: 8),
            _ShortcutCard(
              icon: Icons.archive_outlined,
              label: 'Archive',
              count: archCount,
              onTap: () => store.openSection(LibrarySection.archive),
            ),
            const SizedBox(width: 8),
            _ShortcutCard(
              icon: Icons.delete_outline,
              label: 'Trash',
              count: trashCount,
              onTap: () => store.openSection(LibrarySection.trash),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Albums (${store.albums.length})', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            TextButton.icon(
              onPressed: onCreateAlbum,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('New Album'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: store.albums.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 0.92,
          ),
          itemBuilder: (_, i) {
            final alb = store.albums[i];
            final members = alb.photoIds.map(store.photoById).whereType<GalleryPhoto>().where((p) => !p.trashed).toList();
            return Card(
              elevation: 0,
              clipBehavior: Clip.antiAlias,
              color: scheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.55)),
              ),
              child: InkWell(
                onTap: () => store.applyFilter(ActiveFilter(albumId: alb.id)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: members.isNotEmpty
                          ? SizedBox.expand(child: DGalleryImage(path: members.first.path, isLocalFile: members.first.isLocalFile))
                          : Container(
                              color: scheme.surfaceContainerHighest,
                              alignment: Alignment.center,
                              child: Icon(Icons.photo_album_outlined, color: scheme.onSurfaceVariant),
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(alb.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                Text('${members.length} photos', style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
                              ],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.close, size: 16, color: scheme.onSurfaceVariant),
                            onPressed: () {
                              store.deleteAlbum(alb.id);
                              onSnack('Deleted album "${alb.name}"');
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: () {
            store.resetDemoData();
            onSnack('Demo library restored');
          },
          icon: const Icon(Icons.restart_alt),
          label: const Text('Reset Demo Library'),
        ),
      ],
    );
  }
}

class _ShortcutCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final VoidCallback onTap;

  const _ShortcutCard({required this.icon, required this.label, required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Card(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            child: Column(
              children: [
                Icon(icon, color: scheme.primary, size: 22),
                const SizedBox(height: 4),
                Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                Text('$count', style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
