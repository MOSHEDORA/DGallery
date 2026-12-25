import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/seed_data.dart';
import '../models/gallery_models.dart';

class _HistorySnapshot {
  final String label;
  final String jsonState;
  _HistorySnapshot(this.label, this.jsonState);
}

class GalleryStore extends ChangeNotifier {
  static const _storageKey = 'dgallery_mobile_v1';

  List<PersonCluster> people = [];
  List<GalleryPhoto> photos = [];
  List<PhotoAlbum> albums = [];

  int currentTab = 0; // 0=Photos, 1=People, 2=Places, 3=Explore, 4=Albums
  LibrarySection section = LibrarySection.all;
  GallerySort sort = GallerySort.newest;
  ActiveFilter filter = const ActiveFilter();
  String searchQuery = '';
  bool compactGrid = false;

  final Set<String> selectedIds = {};
  List<String> lastResultIds = [];
  final List<_HistorySnapshot> _history = [];
  final List<AgentMessage> messages = [];
  final ImagePicker _picker = ImagePicker();

  bool get canUndo => _history.isNotEmpty;
  String? get lastUndoLabel => _history.isNotEmpty ? _history.last.label : null;

  static const _monthNames = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  static String formatMonthYear(DateTime d) => '${_monthNames[d.month - 1]} ${d.year}';

  static String formatShortDate(DateTime d) =>
      '${_monthNames[d.month - 1].substring(0, 3)} ${d.day}, ${d.year}';

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        _restoreFromJson(raw);
      } else {
        _loadSeed();
      }
    } catch (_) {
      _loadSeed();
    }
    if (messages.isEmpty) seedWelcomeMessage();
    notifyListeners();
  }

  void _loadSeed() {
    people = SeedData.people();
    photos = SeedData.photos();
    albums = SeedData.albums();
  }

  String _serializeState() => jsonEncode({
        'people': people.map((p) => p.toJson()).toList(),
        'photos': photos.map((p) => p.toJson()).toList(),
        'albums': albums.map((a) => a.toJson()).toList(),
      });

  void _restoreFromJson(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    people = (map['people'] as List)
        .map((e) => PersonCluster.fromJson(e as Map<String, dynamic>))
        .toList();
    photos = (map['photos'] as List)
        .map((e) => GalleryPhoto.fromJson(e as Map<String, dynamic>))
        .toList();
    albums = (map['albums'] as List)
        .map((e) => PhotoAlbum.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, _serializeState());
    } catch (_) {}
  }

  void pushHistory(String label) {
    _history.add(_HistorySnapshot(label, _serializeState()));
    if (_history.length > 25) _history.removeAt(0);
  }

  String? undoLast() {
    if (_history.isEmpty) return null;
    final snap = _history.removeLast();
    _restoreFromJson(snap.jsonState);
    _persist();
    notifyListeners();
    return snap.label;
  }

  void seedWelcomeMessage() {
    messages.clear();
    messages.add(
      const AgentMessage(
        id: 'welcome',
        isUser: false,
        text:
            'Hi! I\'m **DGallery Agent**. I know every face, place, time, season, color palette, object, mood, and EXIF detail in your gallery.\n\nAsk a question, filter photos, or tell me to organize & edit — every change supports one-tap **Undo**.',
        actions: [
          AgentActionChip(label: 'Summarize gallery', type: 'prompt', payload: 'Summarize my gallery'),
          AgentActionChip(label: 'Who appears most?', type: 'prompt', payload: 'Who appears most?'),
          AgentActionChip(label: 'Maya at sunset', type: 'prompt', payload: 'Show Maya at sunset'),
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

  GalleryPhoto? photoById(String id) {
    for (final p in photos) {
      if (p.id == id) return p;
    }
    return null;
  }

  PhotoAlbum? albumById(String id) {
    for (final a in albums) {
      if (a.id == id) return a;
    }
    return null;
  }

  List<GalleryPhoto> get activePhotos =>
      photos.where((p) => !p.trashed && !p.archived).toList();

  List<GalleryPhoto> get filteredPhotos {
    var list = photos.where((p) {
      switch (section) {
        case LibrarySection.trash:
          return p.trashed;
        case LibrarySection.archive:
          return p.archived && !p.trashed;
        case LibrarySection.favorites:
          return p.favorite && !p.trashed && !p.archived;
        case LibrarySection.all:
          return !p.trashed && !p.archived;
      }
    }).toList();

    final f = filter;
    if (f.photoIds != null) {
      final set = f.photoIds!.toSet();
      list = list.where((p) => set.contains(p.id)).toList();
    }
    if (f.personId != null) {
      list = list.where((p) => p.faces.any((fc) => fc.personId == f.personId)).toList();
    }
    if (f.personIds != null && f.personIds!.isNotEmpty) {
      list = list
          .where((p) => f.personIds!.every((pid) => p.faces.any((fc) => fc.personId == pid)))
          .toList();
    }
    if (f.place != null) {
      final pl = f.place!.toLowerCase();
      list = list
          .where((p) => p.place.city.toLowerCase() == pl || p.place.venue.toLowerCase().contains(pl))
          .toList();
    }
    if (f.country != null) {
      final co = f.country!.toLowerCase();
      list = list.where((p) => p.place.country.toLowerCase() == co).toList();
    }
    if (f.timeOfDay != null) {
      list = list.where((p) => p.timeOfDay.toLowerCase() == f.timeOfDay!.toLowerCase()).toList();
    }
    if (f.season != null) {
      list = list.where((p) => p.season.toLowerCase() == f.season!.toLowerCase()).toList();
    }
    if (f.monthLabel != null) {
      list = list.where((p) => formatMonthYear(p.date) == f.monthLabel).toList();
    }
    if (f.scene != null) {
      list = list.where((p) => p.scene.toLowerCase() == f.scene!.toLowerCase()).toList();
    }
    if (f.object != null) {
      final ob = f.object!.toLowerCase();
      list = list.where((p) => p.objects.any((o) => o.toLowerCase().contains(ob))).toList();
    }
    if (f.mood != null) {
      list = list.where((p) => p.mood.toLowerCase() == f.mood!.toLowerCase()).toList();
    }
    if (f.colorFamily != null) {
      list = list.where((p) => p.colorFamily.toLowerCase() == f.colorFamily!.toLowerCase()).toList();
    }
    if (f.category != null) {
      list = list.where((p) => p.category.toLowerCase() == f.category!.toLowerCase()).toList();
    }
    if (f.qualityFlag != null) {
      final qf = f.qualityFlag!.toLowerCase();
      list = list.where((p) => p.qualityFlags.any((x) => x.toLowerCase().contains(qf))).toList();
    }
    if (f.camera != null) {
      list = list.where((p) => p.exif.camera.toLowerCase() == f.camera!.toLowerCase()).toList();
    }
    if (f.albumId != null) {
      final alb = albumById(f.albumId!);
      final set = alb?.photoIds.toSet() ?? {};
      list = list.where((p) => set.contains(p.id)).toList();
    }

    final q = searchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      final terms = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
      list = list.where((p) {
        final names = p.faces.map((fc) => personById(fc.personId)?.name ?? '').join(' ');
        final hay = [
          p.title,
          p.caption,
          p.scene,
          p.category,
          p.mood,
          p.colorFamily,
          p.timeOfDay,
          p.season,
          p.place.city,
          p.place.country,
          p.place.venue,
          p.objects.join(' '),
          p.tags.join(' '),
          p.exif.camera,
          names,
          formatMonthYear(p.date),
          p.date.year.toString(),
        ].join(' ').toLowerCase();
        return terms.every(hay.contains);
      }).toList();
    }

    list.sort((a, b) {
      switch (sort) {
        case GallerySort.oldest:
          return a.date.compareTo(b.date);
        case GallerySort.quality:
          return b.qualityScore.compareTo(a.qualityScore);
        case GallerySort.title:
          return a.title.compareTo(b.title);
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

  void openSection(LibrarySection sec) {
    section = sec;
    filter = const ActiveFilter();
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

  // Mutations (all undoable + persisted)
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
    final p = photoById(id);
    if (p == null) return;
    pushHistory('Toggle favorite "${p.title}"');
    p.favorite = !p.favorite;
    _persist();
    notifyListeners();
  }

  void toggleArchive(String id) {
    final p = photoById(id);
    if (p == null) return;
    pushHistory('${p.archived ? 'Unarchive' : 'Archive'} "${p.title}"');
    p.archived = !p.archived;
    _persist();
    notifyListeners();
  }

  void toggleTrash(String id) {
    final p = photoById(id);
    if (p == null) return;
    pushHistory('${p.trashed ? 'Restore' : 'Trash'} "${p.title}"');
    p.trashed = !p.trashed;
    if (p.trashed) p.archived = false;
    _persist();
    notifyListeners();
  }

  void renamePhoto(String id, String title) {
    final p = photoById(id);
    final t = title.trim();
    if (p == null || t.isEmpty) return;
    pushHistory('Rename photo');
    p.title = t;
    _persist();
    notifyListeners();
  }

  void addTag(String id, String tag) {
    final p = photoById(id);
    final t = tag.trim().toLowerCase().replaceAll('#', '');
    if (p == null || t.isEmpty || p.tags.contains(t)) return;
    pushHistory('Add tag #$t');
    p.tags.add(t);
    _persist();
    notifyListeners();
  }

  void removeTag(String id, String tag) {
    final p = photoById(id);
    if (p == null) return;
    pushHistory('Remove tag #$tag');
    p.tags.remove(tag);
    _persist();
    notifyListeners();
  }

  void renamePerson(String pid, String newName) {
    final person = personById(pid);
    final n = newName.trim();
    if (person == null || n.isEmpty) return;
    pushHistory('Rename ${person.name} to $n');
    person.name = n;
    person.unnamed = false;
    _persist();
    notifyListeners();
  }

  void togglePhotoInAlbum(String pid, String albId, bool include) {
    final alb = albumById(albId);
    if (alb == null) return;
    pushHistory('Update album "${alb.name}"');
    if (include && !alb.photoIds.contains(pid)) alb.photoIds.add(pid);
    if (!include) alb.photoIds.remove(pid);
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
      photoIds: List<String>.from(initialIds),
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
    pushHistory('Favorite ${selectedIds.length} photo(s)');
    for (final id in selectedIds) {
      final p = photoById(id);
      if (p != null) p.favorite = true;
    }
    selectedIds.clear();
    _persist();
    notifyListeners();
  }

  void bulkArchive() {
    if (selectedIds.isEmpty) return;
    pushHistory('Archive ${selectedIds.length} photo(s)');
    for (final id in selectedIds) {
      final p = photoById(id);
      if (p != null) p.archived = !p.archived;
    }
    selectedIds.clear();
    _persist();
    notifyListeners();
  }

  void bulkTrash() {
    if (selectedIds.isEmpty) return;
    final restoring = section == LibrarySection.trash;
    pushHistory('${restoring ? 'Restore' : 'Trash'} ${selectedIds.length} photo(s)');
    for (final id in selectedIds) {
      final p = photoById(id);
      if (p != null) p.trashed = !restoring;
    }
    selectedIds.clear();
    _persist();
    notifyListeners();
  }

  void restoreAllTrash() {
    pushHistory('Restore all trash');
    for (final p in photos) {
      p.trashed = false;
    }
    section = LibrarySection.all;
    _persist();
    notifyListeners();
  }

  void emptyTrash() {
    pushHistory('Empty trash');
    photos.removeWhere((p) => p.trashed);
    _persist();
    notifyListeners();
  }

  void resetDemoData() {
    pushHistory('Reset demo library');
    _loadSeed();
    filter = const ActiveFilter();
    section = LibrarySection.all;
    searchQuery = '';
    selectedIds.clear();
    _persist();
    notifyListeners();
  }

  void notifyChanged() {
    _persist();
    notifyListeners();
  }

  /// Imports a photo from the device gallery or camera and auto-categorizes it locally.
  Future<GalleryPhoto?> importFromDevice(ImageSource source) async {
    try {
      final XFile? file = await _picker.pickImage(source: source, maxWidth: 1280, imageQuality: 85);
      if (file == null) return null;

      final bytes = await File(file.path).length();
      final now = DateTime.now();
      final mo = now.month;
      final season = (mo >= 3 && mo <= 5)
          ? 'Spring'
          : (mo >= 6 && mo <= 8)
              ? 'Summer'
              : (mo >= 9 && mo <= 11)
                  ? 'Autumn'
                  : 'Winter';
      final h = now.hour;
      final tod = (h >= 5 && h < 11)
          ? 'Morning'
          : (h >= 11 && h < 16)
              ? 'Midday'
              : (h >= 16 && h < 20)
                  ? 'Golden Hour'
                  : 'Night';

      final lower = file.name.toLowerCase();
      final category = RegExp(r'doc|receipt|scan|screen|note').hasMatch(lower)
          ? 'Document'
          : RegExp(r'food|meal|coffee|dinner|lunch').hasMatch(lower)
              ? 'Food'
              : RegExp(r'dog|cat|pet').hasMatch(lower)
                  ? 'Pets'
                  : source == ImageSource.camera
                      ? 'Camera'
                      : 'Travel';

      final cleanTitle = file.name
          .replaceAll(RegExp(r'\.[^.]+$'), '')
          .replaceAll(RegExp(r'[-_]+'), ' ')
          .trim();

      pushHistory('Import photo');
      final photo = GalleryPhoto(
        id: 'ph_imp_${now.millisecondsSinceEpoch}',
        title: cleanTitle.isEmpty ? 'Imported Photo' : cleanTitle,
        path: file.path,
        isLocalFile: true,
        aspectRatio: 1.0,
        date: now,
        timeOfDay: tod,
        season: season,
        place: PhotoPlace(
          city: 'Current Device',
          country: 'Local Import',
          venue: source == ImageSource.camera ? 'Captured via Camera' : 'Photo Library',
          lat: 19.076,
          lng: 72.8777,
          mapX: 66,
          mapY: 47,
        ),
        faces: const [],
        scene: tod == 'Night' ? 'Night Sky' : 'Outdoor',
        category: category,
        objects: const ['imported photo'],
        mood: tod == 'Golden Hour' ? 'Cozy' : 'Joyful',
        colorFamily: tod == 'Golden Hour' ? 'Warm Amber' : 'Neutral Linen',
        palette: const ['#b8afa1', '#7d7569', '#4f4a42', '#262320'],
        tags: ['imported', season.toLowerCase()],
        caption: 'Imported from device and auto-tagged with time of day ($tod) and season ($season).',
        qualityScore: 88,
        qualityFlags: const ['Imported', 'Sharp'],
        width: 1080,
        height: 1080,
        sizeMb: double.parse((bytes / (1024 * 1024)).clamp(0.1, 99.0).toStringAsFixed(2)),
        exif: PhotoExif(
          camera: source == ImageSource.camera ? 'Device Camera' : 'Device Gallery',
          lens: 'Auto',
          aperture: '—',
          shutter: '—',
          iso: 0,
        ),
      );

      photos.insert(0, photo);
      section = LibrarySection.all;
      filter = const ActiveFilter();
      currentTab = 0;
      _persist();
      addMessage(AgentMessage(
        id: 'm_${now.millisecondsSinceEpoch}',
        isUser: false,
        text: 'Imported **${photo.title}** and auto-categorized it under **${photo.category}**, **$tod**, and **$season**.',
        receipt: 'Added "${photo.title}"',
        canUndo: true,
        previewIds: [photo.id],
      ));
      notifyListeners();
      return photo;
    } catch (_) {
      return null;
    }
  }
}
