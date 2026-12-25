import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:photo_manager/photo_manager.dart' hide PermissionState;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/gallery_models.dart';

class _OverlaySnapshot {
  final String label;
  final String jsonState;
  _OverlaySnapshot(this.label, this.jsonState);
}

class DeviceAlbumSummary {
  final String name;
  final int count;
  final GalleryMedia? cover;
  const DeviceAlbumSummary({required this.name, required this.count, this.cover});
}

class GalleryStore extends ChangeNotifier {
  static const _storageKey = 'dgallery_device_overlays_v1';
  static const _maxAssetsPerAlbum = 250;

  PermissionState permissionState = PermissionState.loading;
  bool isScanning = false;
  String? scanError;

  List<GalleryMedia> items = [];
  List<PersonCluster> people = [];
  List<PhotoAlbum> albums = [];
  final Map<String, MediaOverlay> _overlays = {};

  int currentTab = 0; // 0=Library, 1=People, 2=Places, 3=Explore, 4=Albums
  LibrarySection section = LibrarySection.all;
  MediaTypeFilter mediaTypeFilter = MediaTypeFilter.all;
  GallerySort sort = GallerySort.newest;
  ActiveFilter filter = const ActiveFilter();
  String searchQuery = '';
  bool compactGrid = false;

  final Set<String> selectedIds = {};
  List<String> lastResultIds = [];
  final List<_OverlaySnapshot> _history = [];
  final List<AgentMessage> messages = [];
  final ImagePicker _picker = ImagePicker();

  bool get canUndo => _history.isNotEmpty;

  static const _monthNames = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  static String formatMonthYear(DateTime d) => '${_monthNames[d.month - 1]} ${d.year}';

  static String formatShortDate(DateTime d) =>
      '${_monthNames[d.month - 1].substring(0, 3)} ${d.day}, ${d.year}';

  static String formatTotalDuration(int totalSeconds) {
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    final s = totalSeconds % 60;
    if (h > 0) return '${h}h ${m}m';
    if (m > 0) return '${m}m ${s}s';
    return '${s}s';
  }

  /// Loads persisted user edits & scans internal device images/videos.
  Future<void> init({bool autoScan = true}) async {
    await _loadOverlays();
    if (messages.isEmpty) seedWelcomeMessage();
    if (autoScan) {
      await scanDeviceMedia(requestPermission: true);
    } else {
      permissionState = PermissionState.granted;
    }
    notifyListeners();
  }

  Future<void> _loadOverlays() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        _restoreOverlaysFromJson(raw);
      }
    } catch (_) {}
  }

  String _serializeOverlays() {
    final cleaned = <String, dynamic>{};
    _overlays.forEach((k, v) {
      if (!v.isDefault) cleaned[k] = v.toJson();
    });
    return jsonEncode({
      'people': people.map((p) => p.toJson()).toList(),
      'albums': albums.map((a) => a.toJson()).toList(),
      'overlays': cleaned,
    });
  }

  void _restoreOverlaysFromJson(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    people = (map['people'] as List? ?? const [])
        .map((e) => PersonCluster.fromJson(e as Map<String, dynamic>))
        .toList();
    albums = (map['albums'] as List? ?? const [])
        .map((e) => PhotoAlbum.fromJson(e as Map<String, dynamic>))
        .toList();
    _overlays.clear();
    final ov = map['overlays'] as Map<String, dynamic>? ?? const {};
    ov.forEach((k, v) {
      _overlays[k] = MediaOverlay.fromJson(v as Map<String, dynamic>);
    });
    _applyOverlaysToLoadedItems();
  }

  void _applyOverlaysToLoadedItems() {
    for (final m in items) {
      final ov = _overlays[m.id];
      if (ov != null) {
        if (ov.customTitle != null && ov.customTitle!.isNotEmpty) m.title = ov.customTitle!;
        m.favorite = ov.favorite;
        m.archived = ov.archived;
        m.trashed = ov.trashed;
        m.tags
          ..clear()
          ..addAll(ov.tags);
        m.personIds
          ..clear()
          ..addAll(ov.personIds);
      } else {
        m.favorite = false;
        m.archived = false;
        m.trashed = false;
        m.tags.clear();
        m.personIds.clear();
      }
    }
  }

  MediaOverlay _overlayFor(String id) => _overlays.putIfAbsent(id, () => MediaOverlay());

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, _serializeOverlays());
    } catch (_) {}
  }

  void pushHistory(String label) {
    _history.add(_OverlaySnapshot(label, _serializeOverlays()));
    if (_history.length > 25) _history.removeAt(0);
  }

  String? undoLast() {
    if (_history.isEmpty) return null;
    final snap = _history.removeLast();
    _restoreOverlaysFromJson(snap.jsonState);
    _persist();
    notifyListeners();
    return snap.label;
  }

  /// Scans internal device storage for ALL images and videos via PhotoManager.
  Future<void> scanDeviceMedia({bool requestPermission = true}) async {
    isScanning = true;
    scanError = null;
    notifyListeners();

    try {
      final perm = requestPermission
          ? await PhotoManager.requestPermissionExtend(
              requestOption: const PermissionRequestOption(
                androidPermission: AndroidPermission(
                  type: RequestType.common,
                  mediaLocation: true,
                ),
              ),
            )
          : await PhotoManager.getPermissionState(
              requestOption: const PermissionRequestOption(
                androidPermission: AndroidPermission(
                  type: RequestType.common,
                  mediaLocation: true,
                ),
              ),
            );

      if (!perm.hasAccess) {
        permissionState = PermissionState.denied;
        isScanning = false;
        notifyListeners();
        return;
      }

      permissionState = perm.isAuth ? PermissionState.granted : PermissionState.limited;

      final paths = await PhotoManager.getAssetPathList(
        type: RequestType.common,
        filterOption: FilterOptionGroup(
          orders: [const OrderOption(type: OrderOptionType.createDate, asc: false)],
        ),
      );

      final byId = <String, GalleryMedia>{};
      final albumsById = <String, Set<String>>{};

      for (final path in paths) {
        final albumName = path.name.trim().isEmpty ? 'Internal Storage' : path.name.trim();
        if (path.isAll) continue; // Prefer concrete device folder names first
        final count = await path.assetCountAsync;
        if (count == 0) continue;
        final batch = await path.getAssetListPaged(page: 0, size: count.clamp(0, _maxAssetsPerAlbum));
        for (final entity in batch) {
          if (entity.type != AssetType.image && entity.type != AssetType.video) continue;
          albumsById.putIfAbsent(entity.id, () => <String>{}).add(albumName);
          if (!byId.containsKey(entity.id)) {
            byId[entity.id] = _entityToMedia(entity, albumName);
          }
        }
      }

      // Include fallback from "All" path in case OS returned only the combined album
      if (byId.isEmpty && paths.isNotEmpty) {
        final allPath = paths.firstWhere((p) => p.isAll, orElse: () => paths.first);
        final count = await allPath.assetCountAsync;
        if (count > 0) {
          final batch = await allPath.getAssetListPaged(page: 0, size: count.clamp(0, 400));
          for (final entity in batch) {
            if (entity.type != AssetType.image && entity.type != AssetType.video) continue;
            final folder = (entity.relativePath ?? '').split('/').where((s) => s.isNotEmpty).lastOrNull ?? 'Internal Storage';
            albumsById.putIfAbsent(entity.id, () => <String>{}).add(folder);
            byId[entity.id] = _entityToMedia(entity, folder);
          }
        }
      }

      // Merge album membership lists + user overlays
      final loaded = <GalleryMedia>[];
      byId.forEach((id, media) {
        final folderList = albumsById[id]?.toList() ?? [media.deviceAlbum];
        final ov = _overlays[id];
        loaded.add(GalleryMedia(
          id: media.id,
          assetId: media.assetId,
          assetEntity: media.assetEntity,
          title: (ov?.customTitle != null && ov!.customTitle!.isNotEmpty) ? ov.customTitle! : media.title,
          kind: media.kind,
          durationSeconds: media.durationSeconds,
          aspectRatio: media.aspectRatio,
          date: media.date,
          timeOfDay: media.timeOfDay,
          season: media.season,
          orientation: media.orientation,
          deviceAlbum: media.deviceAlbum,
          deviceAlbums: folderList,
          place: media.place,
          personIds: ov != null ? List<String>.from(ov.personIds) : [],
          category: media.category,
          tags: ov != null ? List<String>.from(ov.tags) : [],
          favorite: ov?.favorite ?? false,
          archived: ov?.archived ?? false,
          trashed: ov?.trashed ?? false,
          width: media.width,
          height: media.height,
          mimeType: media.mimeType,
        ));
      });

      loaded.sort((a, b) => b.date.compareTo(a.date));
      items = loaded;
    } catch (e) {
      scanError = e.toString();
    } finally {
      isScanning = false;
      notifyListeners();
    }
  }

  GalleryMedia _entityToMedia(AssetEntity entity, String folder) {
    final isVideo = entity.type == AssetType.video;
    final date = entity.createDateTime;
    final h = date.hour;
    final tod = (h >= 5 && h < 11)
        ? 'Morning'
        : (h >= 11 && h < 16)
            ? 'Midday'
            : (h >= 16 && h < 20)
                ? 'Golden Hour'
                : 'Night';
    final mo = date.month;
    final season = (mo >= 3 && mo <= 5)
        ? 'Spring'
        : (mo >= 6 && mo <= 8)
            ? 'Summer'
            : (mo >= 9 && mo <= 11)
                ? 'Autumn'
                : 'Winter';

    final w = entity.width > 0 ? entity.width : 1;
    final ht = entity.height > 0 ? entity.height : 1;
    final ratio = w / ht;
    final orientation = (ratio > 1.12)
        ? 'Landscape'
        : (ratio < 0.88)
            ? 'Portrait'
            : 'Square';

    final rawTitle = (entity.title ?? '').trim();
    final cleanTitle = rawTitle.isEmpty
        ? (isVideo ? 'Video ${formatShortDate(date)}' : 'Photo ${formatShortDate(date)}')
        : rawTitle.replaceAll(RegExp(r'\.[^.]+$'), '').replaceAll(RegExp(r'[_-]+'), ' ').trim();

    final lowerFolder = folder.toLowerCase();
    final lowerName = rawTitle.toLowerCase();
    final category = isVideo
        ? (lowerFolder.contains('screen') || lowerName.contains('screen') ? 'Recording' : 'Video')
        : lowerFolder.contains('screenshot') || lowerName.contains('screenshot')
            ? 'Screenshot'
            : lowerFolder.contains('whatsapp')
                ? 'WhatsApp'
                : lowerFolder.contains('download')
                    ? 'Download'
                    : lowerFolder.contains('document') || lowerName.contains('scan') || lowerName.contains('receipt')
                        ? 'Document'
                        : lowerFolder.contains('camera') || lowerFolder.contains('dcim') || RegExp(r'^(img|pxl|dsc)').hasMatch(lowerName)
                            ? 'Camera'
                            : 'Photo';

    final lat = entity.latitude;
    final lng = entity.longitude;
    final hasGps = lat != null && lng != null && (lat != 0 || lng != 0);

    return GalleryMedia(
      id: entity.id,
      assetId: entity.id,
      assetEntity: entity,
      title: cleanTitle,
      kind: isVideo ? MediaKind.video : MediaKind.image,
      durationSeconds: isVideo ? entity.duration : 0,
      aspectRatio: ratio.clamp(0.45, 2.2),
      date: date,
      timeOfDay: tod,
      season: season,
      orientation: orientation,
      deviceAlbum: folder,
      place: MediaPlace(
        hasLocation: hasGps,
        label: hasGps ? '${lat.toStringAsFixed(3)}°, ${lng.toStringAsFixed(3)}°' : folder,
        lat: hasGps ? lat : null,
        lng: hasGps ? lng : null,
      ),
      category: category,
      width: entity.width,
      height: entity.height,
      mimeType: entity.mimeType,
    );
  }

  Future<void> openAppSettings() => PhotoManager.openSetting();

  /// Adds a single photo or video using system picker (great fallback for partial access).
  Future<GalleryMedia?> importFromPicker({required bool isVideo, required ImageSource source}) async {
    try {
      final XFile? file = isVideo
          ? await _picker.pickVideo(source: source)
          : await _picker.pickImage(source: source, maxWidth: 1600, imageQuality: 88);
      if (file == null) return null;

      final now = DateTime.now();
      final h = now.hour;
      final tod = (h >= 5 && h < 11)
          ? 'Morning'
          : (h >= 11 && h < 16)
              ? 'Midday'
              : (h >= 16 && h < 20)
                  ? 'Golden Hour'
                  : 'Night';
      final mo = now.month;
      final season = (mo >= 3 && mo <= 5)
          ? 'Spring'
          : (mo >= 6 && mo <= 8)
              ? 'Summer'
              : (mo >= 9 && mo <= 11)
                  ? 'Autumn'
                  : 'Winter';

      final cleanTitle = file.name
          .replaceAll(RegExp(r'\.[^.]+$'), '')
          .replaceAll(RegExp(r'[_-]+'), ' ')
          .trim();

      final media = GalleryMedia(
        id: 'picked_${now.millisecondsSinceEpoch}',
        localFilePath: file.path,
        title: cleanTitle.isEmpty ? (isVideo ? 'Picked Video' : 'Picked Photo') : cleanTitle,
        kind: isVideo ? MediaKind.video : MediaKind.image,
        aspectRatio: 1.0,
        date: now,
        timeOfDay: tod,
        season: season,
        orientation: 'Square',
        deviceAlbum: 'Picked',
        deviceAlbums: const ['Picked'],
        place: MediaPlace(hasLocation: false, label: 'Picked'),
        category: isVideo ? 'Video' : 'Camera',
        width: 0,
        height: 0,
      );
      items.insert(0, media);
      if (permissionState == PermissionState.denied) {
        permissionState = PermissionState.limited;
      }
      section = LibrarySection.all;
      filter = const ActiveFilter();
      currentTab = 0;
      notifyListeners();
      return media;
    } catch (_) {
      return null;
    }
  }

  /// Permanently removes trashed device assets from the phone (only after explicit user confirmation).
  Future<int> deletePermanentlyFromDevice(List<String> ids) async {
    final nativeIds = ids.where((id) => mediaById(id)?.assetId != null).toList();
    if (nativeIds.isEmpty) return 0;
    try {
      final deleted = await PhotoManager.editor.deleteWithIds(nativeIds);
      final delSet = deleted.toSet();
      items.removeWhere((m) => delSet.contains(m.id));
      for (final id in delSet) {
        _overlays.remove(id);
      }
      await _persist();
      notifyListeners();
      return deleted.length;
    } catch (_) {
      return 0;
    }
  }

  void seedWelcomeMessage() {
    messages.clear();
    messages.add(
      const AgentMessage(
        id: 'welcome',
        isUser: false,
        text:
            'Hi! I\'m **DGallery Agent**. I read your real device **images & videos** — organized by time, folders, GPS locations, categories, tags, and people you label.\n\nTry asking a question, filtering, or organizing (with one-tap **Undo**):',
        actions: [
          AgentActionChip(label: 'Summarize gallery', type: 'prompt', payload: 'Summarize my gallery'),
          AgentActionChip(label: 'Show videos', type: 'prompt', payload: 'Show videos'),
          AgentActionChip(label: 'Show screenshots', type: 'prompt', payload: 'Show screenshots'),
        ],
      ),
    );
  }

  void addMessage(AgentMessage msg) {
    messages.add(msg);
    notifyListeners();
  }

  void clearChat() {
    seedWelcomeMessage();
    notifyListeners();
  }

  // Lookups
  PersonCluster? personById(String id) {
    for (final p in people) {
      if (p.id == id) return p;
    }
    return null;
  }

  GalleryMedia? mediaById(String id) {
    for (final m in items) {
      if (m.id == id) return m;
    }
    return null;
  }

  PhotoAlbum? albumById(String id) {
    for (final a in albums) {
      if (a.id == id) return a;
    }
    return null;
  }

  List<GalleryMedia> get activeItems =>
      items.where((m) => !m.trashed && !m.archived).toList();

  List<DeviceAlbumSummary> get deviceAlbums {
    final map = <String, List<GalleryMedia>>{};
    for (final m in activeItems) {
      for (final folder in (m.deviceAlbums.isEmpty ? [m.deviceAlbum] : m.deviceAlbums)) {
        map.putIfAbsent(folder, () => []).add(m);
      }
    }
    final list = map.entries
        .map((e) => DeviceAlbumSummary(name: e.key, count: e.value.length, cover: e.value.first))
        .toList()
      ..sort((a, b) => b.count.compareTo(a.count));
    return list;
  }

  List<GalleryMedia> get filteredItems {
    var list = items.where((m) {
      switch (section) {
        case LibrarySection.trash:
          return m.trashed;
        case LibrarySection.archive:
          return m.archived && !m.trashed;
        case LibrarySection.favorites:
          return m.favorite && !m.trashed && !m.archived;
        case LibrarySection.all:
          return !m.trashed && !m.archived;
      }
    }).toList();

    if (mediaTypeFilter == MediaTypeFilter.photos) {
      list = list.where((m) => !m.isVideo).toList();
    } else if (mediaTypeFilter == MediaTypeFilter.videos) {
      list = list.where((m) => m.isVideo).toList();
    }

    final f = filter;
    if (f.mediaIds != null) {
      final set = f.mediaIds!.toSet();
      list = list.where((m) => set.contains(m.id)).toList();
    }
    if (f.personId != null) {
      list = list.where((m) => m.personIds.contains(f.personId)).toList();
    }
    if (f.personIds != null && f.personIds!.isNotEmpty) {
      list = list.where((m) => f.personIds!.every(m.personIds.contains)).toList();
    }
    if (f.deviceAlbum != null) {
      final d = f.deviceAlbum!.toLowerCase();
      list = list.where((m) => m.deviceAlbum.toLowerCase() == d || m.deviceAlbums.any((a) => a.toLowerCase() == d)).toList();
    }
    if (f.timeOfDay != null) {
      list = list.where((m) => m.timeOfDay.toLowerCase() == f.timeOfDay!.toLowerCase()).toList();
    }
    if (f.season != null) {
      list = list.where((m) => m.season.toLowerCase() == f.season!.toLowerCase()).toList();
    }
    if (f.year != null) {
      list = list.where((m) => m.date.year.toString() == f.year).toList();
    }
    if (f.monthLabel != null) {
      list = list.where((m) => formatMonthYear(m.date) == f.monthLabel).toList();
    }
    if (f.category != null) {
      list = list.where((m) => m.category.toLowerCase() == f.category!.toLowerCase()).toList();
    }
    if (f.orientation != null) {
      list = list.where((m) => m.orientation.toLowerCase() == f.orientation!.toLowerCase()).toList();
    }
    if (f.tag != null) {
      final tg = f.tag!.toLowerCase();
      list = list.where((m) => m.tags.any((t) => t.toLowerCase() == tg)).toList();
    }
    if (f.gpsOnly == true) {
      list = list.where((m) => m.place.hasLocation).toList();
    }
    if (f.albumId != null) {
      final alb = albumById(f.albumId!);
      final set = alb?.mediaIds.toSet() ?? {};
      list = list.where((m) => set.contains(m.id)).toList();
    }

    final q = searchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      final terms = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
      list = list.where((m) {
        final names = m.personIds.map((pid) => personById(pid)?.name ?? '').join(' ');
        final hay = [
          m.title,
          m.isVideo ? 'video clip movie' : 'photo image',
          m.category,
          m.deviceAlbum,
          m.deviceAlbums.join(' '),
          m.timeOfDay,
          m.season,
          m.orientation,
          m.tags.join(' '),
          names,
          formatMonthYear(m.date),
          m.date.year.toString(),
        ].join(' ').toLowerCase();
        return terms.every(hay.contains);
      }).toList();
    }

    list.sort((a, b) {
      switch (sort) {
        case GallerySort.oldest:
          return a.date.compareTo(b.date);
        case GallerySort.title:
          return a.title.compareTo(b.title);
        case GallerySort.duration:
          return b.durationSeconds.compareTo(a.durationSeconds);
        case GallerySort.newest:
          return b.date.compareTo(a.date);
      }
    });

    return list;
  }

  // Navigation & Filters
  void setTab(int idx) {
    currentTab = idx;
    notifyListeners();
  }

  void setMediaTypeFilter(MediaTypeFilter next) {
    mediaTypeFilter = next;
    notifyListeners();
  }

  void openSection(LibrarySection sec) {
    section = sec;
    filter = const ActiveFilter();
    mediaTypeFilter = MediaTypeFilter.all;
    selectedIds.clear();
    currentTab = 0;
    notifyListeners();
  }

  void applyFilter(ActiveFilter next) {
    filter = next;
    section = LibrarySection.all;
    selectedIds.clear();
    currentTab = 0;
    notifyListeners();
  }

  void clearFilters() {
    filter = const ActiveFilter();
    mediaTypeFilter = MediaTypeFilter.all;
    searchQuery = '';
    section = LibrarySection.all;
    notifyListeners();
  }

  void setSearch(String q) {
    searchQuery = q;
    if (q.trim().isNotEmpty && currentTab != 0) currentTab = 0;
    notifyListeners();
  }

  void setSort(GallerySort s) {
    sort = s;
    notifyListeners();
  }

  void toggleGridDensity() {
    compactGrid = !compactGrid;
    notifyListeners();
  }

  // Mutations (virtual overlays — never alter original files without explicit delete confirmation)
  void toggleSelect(String id) {
    if (selectedIds.contains(id)) {
      selectedIds.remove(id);
    } else {
      selectedIds.add(id);
    }
    notifyListeners();
  }

  void clearSelection() {
    selectedIds.clear();
    notifyListeners();
  }

  void toggleFavorite(String id) {
    final m = mediaById(id);
    if (m == null) return;
    pushHistory('Toggle favorite "${m.title}"');
    m.favorite = !m.favorite;
    _overlayFor(id).favorite = m.favorite;
    _persist();
    notifyListeners();
  }

  void toggleArchive(String id) {
    final m = mediaById(id);
    if (m == null) return;
    pushHistory('${m.archived ? 'Unarchive' : 'Archive'} "${m.title}"');
    m.archived = !m.archived;
    _overlayFor(id).archived = m.archived;
    _persist();
    notifyListeners();
  }

  void toggleTrash(String id) {
    final m = mediaById(id);
    if (m == null) return;
    pushHistory('${m.trashed ? 'Restore' : 'Trash'} "${m.title}"');
    m.trashed = !m.trashed;
    if (m.trashed) m.archived = false;
    final ov = _overlayFor(id);
    ov.trashed = m.trashed;
    ov.archived = m.archived;
    _persist();
    notifyListeners();
  }

  void renameMedia(String id, String title) {
    final m = mediaById(id);
    final t = title.trim();
    if (m == null || t.isEmpty) return;
    pushHistory('Rename "${m.title}"');
    m.title = t;
    _overlayFor(id).customTitle = t;
    _persist();
    notifyListeners();
  }

  void addTag(String id, String tag) {
    final m = mediaById(id);
    final t = tag.trim().toLowerCase().replaceAll('#', '');
    if (m == null || t.isEmpty || m.tags.contains(t)) return;
    pushHistory('Add tag #$t');
    m.tags.add(t);
    _overlayFor(id).tags = List<String>.from(m.tags);
    _persist();
    notifyListeners();
  }

  void removeTag(String id, String tag) {
    final m = mediaById(id);
    if (m == null) return;
    pushHistory('Remove tag #$tag');
    m.tags.remove(tag);
    _overlayFor(id).tags = List<String>.from(m.tags);
    _persist();
    notifyListeners();
  }

  PersonCluster createPerson(String name, {GalleryMedia? cover}) {
    final n = name.trim();
    pushHistory('Add person "$n"');
    final person = PersonCluster(
      id: 'per_${DateTime.now().millisecondsSinceEpoch}',
      name: n,
      coverAssetId: cover?.assetId,
      coverFilePath: cover?.localFilePath,
    );
    people.add(person);
    _persist();
    notifyListeners();
    return person;
  }

  void renamePerson(String pid, String newName) {
    final person = personById(pid);
    final n = newName.trim();
    if (person == null || n.isEmpty) return;
    pushHistory('Rename "${person.name}" to "$n"');
    person.name = n;
    _persist();
    notifyListeners();
  }

  void deletePerson(String pid) {
    final person = personById(pid);
    if (person == null) return;
    pushHistory('Delete person "${person.name}"');
    people.removeWhere((p) => p.id == pid);
    for (final m in items) {
      if (m.personIds.remove(pid)) {
        _overlayFor(m.id).personIds = List<String>.from(m.personIds);
      }
    }
    _persist();
    notifyListeners();
  }

  void togglePersonOnMedia(String mediaId, String personId, bool assign) {
    final m = mediaById(mediaId);
    if (m == null) return;
    pushHistory('Update people tag');
    if (assign && !m.personIds.contains(personId)) {
      m.personIds.add(personId);
      final person = personById(personId);
      if (person != null && person.coverAssetId == null && person.coverFilePath == null) {
        person.coverAssetId = m.assetId;
        person.coverFilePath = m.localFilePath;
      }
    }
    if (!assign) m.personIds.remove(personId);
    _overlayFor(mediaId).personIds = List<String>.from(m.personIds);
    _persist();
    notifyListeners();
  }

  void toggleMediaInAlbum(String mediaId, String albId, bool include) {
    final alb = albumById(albId);
    if (alb == null) return;
    pushHistory('Update album "${alb.name}"');
    if (include && !alb.mediaIds.contains(mediaId)) alb.mediaIds.add(mediaId);
    if (!include) alb.mediaIds.remove(mediaId);
    _persist();
    notifyListeners();
  }

  void createAlbum(String name, String desc, [List<String> initialIds = const []]) {
    final n = name.trim();
    if (n.isEmpty) return;
    pushHistory('Create album "$n"');
    albums.add(PhotoAlbum(
      id: 'alb_${DateTime.now().millisecondsSinceEpoch}',
      name: n,
      desc: desc.trim(),
      mediaIds: List<String>.from(initialIds),
    ));
    selectedIds.clear();
    _persist();
    notifyListeners();
  }

  void deleteAlbum(String albId) {
    final alb = albumById(albId);
    if (alb == null) return;
    pushHistory('Delete album "${alb.name}"');
    albums.removeWhere((a) => a.id == albId);
    if (filter.albumId == albId) filter = const ActiveFilter();
    _persist();
    notifyListeners();
  }

  void bulkFavorite() {
    if (selectedIds.isEmpty) return;
    pushHistory('Favorite ${selectedIds.length} item(s)');
    for (final id in selectedIds) {
      final m = mediaById(id);
      if (m != null) {
        m.favorite = true;
        _overlayFor(id).favorite = true;
      }
    }
    selectedIds.clear();
    _persist();
    notifyListeners();
  }

  void bulkArchive() {
    if (selectedIds.isEmpty) return;
    pushHistory('Archive ${selectedIds.length} item(s)');
    for (final id in selectedIds) {
      final m = mediaById(id);
      if (m != null) {
        m.archived = !m.archived;
        _overlayFor(id).archived = m.archived;
      }
    }
    selectedIds.clear();
    _persist();
    notifyListeners();
  }

  void bulkTrash() {
    if (selectedIds.isEmpty) return;
    final restoring = section == LibrarySection.trash;
    pushHistory('${restoring ? 'Restore' : 'Trash'} ${selectedIds.length} item(s)');
    for (final id in selectedIds) {
      final m = mediaById(id);
      if (m != null) {
        m.trashed = !restoring;
        final ov = _overlayFor(id);
        ov.trashed = m.trashed;
        if (m.trashed) {
          m.archived = false;
          ov.archived = false;
        }
      }
    }
    selectedIds.clear();
    _persist();
    notifyListeners();
  }

  void restoreAllTrash() {
    pushHistory('Restore all trash');
    for (final m in items) {
      if (m.trashed) {
        m.trashed = false;
        _overlayFor(m.id).trashed = false;
      }
    }
    section = LibrarySection.all;
    _persist();
    notifyListeners();
  }

  void syncOverlaysFromItems() {
    for (final m in items) {
      final ov = _overlayFor(m.id);
      ov.customTitle = m.title;
      ov.favorite = m.favorite;
      ov.archived = m.archived;
      ov.trashed = m.trashed;
      ov.tags = List<String>.from(m.tags);
      ov.personIds = List<String>.from(m.personIds);
    }
    _persist();
    notifyListeners();
  }
}
