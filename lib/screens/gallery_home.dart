import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/gallery_models.dart';
import '../services/face_recognition_service.dart';
import '../services/gallery_store.dart';
import '../services/people_subcategorizer.dart';
import '../services/smart_category_service.dart';
import '../widgets/agent_sheet.dart';
import '../widgets/background_scan_sheet.dart';
import '../widgets/face_avatar.dart';
import '../widgets/photo_detail_screen.dart';
import '../widgets/photo_image.dart';
import '../widgets/world_map_card.dart';
import 'people_group_detail_screen.dart';
import 'person_detail_screen.dart';
import 'smart_categories_screen.dart';
import 'studio_tab.dart';

class DGalleryHomeScreen extends StatefulWidget {
  final GalleryStore store;
  const DGalleryHomeScreen({super.key, required this.store});

  @override
  State<DGalleryHomeScreen> createState() => _DGalleryHomeScreenState();
}

class _DGalleryHomeScreenState extends State<DGalleryHomeScreen> with WidgetsBindingObserver {
  final _searchCtrl = TextEditingController();
  bool _showSearch = false;

  GalleryStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      store.reloadBackgroundProgress();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openMedia(String id, [List<String>? customPool]) {
    final pool = customPool ?? store.filteredItems.map((m) => m.id).toList();
    final idx = pool.indexOf(id);
    final finalPool = idx >= 0 ? pool : [id];
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PhotoDetailScreen(
          store: store,
          mediaIds: finalPool,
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
      onInspectMedia: (id) => _openMedia(id, store.items.map((m) => m.id).toList()),
      initialPrompt: initialPrompt,
    );
  }

  void _showImportSheet() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Pick Photo'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final added = await store.importFromPicker(isVideo: false, source: ImageSource.gallery);
                  if (mounted && added != null) _snack('Added "${added.title}"');
                },
              ),
              ListTile(
                leading: const Icon(Icons.video_library_outlined),
                title: const Text('Pick Video'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final added = await store.importFromPicker(isVideo: true, source: ImageSource.gallery);
                  if (mounted && added != null) _snack('Added video "${added.title}"');
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Take Photo'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final added = await store.importFromPicker(isVideo: false, source: ImageSource.camera);
                  if (mounted && added != null) _snack('Captured "${added.title}"');
                },
              ),
              ListTile(
                leading: const Icon(Icons.videocam_outlined),
                title: const Text('Record Video'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final added = await store.importFromPicker(isVideo: true, source: ImageSource.camera);
                  if (mounted && added != null) _snack('Recorded "${added.title}"');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddOrRenamePersonDialog({PersonCluster? existing}) {
    final ctrl = TextEditingController(text: existing?.name ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Add Person' : 'Rename Person'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Name',
            hintText: 'e.g. Mom, Rahul, Maya',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final name = ctrl.text.trim();
              if (name.isNotEmpty) {
                if (existing == null) {
                  store.createPerson(name);
                  _snack('Added "$name"');
                } else {
                  store.renamePerson(existing.id, name);
                  _snack('Renamed to "$name"');
                }
                Navigator.pop(ctx);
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
            TextField(controller: nameCtrl, autofocus: true, decoration: const InputDecoration(labelText: 'Album name', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Description (optional)', border: OutlineInputBorder())),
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

  Future<void> _confirmDeleteTrashFromDevice(List<GalleryMedia> trashed) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete from device?'),
        content: Text('This will ask your phone to permanently delete ${trashed.length} item(s) from internal storage.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final count = await store.deletePermanentlyFromDevice(trashed.map((e) => e.id).toList());
      if (mounted) _snack('Deleted $count item(s) from device');
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        action: store.canUndo ? SnackBarAction(label: 'Undo', onPressed: () => store.undoLast()) : null,
      ),
    );
  }

  String _appBarTitle() {
    switch (store.currentTab) {
      case 1:
        return 'People';
      case 2:
        return 'Studio & Templates';
      case 3:
        return 'Places & Map';
      case 4:
        return 'Albums';
      default:
        if (store.filter.albumId != null) return store.albumById(store.filter.albumId!)?.name ?? 'Album';
        if (store.filter.city != null) return store.filter.city!;
        if (store.filter.deviceAlbum != null) return store.filter.deviceAlbum!;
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

  void _openExploreSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        expand: false,
        builder: (_, sc) => Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('Explore Categories', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            Expanded(child: _ExploreTab(store: store, onPicked: () => Navigator.pop(ctx))),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final isSelecting = store.selectedIds.isNotEmpty;

        return Scaffold(
          appBar: isSelecting
              ? AppBar(
                  leading: IconButton(icon: const Icon(Icons.close), onPressed: store.clearSelection),
                  title: Text('${store.selectedIds.length} selected'),
                  actions: [
                    IconButton(tooltip: 'Favorite', icon: const Icon(Icons.favorite_border), onPressed: () { store.bulkFavorite(); _snack('Added to Favorites'); }),
                    IconButton(tooltip: 'New Album', icon: const Icon(Icons.create_new_folder_outlined), onPressed: () => _showCreateAlbumDialog(store.selectedIds.toList())),
                    IconButton(tooltip: 'Archive', icon: const Icon(Icons.archive_outlined), onPressed: () { store.bulkArchive(); _snack('Updated Archive'); }),
                    IconButton(
                      tooltip: store.section == LibrarySection.trash ? 'Restore' : 'Trash',
                      icon: Icon(store.section == LibrarySection.trash ? Icons.restore_from_trash : Icons.delete_outline),
                      onPressed: () { store.bulkTrash(); _snack('Updated selection'); },
                    ),
                  ],
                )
              : AppBar(
                  title: _showSearch
                      ? TextField(
                          controller: _searchCtrl,
                          autofocus: true,
                          decoration: const InputDecoration(hintText: 'Search photos, videos, people, cities…', border: InputBorder.none),
                          onChanged: store.setSearch,
                          onSubmitted: (val) {
                            final q = val.trim();
                            if (RegExp(r'\b(show|favorite|create|delete|trash|tag|how many|summarize|scan|rescan|undo|studio|template)\b', caseSensitive: false).hasMatch(q)) {
                              _searchCtrl.clear();
                              store.setSearch('');
                              setState(() => _showSearch = false);
                              _openAgent(initialPrompt: q);
                            }
                          },
                        )
                      : Row(
                          children: [
                            if (store.currentTab == 0 && store.section == LibrarySection.all && store.filter.albumId == null && store.filter.deviceAlbum == null && store.filter.city == null) ...[
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(9)),
                                child: Icon(Icons.auto_awesome, color: scheme.onPrimary, size: 17),
                              ),
                              const SizedBox(width: 9),
                            ],
                            Flexible(child: Text(_appBarTitle(), overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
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
                    IconButton(tooltip: 'Categories', icon: const Icon(Icons.tune_rounded), onPressed: _openExploreSheet),
                    IconButton(tooltip: 'Add / Capture', icon: const Icon(Icons.add_photo_alternate_outlined), onPressed: _showImportSheet),
                  ],
                ),
          body: store.permissionState == PermissionState.denied && store.items.isEmpty
              ? _PermissionDeniedView(
                  onGrant: () => store.scanDeviceMedia(requestPermission: true),
                  onSettings: store.openAppSettings,
                  onPick: _showImportSheet,
                )
              : IndexedStack(
                  index: store.currentTab,
                  children: [
                    _LibraryTab(store: store, onOpenMedia: _openMedia, onShowImport: _showImportSheet, onDeletePermanent: _confirmDeleteTrashFromDevice),
                    _PeopleTab(
                      store: store,
                      onAddPerson: () => _showAddOrRenamePersonDialog(),
                      onRenamePerson: (p) => _showAddOrRenamePersonDialog(existing: p),
                      onAskAgent: (prompt) => _openAgent(initialPrompt: prompt),
                    ),
                    StudioTab(store: store),
                    _PlacesTab(store: store),
                    _AlbumsTab(store: store, onCreateAlbum: () => _showCreateAlbumDialog(), onSnack: _snack),
                  ],
                ),
          floatingActionButton: FloatingActionButton.extended(onPressed: _openAgent, icon: const Icon(Icons.auto_awesome), label: const Text('Ask Agent')),
          bottomNavigationBar: NavigationBar(
            selectedIndex: store.currentTab,
            onDestinationSelected: store.setTab,
            destinations: const [
              NavigationDestination(icon: Icon(Icons.photo_library_outlined), selectedIcon: Icon(Icons.photo_library), label: 'Library'),
              NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'People'),
              NavigationDestination(icon: Icon(Icons.movie_creation_outlined), selectedIcon: Icon(Icons.movie_creation), label: 'Studio'),
              NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'Places'),
              NavigationDestination(icon: Icon(Icons.folder_outlined), selectedIcon: Icon(Icons.folder), label: 'Albums'),
            ],
          ),
        );
      },
    );
  }
}

class _PermissionDeniedView extends StatelessWidget {
  final VoidCallback onGrant;
  final VoidCallback onSettings;
  final VoidCallback onPick;

  const _PermissionDeniedView({required this.onGrant, required this.onSettings, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: scheme.primary.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(22)),
              child: Icon(Icons.perm_media_outlined, size: 36, color: scheme.primary),
            ),
            const SizedBox(height: 18),
            Text('Access Your Photos & Videos', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              'DGallery uses your phone\'s real internal images and videos, auto-detects Single, Two-Person & Group photos offline, and maps GPS locations.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
            ),
            const SizedBox(height: 22),
            SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: onGrant, icon: const Icon(Icons.lock_open_rounded), label: const Text('Grant Access'))),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              alignment: WrapAlignment.center,
              children: [
                TextButton(onPressed: onSettings, child: const Text('Open App Settings')),
                TextButton(onPressed: onPick, child: const Text('Pick Manually')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// TAB 0: LIBRARY
// =========================================================================
class _LibraryTab extends StatelessWidget {
  final GalleryStore store;
  final void Function(String id, [List<String>? pool]) onOpenMedia;
  final VoidCallback onShowImport;
  final Future<void> Function(List<GalleryMedia> trashed) onDeletePermanent;

  const _LibraryTab({required this.store, required this.onOpenMedia, required this.onShowImport, required this.onDeletePermanent});

  static String _groupLabel(PeopleGroupFilter g) {
    switch (g) {
      case PeopleGroupFilter.allWithPeople:
        return 'With People';
      case PeopleGroupFilter.single:
        return 'Single Photos (1)';
      case PeopleGroupFilter.twoPeople:
        return 'Two-Person (2)';
      case PeopleGroupFilter.group:
        return 'Group Photos (3+)';
      case PeopleGroupFilter.smiling:
        return 'Smiling';
      case PeopleGroupFilter.noPeople:
        return 'No People';
    }
  }

  List<String> _buildChipLabels() {
    final f = store.filter;
    final list = <String>[];
    if (f.peopleGroup != null) list.add(_groupLabel(f.peopleGroup!));
    if (f.personId != null) list.add('Person: ${store.personById(f.personId!)?.name ?? 'Person'}');
    if (f.city != null) list.add('Place: ${f.city}');
    if (f.deviceAlbum != null) list.add('Folder: ${f.deviceAlbum}');
    if (f.timeOfDay != null) list.add('Time: ${f.timeOfDay}');
    if (f.season != null) list.add('Season: ${f.season}');
    if (f.year != null) list.add('Year: ${f.year}');
    if (f.category != null) list.add(f.category!);
    if (f.smartCategory != null) list.add(SmartCategoryCatalog.labelFor(f.smartCategory!));
    if (f.orientation != null) list.add(f.orientation!);
    if (f.tag != null) list.add('#${f.tag}');
    if (f.gpsOnly == true) list.add('GPS-tagged');
    if (f.mediaIds != null) list.add(f.label ?? 'Agent result (${f.mediaIds!.length})');
    if (store.searchQuery.trim().isNotEmpty) list.add('"${store.searchQuery.trim()}"');
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final list = store.filteredItems;
    final chips = _buildChipLabels();
    final scheme = Theme.of(context).colorScheme;
    final cols = store.compactGrid ? 3 : 2;
    final poolIds = list.map((m) => m.id).toList();
    final totalActive = store.activeItems.length;
    final totalVideos = store.activeItems.where((m) => m.isVideo).length;
    final totalPhotos = totalActive - totalVideos;
    final smartSummaries = store.smartCategorySummaries;

    if (store.isScanning && store.items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 14),
            Text('Scanning device images & videos…', style: TextStyle(color: scheme.onSurfaceVariant)),
          ],
        ),
      );
    }

    return Column(
      children: [
        // Live background AI scan banner
        if (store.isAnalyzingFaces || store.isResolvingLocations || store.isScanningCategories)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            color: scheme.primaryContainer.withValues(alpha: 0.4),
            child: Row(
              children: [
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    store.isScanningCategories
                        ? 'Categorizing QR, Docs, Aadhaar & scenes… ${store.smartDone}/${store.smartTotal}'
                        : store.isResolvingLocations
                            ? 'Resolving photo GPS locations… ${store.locDone}/${store.locTotal}'
                            : 'Categorizing faces (Solo / Duo / Group)… ${store.faceDone}/${store.faceTotal}',
                    style: TextStyle(fontSize: 12, color: scheme.onPrimaryContainer),
                  ),
                ),
              ],
            ),
          ),

        if (store.section == LibrarySection.all)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(label: Text('All ($totalActive)'), selected: store.mediaTypeFilter == MediaTypeFilter.all, onSelected: (_) => store.setMediaTypeFilter(MediaTypeFilter.all)),
                  const SizedBox(width: 8),
                  ChoiceChip(label: Text('Photos ($totalPhotos)'), selected: store.mediaTypeFilter == MediaTypeFilter.photos, onSelected: (_) => store.setMediaTypeFilter(MediaTypeFilter.photos)),
                  const SizedBox(width: 8),
                  ChoiceChip(label: Text('Videos ($totalVideos)'), selected: store.mediaTypeFilter == MediaTypeFilter.videos, onSelected: (_) => store.setMediaTypeFilter(MediaTypeFilter.videos)),
                  const SizedBox(width: 10),
                  ActionChip(
                    avatar: const Icon(Icons.auto_awesome_mosaic_outlined, size: 16),
                    label: Text(smartSummaries.isEmpty ? 'Auto-Categorize' : 'Smart (${smartSummaries.length})'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => SmartCategoriesScreen(store: store)),
                    ),
                  ),
                  for (final s in smartSummaries.take(8)) ...[
                    const SizedBox(width: 6),
                    ChoiceChip(
                      avatar: Icon(s.meta.icon, size: 15, color: store.filter.smartCategory == s.meta.id ? scheme.onPrimaryContainer : s.meta.color),
                      label: Text('${s.meta.shortLabel} (${s.count})'),
                      selected: store.filter.smartCategory == s.meta.id,
                      onSelected: (sel) => store.applyFilter(
                        sel ? ActiveFilter(smartCategory: s.meta.id) : const ActiveFilter(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

        if (chips.isNotEmpty || store.section != LibrarySection.all || store.filter.albumId != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4)))),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (store.section == LibrarySection.trash && list.isNotEmpty) ...[
                  FilledButton.tonalIcon(onPressed: store.restoreAllTrash, icon: const Icon(Icons.restore_from_trash, size: 16), label: const Text('Restore All', style: TextStyle(fontSize: 12))),
                  FilledButton.tonalIcon(onPressed: () => onDeletePermanent(list), icon: Icon(Icons.delete_forever, size: 16, color: scheme.error), label: Text('Delete from Device', style: TextStyle(fontSize: 12, color: scheme.error))),
                ],
                for (final label in chips)
                  Chip(visualDensity: VisualDensity.compact, label: Text(label, style: const TextStyle(fontSize: 12)), backgroundColor: scheme.primaryContainer.withValues(alpha: 0.65)),
                TextButton(onPressed: store.clearFilters, child: const Text('Clear all', style: TextStyle(fontSize: 12))),
              ],
            ),
          ),

        Expanded(
          child: RefreshIndicator(
            onRefresh: () => store.scanDeviceMedia(requestPermission: false),
            child: list.isEmpty
                ? ListView(
                    children: [
                      const SizedBox(height: 110),
                      Icon(Icons.photo_library_outlined, size: 52, color: scheme.onSurfaceVariant),
                      const SizedBox(height: 12),
                      Center(child: Text(store.items.isEmpty ? 'No photos or videos found' : 'No items match your filter', style: Theme.of(context).textTheme.titleMedium)),
                      const SizedBox(height: 14),
                      Center(
                        child: Wrap(
                          spacing: 8,
                          children: [
                            if (!store.filter.isEmpty || store.searchQuery.isNotEmpty || store.mediaTypeFilter != MediaTypeFilter.all)
                              FilledButton(onPressed: store.clearFilters, child: const Text('Clear filters')),
                            OutlinedButton.icon(onPressed: () => store.scanDeviceMedia(requestPermission: true), icon: const Icon(Icons.refresh), label: const Text('Rescan')),
                            OutlinedButton.icon(onPressed: onShowImport, icon: const Icon(Icons.add), label: const Text('Pick Media')),
                          ],
                        ),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 92),
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('${list.length} ${list.length == 1 ? 'item' : 'items'}', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: store.compactGrid ? 'Standard grid' : 'Compact grid',
                            icon: Icon(store.compactGrid ? Icons.grid_view : Icons.view_module, size: 20),
                            onPressed: store.toggleGridDensity,
                          ),
                        ],
                      ),
                      ..._buildSections(context, list, cols, poolIds),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildSections(BuildContext context, List<GalleryMedia> list, int cols, List<String> poolIds) {
    if (store.sort == GallerySort.newest || store.sort == GallerySort.oldest) {
      final groups = <String, List<GalleryMedia>>{};
      for (final m in list) {
        final key = GalleryStore.formatMonthYear(m.date);
        groups.putIfAbsent(key, () => []).add(m);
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
        _MediaGrid(store: store, items: entry.value, crossAxisCount: cols, poolIds: poolIds, onOpenMedia: onOpenMedia),
      ]).toList();
    }
    return [_MediaGrid(store: store, items: list, crossAxisCount: cols, poolIds: poolIds, onOpenMedia: onOpenMedia)];
  }
}

class _MediaGrid extends StatelessWidget {
  final GalleryStore store;
  final List<GalleryMedia> items;
  final int crossAxisCount;
  final List<String> poolIds;
  final void Function(String id, [List<String>? pool]) onOpenMedia;

  const _MediaGrid({required this.store, required this.items, required this.crossAxisCount, required this.poolIds, required this.onOpenMedia});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: crossAxisCount, crossAxisSpacing: 6, mainAxisSpacing: 6, childAspectRatio: 1.0),
      itemBuilder: (_, i) {
        final m = items[i];
        final selected = store.selectedIds.contains(m.id);
        final inSelectMode = store.selectedIds.isNotEmpty;
        return GestureDetector(
          onTap: () => inSelectMode ? store.toggleSelect(m.id) : onOpenMedia(m.id, poolIds),
          onLongPress: () => store.toggleSelect(m.id),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              fit: StackFit.expand,
              children: [
                DGalleryMediaImage(media: m, thumbSize: crossAxisCount == 3 ? 280 : 380),
                if (selected)
                  Container(decoration: BoxDecoration(color: scheme.primary.withValues(alpha: 0.28), border: Border.all(color: scheme.primary, width: 3), borderRadius: BorderRadius.circular(12))),
                if (m.isVideo)
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(99)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 13),
                          if (m.formattedDuration.isNotEmpty) Text(m.formattedDuration, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                if (m.favorite)
                  const Positioned(top: 6, right: 6, child: Icon(Icons.favorite, color: Color(0xFFFF5C7A), size: 17)),
                if (selected)
                  Positioned(top: 6, left: 6, child: CircleAvatar(radius: 11, backgroundColor: scheme.primary, child: Icon(Icons.check, color: scheme.onPrimary, size: 14))),
              ],
            ),
          ),
        );
      },
    );
  }
}

// =========================================================================
// TAB 1: PEOPLE (AUTO ML KIT SINGLE / TWO-PERSON / GROUP / SMILING + NAMED)
// =========================================================================
class _PeopleTab extends StatelessWidget {
  final GalleryStore store;
  final VoidCallback onAddPerson;
  final ValueChanged<PersonCluster> onRenamePerson;
  final ValueChanged<String> onAskAgent;

  const _PeopleTab({required this.store, required this.onAddPerson, required this.onRenamePerson, required this.onAskAgent});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = store.activeItems;
    final scannedCount = active.where((m) => m.faceCount != null).length;
    final totalCount = active.length;

    final groups = [
      (PeopleGroupFilter.single, 'Single', '1 person · photos & videos', Icons.person_outline),
      (PeopleGroupFilter.twoPeople, 'Two-Person', '2 people · photos & videos', Icons.people_outline),
      (PeopleGroupFilter.group, 'Group (3+)', '3+ people · photos & videos', Icons.groups_outlined),
      (PeopleGroupFilter.allWithPeople, 'All With People', 'Any detected face', Icons.face_outlined),
      (PeopleGroupFilter.smiling, 'Smiling', 'Happy expressions', Icons.sentiment_satisfied_alt),
      (PeopleGroupFilter.noPeople, 'No People', 'Scenery, docs, objects', Icons.landscape_outlined),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
      children: [
        // Auto-detection status & trigger card
        Card(
          elevation: 0,
          color: scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6))),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.auto_awesome, color: scheme.primary, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        store.isAnalyzingFaces
                            ? 'Scanning faces… ${store.faceDone} / ${store.faceTotal}'
                            : 'Accurate Face Detection ($scannedCount / $totalCount)',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ),
                    if (store.isAnalyzingFaces)
                      TextButton(
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        onPressed: store.stopFaceAnalysis,
                        child: const Text('Stop', style: TextStyle(fontSize: 12)),
                      )
                    else
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                        onPressed: () => store.analyzeAllFaces(force: scannedCount >= totalCount && totalCount > 0),
                        child: Text(scannedCount < totalCount ? 'Scan All' : 'Rescan', style: const TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'On-device ML Kit Accurate mode scans both photos & videos into Single, Two-Person, Group, and Smiling — tap any card to browse by Face, Place, or Date.',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
                if (store.faceFailedCount > 0) ...[
                  const SizedBox(height: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      showDialog<void>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Face Detection Error Details'),
                          content: SingleChildScrollView(
                            child: SelectableText(
                              store.lastFaceError ?? 'Unknown error',
                              style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace'),
                            ),
                          ),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
                          ],
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        'Skipped ${store.faceFailedCount} item(s) (tap for details)${store.lastFaceError != null ? ': ${store.lastFaceError}' : ''}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: scheme.error, decoration: TextDecoration.underline),
                      ),
                    ),
                  ),
                ],
                if (store.isAnalyzingFaces && store.faceTotal > 0) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(value: store.faceDone / store.faceTotal, minHeight: 5),
                  ),
                ],
                const SizedBox(height: 10),
                Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.45)),
                const SizedBox(height: 10),
                // Offline MobileFaceNet person-identity clustering row
                Builder(builder: (_) {
                  final detectedWithFaces = active.where((m) => (m.faceCount ?? 0) > 0).length;
                  final groupedItems = active.where((m) => m.personIds.isNotEmpty).length;
                  final visPeople = store.visiblePeople;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.person_search_rounded, color: scheme.primary, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              store.isClusteringPeople
                                  ? 'Grouping by person… ${store.clusterDone} / ${store.clusterTotal}'
                                  : 'Group by Person (${visPeople.length} people)',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                            ),
                          ),
                          if (store.isClusteringPeople)
                            TextButton(
                              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                              onPressed: store.stopPersonClustering,
                              child: const Text('Stop', style: TextStyle(fontSize: 12)),
                            )
                          else
                            FilledButton.tonal(
                              style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                              onPressed: detectedWithFaces == 0
                                  ? () => store.analyzeAllFaces(force: false)
                                  : () => store.autoGroupByPerson(force: groupedItems >= detectedWithFaces),
                              child: Text(
                                detectedWithFaces == 0
                                    ? 'Scan First'
                                    : groupedItems < detectedWithFaces
                                        ? 'Group Now'
                                        : 'Re-group',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Offline MobileFaceNet matches faces across photos & videos ($groupedItems / $detectedWithFaces with faces grouped).',
                        style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                      ),
                      if (store.isClusteringPeople && store.clusterTotal > 0) ...[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: store.clusterDone / store.clusterTotal,
                            minHeight: 5,
                          ),
                        ),
                      ],
                      if (store.lastClusterError != null) ...[
                        const SizedBox(height: 6),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            showDialog<void>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Person Grouping Error'),
                                content: SelectableText(
                                  store.lastClusterError ?? 'Unknown error',
                                  style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace'),
                                ),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
                                ],
                              ),
                            );
                          },
                          child: Text(
                            'Grouping warning (tap for details): ${store.lastClusterError}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.error,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Match:',
                            style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600),
                          ),
                          for (final preset in const [
                            ('Loose', FaceClusterEngine.looseThreshold),
                            ('Balanced', FaceClusterEngine.balancedThreshold),
                            ('Strict', FaceClusterEngine.strictThreshold),
                          ])
                            ChoiceChip(
                              label: Text(preset.$1, style: const TextStyle(fontSize: 11)),
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              selected: (store.personMatchThreshold - preset.$2).abs() < 0.03,
                              onSelected: store.isClusteringPeople
                                  ? null
                                  : (_) => store.reclusterWithThreshold(preset.$2),
                            ),
                        ],
                      ),
                    ],
                  );
                }),
                const SizedBox(height: 10),
                Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.45)),
                const SizedBox(height: 6),
                AnimatedBuilder(
                  animation: store.bgScan,
                  builder: (context, _) {
                    final bg = store.bgScan;
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => BackgroundScanSheet.show(context, bg),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Icon(
                              bg.enabled ? Icons.battery_saver_rounded : Icons.bedtime_off_outlined,
                              size: 16,
                              color: bg.enabled ? const Color(0xFF14B8A6) : scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    bg.formattedStatus,
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: scheme.onSurface),
                                  ),
                                  if (bg.lastSummary != null)
                                    Text(
                                      bg.lastSummary!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                                    ),
                                ],
                              ),
                            ),
                            Text('Configure', style: TextStyle(fontSize: 11.5, color: scheme.primary, fontWeight: FontWeight.w600)),
                            const SizedBox(width: 2),
                            Icon(Icons.chevron_right, size: 16, color: scheme.primary),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        Text('Auto-Categorized People Groups', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),

        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: groups.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.08),
          itemBuilder: (_, i) {
            final (filterType, title, subtitle, icon) = groups[i];
            final matches = store.itemsForPeopleGroup(filterType);
            final cover = matches.isNotEmpty ? matches.first : null;
            return GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PeopleGroupDetailScreen(
                    store: store,
                    group: filterType,
                    onAskAgent: onAskAgent,
                  ),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (cover != null)
                      DGalleryMediaImage(media: cover, thumbSize: 300)
                    else
                      Container(
                        color: scheme.surfaceContainerHighest,
                        alignment: const Alignment(0, -0.3),
                        child: Icon(icon, size: 36, color: scheme.onSurfaceVariant.withValues(alpha: 0.7)),
                      ),
                    Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Color(0xDA000000), Colors.transparent]),
                      ),
                    ),
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 10,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5)),
                          Text('$subtitle · ${matches.length}', style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 22),

        // Categorized People (Auto-clustered + User-named)
        Builder(builder: (_) {
          final visible = store.visiblePeople;
          final hidden = store.hiddenPeople;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('People (${visible.length})', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  TextButton.icon(onPressed: onAddPerson, icon: const Icon(Icons.person_add_outlined, size: 18), label: const Text('Add')),
                ],
              ),
              if (visible.isEmpty)
                Text(
                  'Tap "Group Now" above to auto-categorize faces into Person 1, Person 2… or tap "Add" to create a person manually.',
                  style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: visible.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 0.90),
                  itemBuilder: (_, i) {
                    final person = visible[i];
                    final matches = store.itemsForPerson(person.id);
                    final cover = matches.isNotEmpty ? matches.first : null;
                    return Card(
                      elevation: 0,
                      color: scheme.surfaceContainerLow,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PersonDetailScreen(
                              store: store,
                              personId: person.id,
                              onAskAgent: onAskAgent,
                            ),
                          ),
                        ),
                        child: Stack(
                          children: [
                            Positioned(
                              top: 4,
                              right: 2,
                              child: PopupMenuButton<String>(
                                icon: Icon(Icons.more_vert, size: 18, color: scheme.onSurfaceVariant),
                                padding: EdgeInsets.zero,
                                onSelected: (action) {
                                  switch (action) {
                                    case 'rename':
                                      onRenamePerson(person);
                                    case 'merge':
                                      _showMergeDialog(context, store, person);
                                    case 'hide':
                                      store.toggleHidePerson(person.id);
                                    case 'delete':
                                      store.deletePerson(person.id);
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(value: 'rename', child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('Rename'), dense: true)),
                                  PopupMenuItem(value: 'merge', child: ListTile(leading: Icon(Icons.merge_rounded), title: Text('Merge with…'), dense: true)),
                                  PopupMenuItem(value: 'hide', child: ListTile(leading: Icon(Icons.visibility_off_outlined), title: Text('Hide'), dense: true)),
                                  PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete_outline), title: Text('Delete'), dense: true)),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
                              child: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    DGalleryFaceAvatar(
                                      store: store,
                                      person: person,
                                      size: 72,
                                      fallbackMedia: cover,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      person.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      PeopleSubcategorizer.countLabel(matches),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                                    ),
                                    if (person.autoGenerated) ...[
                                      const SizedBox(height: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: scheme.secondaryContainer.withValues(alpha: 0.7),
                                          borderRadius: BorderRadius.circular(99),
                                        ),
                                        child: Text(
                                          'Tap to name',
                                          style: TextStyle(fontSize: 10, color: scheme.onSecondaryContainer, fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              if (hidden.isNotEmpty) ...[
                const SizedBox(height: 12),
                ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: Text(
                    'Hidden People (${hidden.length})',
                    style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600),
                  ),
                  children: [
                    for (final hp in hidden)
                      ListTile(
                        dense: true,
                        leading: DGalleryFaceAvatar(store: store, person: hp, size: 36),
                        title: Text(hp.name),
                        trailing: TextButton(
                          onPressed: () => store.toggleHidePerson(hp.id),
                          child: const Text('Unhide'),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          );
        }),
      ],
    );
  }
}

void _showMergeDialog(BuildContext context, GalleryStore store, PersonCluster source) {
  final others = store.people.where((p) => p.id != source.id && !p.hidden).toList();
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
            'Combines all photos, videos, and future auto-matching into the selected person.',
            style: TextStyle(fontSize: 12.5, color: Theme.of(ctx).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          for (final target in others)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: DGalleryFaceAvatar(
                store: store,
                person: target,
                size: 44,
                fallbackMedia: store.itemsForPerson(target.id).firstOrNull,
              ),
              title: Text(target.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(PeopleSubcategorizer.countLabel(store.itemsForPerson(target.id))),
              trailing: const Icon(Icons.merge_rounded),
              onTap: () {
                store.mergePeople(source.id, target.id);
                Navigator.pop(ctx);
              },
            ),
        ],
      ),
    ),
  );
}

// =========================================================================
// TAB 2: PLACES & GPS MAP (FIXED ANDROID latlngAsync + EXIF + CITY NAMES)
// =========================================================================
class _PlacesTab extends StatelessWidget {
  final GalleryStore store;
  const _PlacesTab({required this.store});

  @override
  Widget build(BuildContext context) {
    final cities = store.citySummaries;
    final gpsCount = store.activeItems.where((m) => m.place.hasLocation).length;
    final scheme = Theme.of(context).colorScheme;

    final pins = cities
        .map((c) => MapPinData(city: c.city, country: c.country ?? '', mapX: c.mapX, mapY: c.mapY, count: c.count.clamp(1, 5)))
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
      children: [
        // Location scan status card
        Card(
          elevation: 0,
          color: scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6))),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.location_on_outlined, color: scheme.primary, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        store.isResolvingLocations
                            ? 'Scanning GPS locations… ${store.locDone} / ${store.locTotal}'
                            : '$gpsCount location-tagged items across ${cities.length} places',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ),
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                      onPressed: store.isResolvingLocations ? null : () => store.resolveAllLocations(force: true),
                      child: const Text('Scan', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                if (store.isResolvingLocations && store.locTotal > 0) ...[
                  const SizedBox(height: 8),
                  ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: store.locDone / store.locTotal, minHeight: 5)),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        if (cities.isNotEmpty) ...[
          WorldMapCard(
            pins: pins,
            onCityTap: (city) => store.applyFilter(ActiveFilter(city: city)),
          ),
          const SizedBox(height: 16),
          Text('Cities & Places', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cities.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.1),
            itemBuilder: (_, i) {
              final c = cities[i];
              return GestureDetector(
                onTap: () => store.applyFilter(ActiveFilter(city: c.city)),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      DGalleryMediaImage(media: c.cover, thumbSize: 300),
                      Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Color(0xD8000000), Colors.transparent]),
                        ),
                      ),
                      Positioned(
                        left: 10,
                        right: 10,
                        bottom: 10,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.city, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5)),
                            Text('${c.country != null ? '${c.country} · ' : ''}${c.count} items', style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ] else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Tap "Scan" to read GPS coordinates from MediaStore & EXIF headers. If your camera location tag is turned off, you can also set locations manually on any photo in Details.',
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant, height: 1.4),
            ),
          ),
        const SizedBox(height: 20),

        Text('Device Folders (${store.deviceAlbums.length})', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        ...store.deviceAlbums.map((alb) => ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(width: 52, height: 52, child: alb.cover != null ? DGalleryMediaImage(media: alb.cover!, thumbSize: 180) : Container(color: scheme.surfaceContainerHighest)),
              ),
              title: Text(alb.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${alb.count} items'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => store.applyFilter(ActiveFilter(deviceAlbum: alb.name)),
            )),
      ],
    );
  }
}

// =========================================================================
// TAB 3: EXPLORE
// =========================================================================
class _ExploreTab extends StatelessWidget {
  final GalleryStore store;
  final VoidCallback? onPicked;
  const _ExploreTab({required this.store, this.onPicked});

  void _pick(ActiveFilter f) {
    store.applyFilter(f);
    onPicked?.call();
  }

  Map<String, int> _count(List<GalleryMedia> list, Iterable<String> Function(GalleryMedia) fn) {
    final map = <String, int>{};
    for (final m in list) {
      for (final k in fn(m)) {
        map[k] = (map[k] ?? 0) + 1;
      }
    }
    final entries = map.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Map.fromEntries(entries);
  }

  @override
  Widget build(BuildContext context) {
    final active = store.activeItems;
    final scheme = Theme.of(context).colorScheme;
    if (active.isEmpty) {
      return Center(child: Text('Scan device media to explore categories.', style: TextStyle(color: scheme.onSurfaceVariant)));
    }

    final categories = _count(active, (m) => [m.category]);
    final times = _count(active, (m) => [m.timeOfDay]);
    final seasons = _count(active, (m) => [m.season]);
    final years = _count(active, (m) => [m.date.year.toString()]);
    final orientations = _count(active, (m) => [m.orientation]);
    final tags = _count(active, (m) => m.tags);
    final cities = store.citySummaries;

    final smart = store.smartCategorySummaries;
    final solo = store.itemsForPeopleGroup(PeopleGroupFilter.single).length;
    final duo = store.itemsForPeopleGroup(PeopleGroupFilter.twoPeople).length;
    final grp = store.itemsForPeopleGroup(PeopleGroupFilter.group).length;
    final smile = store.itemsForPeopleGroup(PeopleGroupFilter.smiling).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 36),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Smart Categories', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  TextButton(
                    onPressed: () {
                      onPicked?.call();
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => SmartCategoriesScreen(store: store)),
                      );
                    },
                    child: Text(smart.isEmpty ? 'Scan Now' : 'View All'),
                  ),
                ],
              ),
              if (smart.isEmpty)
                Text(
                  'Tap "Scan Now" to detect Aadhaar, PAN, Passports, QR codes, UPI payments, Bills, Tickets, Food, Pets & Nature offline.',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in smart)
                      ActionChip(
                        avatar: Icon(s.meta.icon, size: 15, color: s.meta.color),
                        label: Text('${s.meta.shortLabel} · ${s.count}'),
                        onPressed: () => _pick(ActiveFilter(smartCategory: s.meta.id)),
                      ),
                  ],
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('People Groups', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(label: Text('Single · $solo'), onPressed: () => _pick(const ActiveFilter(peopleGroup: PeopleGroupFilter.single))),
                  ActionChip(label: Text('Two-Person · $duo'), onPressed: () => _pick(const ActiveFilter(peopleGroup: PeopleGroupFilter.twoPeople))),
                  ActionChip(label: Text('Group (3+) · $grp'), onPressed: () => _pick(const ActiveFilter(peopleGroup: PeopleGroupFilter.group))),
                  ActionChip(label: Text('Smiling · $smile'), onPressed: () => _pick(const ActiveFilter(peopleGroup: PeopleGroupFilter.smiling))),
                ],
              ),
            ],
          ),
        ),
        if (cities.isNotEmpty)
          _ChipSection(
            title: 'Places',
            counts: {for (final c in cities) c.city: c.count},
            onTap: (k) => _pick(ActiveFilter(city: k)),
          ),
        _ChipSection(title: 'Categories', counts: categories, onTap: (k) => _pick(ActiveFilter(category: k))),
        _ChipSection(title: 'Time of Day', counts: times, onTap: (k) => _pick(ActiveFilter(timeOfDay: k))),
        _ChipSection(title: 'Seasons', counts: seasons, onTap: (k) => _pick(ActiveFilter(season: k))),
        _ChipSection(title: 'Years', counts: years, onTap: (k) => _pick(ActiveFilter(year: k))),
        _ChipSection(title: 'Orientation', counts: orientations, onTap: (k) => _pick(ActiveFilter(orientation: k))),
        if (tags.isNotEmpty) _ChipSection(title: 'Your Custom Tags', counts: tags, prefix: '#', onTap: (k) => _pick(ActiveFilter(tag: k))),
      ],
    );
  }
}

class _ChipSection extends StatelessWidget {
  final String title;
  final Map<String, int> counts;
  final ValueChanged<String> onTap;
  final String prefix;

  const _ChipSection({required this.title, required this.counts, required this.onTap, this.prefix = ''});

  @override
  Widget build(BuildContext context) {
    if (counts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: counts.entries.map((e) => ActionChip(label: Text('$prefix${e.key} · ${e.value}'), onPressed: () => onTap(e.key))).toList(),
          ),
        ],
      ),
    );
  }
}

// =========================================================================
// TAB 4: ALBUMS & FOLDERS
// =========================================================================
class _AlbumsTab extends StatelessWidget {
  final GalleryStore store;
  final VoidCallback onCreateAlbum;
  final ValueChanged<String> onSnack;

  const _AlbumsTab({required this.store, required this.onCreateAlbum, required this.onSnack});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final favCount = store.activeItems.where((m) => m.favorite).length;
    final archCount = store.items.where((m) => m.archived && !m.trashed).length;
    final trashCount = store.items.where((m) => m.trashed).length;
    final smart = store.smartCategorySummaries;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
      children: [
        Row(
          children: [
            _ShortcutCard(icon: Icons.favorite_outline, label: 'Favorites', count: favCount, onTap: () => store.openSection(LibrarySection.favorites)),
            const SizedBox(width: 8),
            _ShortcutCard(icon: Icons.archive_outlined, label: 'Archive', count: archCount, onTap: () => store.openSection(LibrarySection.archive)),
            const SizedBox(width: 8),
            _ShortcutCard(icon: Icons.delete_outline, label: 'Trash', count: trashCount, onTap: () => store.openSection(LibrarySection.trash)),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 0,
          color: scheme.primaryContainer.withValues(alpha: 0.35),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: scheme.primary.withValues(alpha: 0.25)),
          ),
          child: ListTile(
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(12)),
              child: Icon(Icons.auto_awesome_mosaic_outlined, color: scheme.onPrimary, size: 21),
            ),
            title: Text(
              smart.isEmpty ? 'Smart Categories' : 'Smart Categories (${smart.length} found)',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            subtitle: Text(
              smart.isEmpty
                  ? 'Auto-detect Aadhaar, PAN, QR Codes, UPI, Bills, Tickets & scenes'
                  : smart.take(4).map((s) => '${s.meta.shortLabel} (${s.count})').join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => SmartCategoriesScreen(store: store)),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Custom Albums (${store.albums.length})', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            TextButton.icon(onPressed: onCreateAlbum, icon: const Icon(Icons.add, size: 18), label: const Text('New')),
          ],
        ),
        if (store.albums.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('No custom albums yet. Tap + New or ask DGallery Agent.', style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant)),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: store.albums.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 0.96),
            itemBuilder: (_, i) {
              final alb = store.albums[i];
              final members = alb.mediaIds.map(store.mediaById).whereType<GalleryMedia>().where((m) => !m.trashed).toList();
              return Card(
                elevation: 0,
                clipBehavior: Clip.antiAlias,
                color: scheme.surfaceContainerLow,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.55))),
                child: InkWell(
                  onTap: () => store.applyFilter(ActiveFilter(albumId: alb.id)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: members.isNotEmpty
                            ? SizedBox.expand(child: DGalleryMediaImage(media: members.first, thumbSize: 280))
                            : Container(color: scheme.surfaceContainerHighest, alignment: Alignment.center, child: Icon(Icons.photo_album_outlined, color: scheme.onSurfaceVariant)),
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
                                  Text('${members.length} items', style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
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
        const SizedBox(height: 22),
        Text('On-Device Folders (${store.deviceAlbums.length})', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: store.deviceAlbums.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.0),
          itemBuilder: (_, i) {
            final alb = store.deviceAlbums[i];
            return GestureDetector(
              onTap: () => store.applyFilter(ActiveFilter(deviceAlbum: alb.name)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (alb.cover != null) DGalleryMediaImage(media: alb.cover!, thumbSize: 300) else Container(color: scheme.surfaceContainerHighest),
                    Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Color(0xD8000000), Colors.transparent]),
                      ),
                    ),
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 10,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(alb.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5)),
                          Text('${alb.count} items', style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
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
            store.scanDeviceMedia(requestPermission: true);
            onSnack('Rescanning photos, videos, faces & locations…');
          },
          icon: const Icon(Icons.refresh),
          label: const Text('Rescan Device Storage'),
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5))),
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
