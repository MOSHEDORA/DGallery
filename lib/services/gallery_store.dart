import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:photo_manager/photo_manager.dart' hide PermissionState;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/gallery_models.dart';
import 'background_scan_service.dart';
import 'face_recognition_service.dart';
import 'local_llm_service.dart';
import 'media_intelligence_service.dart';
import 'smart_category_service.dart';

class SmartCategorySummary {
  final SmartCategoryMeta meta;
  final int count;
  final GalleryMedia cover;

  const SmartCategorySummary({
    required this.meta,
    required this.count,
    required this.cover,
  });
}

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

class CitySummary {
  final String city;
  final String? country;
  final int count;
  final double mapX;
  final double mapY;
  final GalleryMedia cover;

  const CitySummary({
    required this.city,
    this.country,
    required this.count,
    required this.mapX,
    required this.mapY,
    required this.cover,
  });
}

class GalleryStore extends ChangeNotifier {
  static const storageKey = 'dgallery_device_overlays_v2';
  static const faceEngineVersion = 4;
  static const _maxAssetsPerAlbum = 400;

  PermissionState permissionState = PermissionState.loading;
  bool isScanning = false;
  String? scanError;

  // Live background intelligence progress
  bool isAnalyzingFaces = false;
  int faceDone = 0;
  int faceTotal = 0;
  int faceFailedCount = 0;
  String? lastFaceError;

  // Live person identity clustering progress
  bool isClusteringPeople = false;
  int clusterDone = 0;
  int clusterTotal = 0;
  String? lastClusterError;
  double personMatchThreshold = FaceClusterEngine.balancedThreshold;

  // Live smart content categorization progress (QR, Aadhaar, Docs, Bills, Scenes)
  bool isScanningCategories = false;
  int smartDone = 0;
  int smartTotal = 0;
  int smartFailedCount = 0;
  String? lastSmartError;

  bool isResolvingLocations = false;
  int locDone = 0;
  int locTotal = 0;

  bool _analysisCancelRequested = false;
  bool _stopFacesRequested = false;
  bool _stopClusterRequested = false;
  bool _stopSmartRequested = false;

  final MediaIntelligenceService _intelligence = MediaIntelligenceService();
  final FaceRecognitionService faceRec = FaceRecognitionService();
  final SmartCategoryScanner _smartScanner = SmartCategoryScanner();
  final LocalLlmService llm = LocalLlmService();
  final BackgroundScanService bgScan = BackgroundScanService();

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

  Future<void> init({bool autoScan = true}) async {
    await _loadOverlays();
    unawaited(faceRec.loadCache());
    unawaited(llm.init());
    unawaited(bgScan.initialize());
    if (messages.isEmpty) seedWelcomeMessage();
    if (autoScan) {
      await scanDeviceMedia(requestPermission: true);
    } else {
      permissionState = PermissionState.granted;
    }
    notifyListeners();
  }

  /// Refreshes overlays, face embeddings & background-scan status after the
  /// headless Android WorkManager worker runs while the app was closed.
  Future<void> reloadBackgroundProgress() async {
    await _loadOverlays(reloadPrefs: true);
    await faceRec.loadCache();
    await bgScan.reloadStatus();
    notifyListeners();
  }

  @override
  void dispose() {
    _analysisCancelRequested = true;
    _stopClusterRequested = true;
    _stopSmartRequested = true;
    _intelligence.dispose();
    faceRec.dispose();
    _smartScanner.dispose();
    llm.dispose();
    bgScan.dispose();
    super.dispose();
  }

  Future<void> _loadOverlays({bool reloadPrefs = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (reloadPrefs) {
        try {
          await prefs.reload();
        } catch (_) {}
      }
      final raw = prefs.getString(storageKey);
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
      'faceEngineVersion': faceEngineVersion,
      'personMatchThreshold': personMatchThreshold,
      'people': people.map((p) => p.toJson()).toList(),
      'albums': albums.map((a) => a.toJson()).toList(),
      'overlays': cleaned,
      'geocodeCache': _intelligence.exportGeocodeCache(),
    });
  }

  void _restoreOverlaysFromJson(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final savedFaceVer = (map['faceEngineVersion'] as num?)?.toInt() ?? 1;
    final savedThr = (map['personMatchThreshold'] as num?)?.toDouble();
    if (savedThr != null && savedThr >= 0.30 && savedThr <= 0.85) {
      personMatchThreshold = savedThr;
    }
    people = (map['people'] as List? ?? const [])
        .map((e) => PersonCluster.fromJson(e as Map<String, dynamic>))
        .toList();
    albums = (map['albums'] as List? ?? const [])
        .map((e) => PhotoAlbum.fromJson(e as Map<String, dynamic>))
        .toList();
    _overlays.clear();
    final ov = map['overlays'] as Map<String, dynamic>? ?? const {};
    ov.forEach((k, v) {
      final parsed = MediaOverlay.fromJson(v as Map<String, dynamic>);
      if (savedFaceVer < faceEngineVersion) {
        // Re-scan photos that were previously analyzed by the old fast/silent-fail engine
        parsed.faceScanned = false;
        parsed.faceCount = null;
        parsed.hasSmilingFace = false;
        parsed.detectedFaces = [];
      }
      _overlays[k] = parsed;
    });
    final gc = map['geocodeCache'] as Map<String, dynamic>?;
    if (gc != null) _intelligence.loadGeocodeCache(gc);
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
        if (ov.faceScanned) {
          m.faceCount = ov.faceCount;
          m.hasSmilingFace = ov.hasSmilingFace;
          m.detectedFaces = List<DetectedFaceBox>.from(ov.detectedFaces);
        }
        m.smartScanned = ov.smartScanned;
        m.smartCategories
          ..clear()
          ..addAll(ov.smartCategories);
        if (ov.lat != null && ov.lng != null) {
          m.place.hasLocation = true;
          m.place.lat = ov.lat;
          m.place.lng = ov.lng;
        }
        if (ov.city != null && ov.city!.isNotEmpty) {
          m.place.city = ov.city;
          m.place.region = ov.region;
          m.place.country = ov.country;
          m.place.hasLocation = true;
          m.place.label = m.place.displayPlace;
        }
      }
    }
  }

  MediaOverlay _overlayFor(String id) => _overlays.putIfAbsent(id, () => MediaOverlay());

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, _serializeOverlays());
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

  /// Scans internal device storage for ALL images and videos, then automatically
  /// starts on-device GPS resolution (fixing Android 10+ latlngAsync) & ML Kit face categorization.
  Future<void> scanDeviceMedia({bool requestPermission = true, bool runAnalysis = true}) async {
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
        if (path.isAll) continue;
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

      final loaded = <GalleryMedia>[];
      byId.forEach((id, media) {
        final folderList = albumsById[id]?.toList() ?? [media.deviceAlbum];
        final ov = _overlays[id];
        final place = media.place;
        if (ov?.lat != null && ov?.lng != null) {
          place.hasLocation = true;
          place.lat = ov!.lat;
          place.lng = ov.lng;
        }
        if (ov?.city != null && ov!.city!.isNotEmpty) {
          place.city = ov.city;
          place.region = ov.region;
          place.country = ov.country;
          place.hasLocation = true;
          place.label = place.displayPlace;
        }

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
          place: place,
          personIds: ov != null ? List<String>.from(ov.personIds) : [],
          category: media.category,
          tags: ov != null ? List<String>.from(ov.tags) : [],
          favorite: ov?.favorite ?? false,
          archived: ov?.archived ?? false,
          trashed: ov?.trashed ?? false,
          width: media.width,
          height: media.height,
          mimeType: media.mimeType,
          faceCount: (ov?.faceScanned ?? false) ? ov!.faceCount : null,
          hasSmilingFace: ov?.hasSmilingFace ?? false,
          detectedFaces: ov != null ? List<DetectedFaceBox>.from(ov.detectedFaces) : [],
          smartScanned: ov?.smartScanned ?? false,
          smartCategories: ov != null ? List<String>.from(ov.smartCategories) : [],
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

    if (runAnalysis && items.isNotEmpty) {
      // Start face detection immediately in parallel so slow/offline GPS lookup never stalls it!
      Future.microtask(() => analyzeAllFaces());
      Future.microtask(() => resolveAllLocations());
      Future.microtask(() => analyzeSmartCategories());
    }
  }

  void stopFaceAnalysis() {
    _stopFacesRequested = true;
    _stopClusterRequested = true;
  }

  void stopPersonClustering() {
    _stopClusterRequested = true;
  }

  void stopSmartCategoryScan() {
    _stopSmartRequested = true;
  }

  /// Runs 100% offline ML Kit OCR, QR/Barcode scanning, and scene labeling across
  /// photos & videos to auto-categorize Aadhaar, PAN, Passports, Driving Licences,
  /// QR Codes, UPI Payments, Bills & Receipts, Tickets, Documents, Food, Pets, etc.
  /// Raw OCR text and QR payloads are NEVER persisted.
  Future<void> analyzeSmartCategories({bool force = false}) async {
    if (isScanningCategories) return;
    final targets = items.where((m) {
      if (m.trashed) return false;
      if (force) return true;
      final ov = _overlays[m.id];
      return ov == null || !ov.smartScanned;
    }).toList();

    if (targets.isEmpty) return;

    _stopSmartRequested = false;
    isScanningCategories = true;
    smartDone = 0;
    smartTotal = targets.length;
    smartFailedCount = 0;
    lastSmartError = null;
    notifyListeners();

    var dirty = false;
    for (final m in targets) {
      if (_analysisCancelRequested || _stopSmartRequested) break;
      final ov = _overlayFor(m.id);
      final res = await _smartScanner.analyzeMedia(m, videoFrameUs: ov.bestVideoFrameUs);
      if (res.failed) {
        smartFailedCount++;
        lastSmartError = res.errorMessage;
      } else {
        ov.smartScanned = true;
        ov.smartCategories = List<String>.from(res.categories);
        m.smartScanned = true;
        m.smartCategories
          ..clear()
          ..addAll(res.categories);
        dirty = true;
      }
      smartDone++;
      if (smartDone % 3 == 0 || smartDone == smartTotal) {
        notifyListeners();
        if (dirty && (smartDone % 6 == 0 || smartDone == smartTotal)) {
          await _persist();
          dirty = false;
        }
      }
      // Small yield keeps UI responsive and battery draw gentle
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }

    if (dirty) await _persist();
    isScanningCategories = false;
    _stopSmartRequested = false;
    notifyListeners();
  }

  Future<SmartScanResult> rescanSingleSmartCategory(String mediaId) async {
    final m = mediaById(mediaId);
    if (m == null) return const SmartScanResult(categories: []);
    final ov = _overlayFor(m.id);
    final res = await _smartScanner.analyzeMedia(m, videoFrameUs: ov.bestVideoFrameUs);
    if (!res.failed) {
      ov.smartScanned = true;
      ov.smartCategories = List<String>.from(res.categories);
      m.smartScanned = true;
      m.smartCategories
        ..clear()
        ..addAll(res.categories);
      await _persist();
      notifyListeners();
    } else {
      lastSmartError = res.errorMessage;
      notifyListeners();
    }
    return res;
  }

  void toggleSmartCategoryOnMedia(String mediaId, String categoryId, bool enabled) {
    final m = mediaById(mediaId);
    if (m == null) return;
    pushHistory('Update category');
    if (enabled) {
      if (!m.smartCategories.contains(categoryId)) m.smartCategories.add(categoryId);
    } else {
      m.smartCategories.remove(categoryId);
    }
    final ov = _overlayFor(mediaId);
    ov.smartScanned = true;
    m.smartScanned = true;
    ov.smartCategories = List<String>.from(m.smartCategories);
    _persist();
    notifyListeners();
  }

  /// Resolves real GPS coordinates (`latlngAsync` + EXIF fallback) & city names for unscanned items.
  Future<void> resolveAllLocations({bool force = false}) async {
    if (isResolvingLocations) return;
    final targets = items.where((m) {
      if (m.trashed) return false;
      if (force) return true;
      final ov = _overlays[m.id];
      return ov == null || !ov.locationChecked;
    }).toList();

    if (targets.isEmpty) return;

    isResolvingLocations = true;
    locDone = 0;
    locTotal = targets.length;
    notifyListeners();

    var dirty = false;
    for (final m in targets) {
      if (_analysisCancelRequested) break;
      final resolved = await _intelligence.extractLocation(m);
      final ov = _overlayFor(m.id);
      ov.locationChecked = true;
      if (resolved != null) {
        m.place.hasLocation = true;
        m.place.lat = resolved.lat;
        m.place.lng = resolved.lng;
        m.place.city = resolved.city;
        m.place.region = resolved.region;
        m.place.country = resolved.country;
        m.place.label = m.place.displayPlace;

        ov.lat = resolved.lat;
        ov.lng = resolved.lng;
        ov.city = resolved.city;
        ov.region = resolved.region;
        ov.country = resolved.country;
        dirty = true;
      }
      locDone++;
      if (locDone % 5 == 0 || locDone == locTotal) {
        notifyListeners();
        if (dirty) {
          await _persist();
          dirty = false;
        }
      }
    }

    if (dirty) await _persist();
    isResolvingLocations = false;
    notifyListeners();
  }

  /// Runs multi-pass offline Google ML Kit Accurate Face Detection across ALL photos
  /// and videos to auto-categorize Single, Two-Person, Group, Smiling & No-People items,
  /// then clusters detected faces into People (`Person 1`, `Person 2`, …).
  /// Errors are tracked honestly and never poisoned into cached `0 faces`.
  Future<void> analyzeAllFaces({bool force = false}) async {
    if (isAnalyzingFaces) return;
    final targets = items.where((m) {
      if (m.trashed) return false;
      if (force) return true;
      final ov = _overlays[m.id];
      return ov == null || !ov.faceScanned;
    }).toList();

    if (targets.isEmpty) {
      // Even if all faces are already detected, make sure un-clustered faces get grouped.
      unawaited(autoGroupByPerson(force: false));
      return;
    }

    _stopFacesRequested = false;
    isAnalyzingFaces = true;
    faceDone = 0;
    faceTotal = targets.length;
    faceFailedCount = 0;
    lastFaceError = null;
    notifyListeners();

    var dirty = false;
    var foundAnyFaces = false;
    for (final m in targets) {
      if (_analysisCancelRequested || _stopFacesRequested) break;
      final result = await _intelligence.detectFaces(m);
      if (result.failed) {
        // Never mark failed photos as `faceScanned = true, faceCount = 0`!
        faceFailedCount++;
        lastFaceError = result.errorMessage;
      } else {
        final ov = _overlayFor(m.id);
        ov.faceScanned = true;
        ov.bestVideoFrameUs = result.videoFrameUs;
        m.faceCount = result.faceCount;
        m.hasSmilingFace = result.hasSmilingFace;
        m.detectedFaces = result.boxes;

        ov.faceCount = result.faceCount;
        ov.hasSmilingFace = result.hasSmilingFace;
        ov.detectedFaces = result.boxes;
        if (result.faceCount > 0) {
          ov.embeddingsChecked = false;
          foundAnyFaces = true;
        }
        dirty = true;
      }
      faceDone++;
      if (faceDone % 3 == 0 || faceDone == faceTotal) {
        notifyListeners();
        if (dirty && (faceDone % 6 == 0 || faceDone == faceTotal)) {
          await _persist();
          dirty = false;
        }
      }
    }

    if (dirty) await _persist();
    isAnalyzingFaces = false;
    final cancelled = _analysisCancelRequested || _stopFacesRequested;
    _stopFacesRequested = false;
    notifyListeners();

    if (!cancelled && foundAnyFaces) {
      await autoGroupByPerson(force: false);
    }
  }

  /// Extracts on-device MobileFaceNet 192-D embeddings for detected faces (photos & videos)
  /// and automatically groups matching faces into Person clusters (`Person 1`, `Person 2`, …).
  Future<void> autoGroupByPerson({bool force = false}) async {
    if (isClusteringPeople) return;
    final targets = items.where((m) {
      if (m.trashed) return false;
      if ((m.faceCount ?? 0) <= 0 || m.detectedFaces.isEmpty) return false;
      if (force) return true;
      final ov = _overlays[m.id];
      return ov == null || !ov.embeddingsChecked || !faceRec.embeddingsByMedia.containsKey(m.id);
    }).toList();

    if (targets.isEmpty) {
      if (force && faceRec.embeddingsByMedia.isNotEmpty) {
        await reclusterWithThreshold(personMatchThreshold);
      }
      return;
    }

    _stopClusterRequested = false;
    isClusteringPeople = true;
    clusterDone = 0;
    clusterTotal = targets.length;
    lastClusterError = null;
    notifyListeners();

    final loaded = await faceRec.ensureLoaded();
    if (!loaded) {
      lastClusterError = faceRec.lastLoadError ?? 'Face recognition model failed to load';
      isClusteringPeople = false;
      notifyListeners();
      return;
    }

    var dirty = false;
    for (final m in targets) {
      if (_analysisCancelRequested || _stopClusterRequested) break;
      try {
        final ov = _overlayFor(m.id);
        final vecs = await faceRec.extractEmbeddingsForMedia(
          m,
          m.detectedFaces,
          videoFrameUs: ov.bestVideoFrameUs,
        );

        final storedList = <StoredFaceEmbedding>[];
        for (var i = 0; i < m.detectedFaces.length; i++) {
          final box = m.detectedFaces[i];
          final vec = i < vecs.length ? vecs[i] : null;
          if (vec == null || vec.isEmpty) continue;

          final (pid, _) = FaceClusterEngine.assignOrCreateCluster(
            rawEmbedding: vec,
            people: people,
            centroids: faceRec.centroids,
            threshold: personMatchThreshold,
            coverAssetId: m.assetId,
            coverFilePath: m.localFilePath,
            faceBox: box,
            videoFrameUs: ov.bestVideoFrameUs,
          );
          box.personId = pid;
          if (!m.personIds.contains(pid)) m.personIds.add(pid);
          storedList.add(StoredFaceEmbedding(
            boxIndex: i,
            personId: pid,
            embedding: vec,
            x: box.x,
            y: box.y,
            w: box.w,
            h: box.h,
            videoFrameUs: ov.bestVideoFrameUs,
          ));
        }

        if (storedList.isNotEmpty) {
          faceRec.embeddingsByMedia[m.id] = storedList;
        }
        ov.embeddingsChecked = true;
        ov.personIds = List<String>.from(m.personIds);
        ov.detectedFaces = List<DetectedFaceBox>.from(m.detectedFaces);
        dirty = true;
      } catch (e) {
        lastClusterError = e.toString();
      }

      clusterDone++;
      if (clusterDone % 3 == 0 || clusterDone == clusterTotal) {
        notifyListeners();
        if (dirty && (clusterDone % 9 == 0 || clusterDone == clusterTotal)) {
          await _persist();
          await faceRec.saveCache();
          dirty = false;
        }
      }
      // Small yield keeps UI snappy & battery gentle
      await Future<void>.delayed(const Duration(milliseconds: 12));
    }

    if (dirty) {
      await _persist();
      await faceRec.saveCache();
    }
    isClusteringPeople = false;
    _stopClusterRequested = false;
    notifyListeners();
  }

  /// Instantly re-groups all cached face embeddings with a new similarity threshold
  /// (zero image re-decoding!). User-renamed & hidden people stay anchored.
  Future<void> reclusterWithThreshold(double threshold) async {
    final safeThr = threshold.clamp(0.40, 0.78);
    personMatchThreshold = safeThr;

    if (faceRec.embeddingsByMedia.isEmpty) {
      await _persist();
      notifyListeners();
      return;
    }

    pushHistory('Re-group people');
    final mediaByIdMap = {for (final m in items) m.id: m};

    FaceClusterEngine.reclusterAll(
      embeddingsByMedia: faceRec.embeddingsByMedia,
      people: people,
      centroids: faceRec.centroids,
      threshold: safeThr,
      assetIdForMedia: (id) => mediaByIdMap[id]?.assetId,
      filePathForMedia: (id) => mediaByIdMap[id]?.localFilePath,
    );

    // Sync assigned personIds back onto every media item & overlay
    final preservedManualIds = {for (final p in people.where((x) => !x.autoGenerated)) p.id};
    for (final m in items) {
      final stored = faceRec.embeddingsByMedia[m.id];
      if (stored == null || stored.isEmpty) continue;
      final keepManual = m.personIds.where(preservedManualIds.contains).toSet();
      for (final f in stored) {
        if (f.personId != null) {
          keepManual.add(f.personId!);
          if (f.boxIndex >= 0 && f.boxIndex < m.detectedFaces.length) {
            m.detectedFaces[f.boxIndex].personId = f.personId;
          }
        }
      }
      m.personIds
        ..clear()
        ..addAll(keepManual);
      final ov = _overlayFor(m.id);
      ov.personIds = List<String>.from(m.personIds);
      ov.detectedFaces = List<DetectedFaceBox>.from(m.detectedFaces);
    }

    await _persist();
    await faceRec.saveCache();
    notifyListeners();
  }

  /// Runs deep multi-angle (photos) or multi-frame (videos) face detection on one item
  /// and extracts its face identity embeddings immediately.
  Future<FaceDetectionResult> rescanSinglePhotoFaces(String mediaId, {bool deepScan = true}) async {
    final m = mediaById(mediaId);
    if (m == null) {
      return const FaceDetectionResult(faceCount: 0, hasSmilingFace: false, boxes: []);
    }
    final result = await _intelligence.detectFaces(m, deepScan: deepScan);
    if (!result.failed) {
      final ov = _overlayFor(m.id);
      ov.faceScanned = true;
      ov.faceCount = result.faceCount;
      ov.hasSmilingFace = result.hasSmilingFace;
      ov.detectedFaces = result.boxes;
      ov.bestVideoFrameUs = result.videoFrameUs;
      ov.embeddingsChecked = false;

      m.faceCount = result.faceCount;
      m.hasSmilingFace = result.hasSmilingFace;
      m.detectedFaces = result.boxes;

      if (result.faceCount > 0) {
        final ok = await faceRec.ensureLoaded();
        if (ok) {
          final vecs = await faceRec.extractEmbeddingsForMedia(
            m,
            m.detectedFaces,
            videoFrameUs: result.videoFrameUs,
          );
          final stored = <StoredFaceEmbedding>[];
          for (var i = 0; i < m.detectedFaces.length; i++) {
            final vec = i < vecs.length ? vecs[i] : null;
            if (vec == null || vec.isEmpty) continue;
            final box = m.detectedFaces[i];
            final (pid, _) = FaceClusterEngine.assignOrCreateCluster(
              rawEmbedding: vec,
              people: people,
              centroids: faceRec.centroids,
              threshold: personMatchThreshold,
              coverAssetId: m.assetId,
              coverFilePath: m.localFilePath,
              faceBox: box,
              videoFrameUs: result.videoFrameUs,
            );
            box.personId = pid;
            if (!m.personIds.contains(pid)) m.personIds.add(pid);
            stored.add(StoredFaceEmbedding(
              boxIndex: i,
              personId: pid,
              embedding: vec,
              x: box.x,
              y: box.y,
              w: box.w,
              h: box.h,
              videoFrameUs: result.videoFrameUs,
            ));
          }
          if (stored.isNotEmpty) {
            faceRec.embeddingsByMedia[m.id] = stored;
            await faceRec.saveCache();
          }
          ov.embeddingsChecked = true;
          ov.personIds = List<String>.from(m.personIds);
          ov.detectedFaces = List<DetectedFaceBox>.from(m.detectedFaces);
        }
      } else {
        faceRec.removeMedia(m.id);
        await faceRec.saveCache();
      }

      await _persist();
      notifyListeners();
    } else {
      lastFaceError = result.errorMessage;
      notifyListeners();
    }
    return result;
  }

  /// Lets users manually override a photo or video's Single / Two-Person / Group / No People classification.
  void setManualFaceCount(String mediaId, int count) {
    final m = mediaById(mediaId);
    if (m == null) return;
    final safe = count.clamp(0, 50);
    final ov = _overlayFor(m.id);
    ov.faceScanned = true;
    ov.faceCount = safe;
    m.faceCount = safe;
    if (safe == 0) {
      m.hasSmilingFace = false;
      m.detectedFaces = [];
      ov.hasSmilingFace = false;
      ov.detectedFaces = [];
      faceRec.removeMedia(m.id);
      unawaited(faceRec.saveCache());
    }
    _persist();
    notifyListeners();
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

      // Analyze face count & EXIF GPS on newly picked photo
      if (!isVideo) {
        final loc = await _intelligence.extractLocation(media);
        if (loc != null) {
          media.place.hasLocation = true;
          media.place.lat = loc.lat;
          media.place.lng = loc.lng;
          media.place.city = loc.city;
          media.place.region = loc.region;
          media.place.country = loc.country;
          media.place.label = media.place.displayPlace;
        }
        final face = await _intelligence.detectFaces(media);
        if (!face.failed) {
          media.faceCount = face.faceCount;
          media.hasSmilingFace = face.hasSmilingFace;
          media.detectedFaces = face.boxes;
        }
        notifyListeners();
      }
      return media;
    } catch (_) {
      return null;
    }
  }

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
            'Hi! I\'m **DGallery Agent**. I analyze your phone\'s real **images & videos** using on-device **ML Kit face detection** and **GPS reverse geocoding**.\n\nTry asking:',
        actions: [
          AgentActionChip(label: 'Single photos', type: 'prompt', payload: 'Show single photos'),
          AgentActionChip(label: 'Two-person photos', type: 'prompt', payload: 'Show two person photos'),
          AgentActionChip(label: 'Group photos', type: 'prompt', payload: 'Show group photos'),
          AgentActionChip(label: 'Summarize', type: 'prompt', payload: 'Summarize my gallery'),
        ],
      ),
    );
  }

  void addMessage(AgentMessage msg) {
    messages.add(msg);
    notifyListeners();
  }

  void updateMessageText(String id, String text, {List<AgentActionChip>? actions}) {
    final idx = messages.indexWhere((m) => m.id == id);
    if (idx < 0) return;
    final old = messages[idx];
    messages[idx] = AgentMessage(
      id: old.id,
      isUser: old.isUser,
      text: text,
      receipt: old.receipt,
      canUndo: old.canUndo,
      previewIds: old.previewIds,
      actions: actions ?? old.actions,
    );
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

  List<GalleryMedia> itemsForPeopleGroup(PeopleGroupFilter g) {
    return activeItems.where((m) {
      final c = m.faceCount;
      if (c == null) return false;
      switch (g) {
        case PeopleGroupFilter.allWithPeople:
          return c >= 1;
        case PeopleGroupFilter.single:
          return c == 1;
        case PeopleGroupFilter.twoPeople:
          return c == 2;
        case PeopleGroupFilter.group:
          return c >= 3;
        case PeopleGroupFilter.smiling:
          return m.hasSmilingFace;
        case PeopleGroupFilter.noPeople:
          return c == 0;
      }
    }).toList();
  }

  List<GalleryMedia> itemsForPerson(String pid) {
    final list = activeItems.where((m) => m.personIds.contains(pid)).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  List<PersonCluster> get visiblePeople {
    final countById = <String, int>{};
    for (final m in activeItems) {
      for (final pid in m.personIds) {
        countById[pid] = (countById[pid] ?? 0) + 1;
      }
    }
    final list = people.where((p) => !p.hidden).toList();
    list.sort((a, b) {
      final ca = countById[a.id] ?? 0;
      final cb = countById[b.id] ?? 0;
      if (cb != ca) return cb.compareTo(ca);
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  List<PersonCluster> get hiddenPeople => people.where((p) => p.hidden).toList();

  List<GalleryMedia> itemsForSmartCategory(String categoryId) {
    final list = activeItems.where((m) => m.smartCategories.contains(categoryId)).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  List<SmartCategorySummary> get smartCategorySummaries {
    final byCat = <String, List<GalleryMedia>>{};
    for (final m in activeItems) {
      for (final cid in m.smartCategories) {
        if (SmartCategoryCatalog.byId(cid) == null) continue;
        byCat.putIfAbsent(cid, () => []).add(m);
      }
    }
    final list = <SmartCategorySummary>[];
    for (final meta in SmartCategoryCatalog.all) {
      final matches = byCat[meta.id];
      if (matches == null || matches.isEmpty) continue;
      matches.sort((a, b) => b.date.compareTo(a.date));
      list.add(SmartCategorySummary(
        meta: meta,
        count: matches.length,
        cover: matches.first,
      ));
    }
    list.sort((a, b) => b.count.compareTo(a.count));
    return list;
  }

  List<CitySummary> get citySummaries {
    final map = <String, List<GalleryMedia>>{};
    for (final m in activeItems) {
      if (!m.place.hasLocation) continue;
      final key = (m.place.city != null && m.place.city!.isNotEmpty)
          ? m.place.city!
          : (m.place.country != null && m.place.country!.isNotEmpty)
              ? m.place.country!
              : '${m.place.lat!.toStringAsFixed(2)}, ${m.place.lng!.toStringAsFixed(2)}';
      map.putIfAbsent(key, () => []).add(m);
    }
    final list = map.entries
        .map((e) => CitySummary(
              city: e.key,
              country: e.value.first.place.country,
              count: e.value.length,
              mapX: e.value.first.place.mapX,
              mapY: e.value.first.place.mapY,
              cover: e.value.first,
            ))
        .toList()
      ..sort((a, b) => b.count.compareTo(a.count));
    return list;
  }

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
    if (f.peopleGroup != null) {
      list = list.where((m) {
        final c = m.faceCount;
        if (c == null) return false;
        switch (f.peopleGroup!) {
          case PeopleGroupFilter.allWithPeople:
            return c >= 1;
          case PeopleGroupFilter.single:
            return c == 1;
          case PeopleGroupFilter.twoPeople:
            return c == 2;
          case PeopleGroupFilter.group:
            return c >= 3;
          case PeopleGroupFilter.smiling:
            return m.hasSmilingFace;
          case PeopleGroupFilter.noPeople:
            return c == 0;
        }
      }).toList();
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
    if (f.city != null) {
      final ci = f.city!.toLowerCase();
      list = list.where((m) {
        final p = m.place;
        return (p.city?.toLowerCase() == ci) ||
            (p.country?.toLowerCase() == ci) ||
            (p.region?.toLowerCase() == ci) ||
            p.displayPlace.toLowerCase().contains(ci);
      }).toList();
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
    if (f.smartCategory != null) {
      list = list.where((m) => m.smartCategories.contains(f.smartCategory)).toList();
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
        final smartLabels = m.smartCategories
            .map((cid) => '${SmartCategoryCatalog.labelFor(cid)} ${SmartCategoryCatalog.shortLabelFor(cid)} $cid')
            .join(' ');
        final hay = [
          m.title,
          m.isVideo ? 'video clip movie' : 'photo image',
          m.category,
          smartLabels,
          m.peopleGroupLabel,
          if (m.hasSmilingFace) 'smiling smile happy',
          m.deviceAlbum,
          m.deviceAlbums.join(' '),
          m.place.city ?? '',
          m.place.region ?? '',
          m.place.country ?? '',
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

  // Mutations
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

  void setManualLocation(String id, String city, String country) {
    final m = mediaById(id);
    final c = city.trim();
    if (m == null || c.isEmpty) return;
    pushHistory('Set location of "${m.title}"');
    m.place.hasLocation = true;
    m.place.city = c;
    m.place.country = country.trim().isEmpty ? null : country.trim();
    m.place.label = m.place.displayPlace;
    final ov = _overlayFor(id);
    ov.locationChecked = true;
    ov.city = m.place.city;
    ov.country = m.place.country;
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

  static int _idSeq = 0;

  PersonCluster createPerson(String name, {GalleryMedia? cover}) {
    final n = name.trim();
    pushHistory('Add person "$n"');
    final person = PersonCluster(
      id: 'per_${DateTime.now().microsecondsSinceEpoch}_${_idSeq++}',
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
    person.autoGenerated = false; // Always preserve user-renamed people on re-clustering
    _persist();
    notifyListeners();
  }

  void toggleHidePerson(String pid) {
    final person = personById(pid);
    if (person == null) return;
    pushHistory('${person.hidden ? 'Show' : 'Hide'} "${person.name}"');
    person.hidden = !person.hidden;
    _persist();
    notifyListeners();
  }

  /// Merges [sourceId] into [targetId], combining their tagged media, face boxes,
  /// and weighted embedding centroid so split clusters unify in one tap.
  void mergePeople(String sourceId, String targetId) {
    if (sourceId == targetId) return;
    final src = personById(sourceId);
    final dst = personById(targetId);
    if (src == null || dst == null) return;

    pushHistory('Merge "${src.name}" into "${dst.name}"');
    faceRec.mergePerson(sourceId, src.faceSamples, targetId, dst.faceSamples);
    dst.faceSamples += src.faceSamples;
    if (!dst.hasFaceCrop && src.hasFaceCrop) {
      dst.coverAssetId = src.coverAssetId;
      dst.coverFilePath = src.coverFilePath;
      dst.coverX = src.coverX;
      dst.coverY = src.coverY;
      dst.coverW = src.coverW;
      dst.coverH = src.coverH;
      dst.coverVideoFrameUs = src.coverVideoFrameUs;
    }

    for (final m in items) {
      var changed = false;
      if (m.personIds.remove(sourceId)) {
        if (!m.personIds.contains(targetId)) m.personIds.add(targetId);
        changed = true;
      }
      for (final f in m.detectedFaces) {
        if (f.personId == sourceId) {
          f.personId = targetId;
          changed = true;
        }
      }
      if (changed) {
        final ov = _overlayFor(m.id);
        ov.personIds = List<String>.from(m.personIds);
        ov.detectedFaces = List<DetectedFaceBox>.from(m.detectedFaces);
      }
    }

    people.removeWhere((p) => p.id == sourceId);
    unawaited(faceRec.saveCache());
    _persist();
    notifyListeners();
  }

  void deletePerson(String pid) {
    final person = personById(pid);
    if (person == null) return;
    pushHistory('Delete person "${person.name}"');
    people.removeWhere((p) => p.id == pid);
    faceRec.removePerson(pid);
    for (final m in items) {
      var changed = false;
      if (m.personIds.remove(pid)) changed = true;
      for (final f in m.detectedFaces) {
        if (f.personId == pid) {
          f.personId = null;
          changed = true;
        }
      }
      if (changed) {
        final ov = _overlayFor(m.id);
        ov.personIds = List<String>.from(m.personIds);
        ov.detectedFaces = List<DetectedFaceBox>.from(m.detectedFaces);
      }
    }
    unawaited(faceRec.saveCache());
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

  void assignPersonToMediaIds(List<String> mediaIds, String personId) {
    final person = personById(personId);
    if (person == null || mediaIds.isEmpty) return;
    pushHistory('Tag "${person.name}" on ${mediaIds.length} photo(s)');
    var changed = 0;
    for (final id in mediaIds) {
      final m = mediaById(id);
      if (m == null) continue;
      if (!m.personIds.contains(personId)) {
        m.personIds.add(personId);
        _overlayFor(id).personIds = List<String>.from(m.personIds);
        if (person.coverAssetId == null && person.coverFilePath == null) {
          person.coverAssetId = m.assetId;
          person.coverFilePath = m.localFilePath;
        }
        changed++;
      }
    }
    if (changed > 0) {
      _persist();
      notifyListeners();
    }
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
      id: 'alb_${DateTime.now().microsecondsSinceEpoch}_${_idSeq++}',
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
