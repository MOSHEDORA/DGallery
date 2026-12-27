import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../models/gallery_models.dart';
import 'face_recognition_service.dart';
import 'gallery_store.dart';
import 'media_intelligence_service.dart';
import 'smart_category_service.dart';

const _kPeriodicUniqueName = 'dgallery_bg_periodic_scan';
const _kOneOffUniqueName = 'dgallery_bg_once_scan';
const _kTaskPeriodic = 'dgallery.scan.periodic';
const _kTaskOneOff = 'dgallery.scan.once';

const _kPrefEnabled = 'dgallery_bg_enabled';
const _kPrefChargingOnly = 'dgallery_bg_charging_only';
const _kPrefIdleOnly = 'dgallery_bg_idle_only';
const _kPrefIntervalHours = 'dgallery_bg_interval_hours';
const _kPrefBatchSize = 'dgallery_bg_batch_size';
const _kPrefLastRunAt = 'dgallery_bg_last_run_at';
const _kPrefLastSummary = 'dgallery_bg_last_summary';

bool _bgStopRequested = false;

/// Top-level headless entry point invoked by Android WorkManager even when
/// DGallery is closed or swiped away. Uses gentle bounded batches and yields
/// between items so battery consumption stays minimal.
@pragma('vm:entry-point')
void dgalleryBackgroundDispatcher() {
  Workmanager().executeTask(
    (taskName, inputData) async {
      _bgStopRequested = false;
      WidgetsFlutterBinding.ensureInitialized();
      try {
        await _runHeadlessBatch(
          isOneOff: taskName == _kTaskOneOff,
          overrideBatchSize: (inputData?['batchSize'] as num?)?.toInt(),
        );
        return true;
      } catch (_) {
        return true; // Return true so Android doesn't tight-retry and drain battery
      }
    },
    onTaskStopped: (taskName, stopReason) async {
      _bgStopRequested = true;
    },
  );
}

Future<void> _runHeadlessBatch({
  required bool isOneOff,
  int? overrideBatchSize,
}) async {
  final prefs = await SharedPreferences.getInstance();
  try {
    await prefs.reload();
  } catch (_) {}

  final enabled = prefs.getBool(_kPrefEnabled) ?? true;
  if (!enabled && !isOneOff) return;

  // Never show permission prompts from the background — exit silently if denied.
  final perm = await PhotoManager.getPermissionState(
    requestOption: const PermissionRequestOption(
      androidPermission: AndroidPermission(
        type: RequestType.common,
        mediaLocation: true,
      ),
    ),
  );
  if (!perm.hasAccess) return;

  final batchSize = (overrideBatchSize ?? prefs.getInt(_kPrefBatchSize) ?? 50).clamp(10, 200);
  final raw = prefs.getString(GalleryStore.storageKey);
  Map<String, dynamic> root = {};
  if (raw != null && raw.isNotEmpty) {
    try {
      root = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      root = {};
    }
  }

  final savedFaceVer = (root['faceEngineVersion'] as num?)?.toInt() ?? 1;
  final threshold = ((root['personMatchThreshold'] as num?)?.toDouble() ??
          FaceClusterEngine.balancedThreshold)
      .clamp(0.40, 0.78);
  final people = (root['people'] as List? ?? const [])
      .whereType<Map<String, dynamic>>()
      .map(PersonCluster.fromJson)
      .toList();

  final overlays = <String, MediaOverlay>{};
  final rawOv = root['overlays'] as Map<String, dynamic>? ?? const {};
  rawOv.forEach((k, v) {
    if (v is Map<String, dynamic>) {
      final parsed = MediaOverlay.fromJson(v);
      if (savedFaceVer < GalleryStore.faceEngineVersion) {
        parsed.faceScanned = false;
        parsed.faceCount = null;
        parsed.hasSmilingFace = false;
        parsed.detectedFaces = [];
        parsed.embeddingsChecked = false;
      }
      overlays[k] = parsed;
    }
  });

  final intel = MediaIntelligenceService();
  final faceRec = FaceRecognitionService();
  final smartScanner = SmartCategoryScanner();
  await faceRec.loadCache();
  final rawGc = root['geocodeCache'] as Map<String, dynamic>?;
  if (rawGc != null) intel.loadGeocodeCache(rawGc);

  Future<void> saveOverlays() async {
    final cleaned = <String, dynamic>{};
    overlays.forEach((k, v) {
      if (!v.isDefault) cleaned[k] = v.toJson();
    });
    final payload = jsonEncode({
      'faceEngineVersion': GalleryStore.faceEngineVersion,
      'personMatchThreshold': threshold,
      'people': people.map((p) => p.toJson()).toList(),
      'albums': root['albums'] ?? const [],
      'overlays': cleaned,
      'geocodeCache': intel.exportGeocodeCache(),
    });
    await prefs.setString(GalleryStore.storageKey, payload);
  }

  try {
    final paths = await PhotoManager.getAssetPathList(
      type: RequestType.common,
      onlyAll: true,
      filterOption: FilterOptionGroup(
        orders: [const OrderOption(type: OrderOptionType.createDate, asc: false)],
      ),
    );
    if (paths.isEmpty) return;

    final allPath = paths.first;
    final total = await allPath.assetCountAsync;
    if (total == 0) return;

    // Inspect newest pages incrementally to find up to [batchSize] unscanned photos/videos
    final targets = <AssetEntity>[];
    const pageSize = 120;
    var page = 0;
    while (targets.length < batchSize && page * pageSize < total) {
      if (_bgStopRequested) break;
      final list = await allPath.getAssetListPaged(page: page, size: pageSize);
      if (list.isEmpty) break;
      for (final entity in list) {
        if (entity.type != AssetType.image && entity.type != AssetType.video) continue;
        final ov = overlays[entity.id];
        final needsFaces = ov == null || !ov.faceScanned;
        final needsEmbed = ov != null &&
            ov.faceScanned &&
            (ov.faceCount ?? 0) > 0 &&
            ov.detectedFaces.isNotEmpty &&
            !ov.embeddingsChecked;
        final needsSmart = ov == null || !ov.smartScanned;
        final needsGps = ov == null || !ov.locationChecked;
        if (needsFaces || needsEmbed || needsSmart || needsGps) {
          targets.add(entity);
          if (targets.length >= batchSize) break;
        }
      }
      page++;
    }

    if (targets.isEmpty) {
      await prefs.setString(_kPrefLastRunAt, DateTime.now().toIso8601String());
      await prefs.setString(_kPrefLastSummary, 'All caught up — no unscanned media left.');
      return;
    }

    var scanned = 0;
    var facesWithPeople = 0;
    var peopleMatched = 0;
    var gpsFound = 0;
    var consecutiveErrors = 0;
    var dirty = false;
    var embDirty = false;

    for (final entity in targets) {
      if (_bgStopRequested) break;

      final isVideo = entity.type == AssetType.video;
      final date = entity.createDateTime;
      final w = entity.width > 0 ? entity.width : 1;
      final h = entity.height > 0 ? entity.height : 1;
      final media = GalleryMedia(
        id: entity.id,
        assetId: entity.id,
        assetEntity: entity,
        title: entity.title ?? '',
        kind: isVideo ? MediaKind.video : MediaKind.image,
        durationSeconds: isVideo ? entity.duration : 0,
        aspectRatio: (w / h).clamp(0.45, 2.2),
        date: date,
        timeOfDay: 'Midday',
        season: 'Winter',
        orientation: 'Square',
        deviceAlbum: 'Background',
        place: MediaPlace(hasLocation: false, label: ''),
        category: isVideo ? 'Video' : 'Photo',
        width: w,
        height: h,
      );

      final ov = overlays.putIfAbsent(entity.id, () => MediaOverlay());

      if (!ov.faceScanned) {
        final faceRes = await intel.detectFaces(media);
        if (faceRes.failed) {
          consecutiveErrors++;
          if (facesWithPeople == 0 && scanned == 0 && consecutiveErrors >= 6) {
            await prefs.setString(_kPrefLastRunAt, DateTime.now().toIso8601String());
            await prefs.setString(
              _kPrefLastSummary,
              'Paused early due to error: ${faceRes.errorMessage ?? 'unknown'}',
            );
            break;
          }
        } else {
          consecutiveErrors = 0;
          ov.faceScanned = true;
          ov.faceCount = faceRes.faceCount;
          ov.hasSmilingFace = faceRes.hasSmilingFace;
          ov.detectedFaces = faceRes.boxes;
          ov.bestVideoFrameUs = faceRes.videoFrameUs;
          if (faceRes.faceCount > 0) {
            ov.embeddingsChecked = false;
            facesWithPeople++;
          } else {
            ov.embeddingsChecked = true;
          }
          dirty = true;
        }
      }

      if (ov.faceScanned &&
          (ov.faceCount ?? 0) > 0 &&
          ov.detectedFaces.isNotEmpty &&
          !ov.embeddingsChecked &&
          !_bgStopRequested) {
        final ok = await faceRec.ensureLoaded();
        if (ok) {
          final vecs = await faceRec.extractEmbeddingsForMedia(
            media,
            ov.detectedFaces,
            videoFrameUs: ov.bestVideoFrameUs,
          );
          final stored = <StoredFaceEmbedding>[];
          for (var i = 0; i < ov.detectedFaces.length; i++) {
            final vec = i < vecs.length ? vecs[i] : null;
            if (vec == null || vec.isEmpty) continue;
            final box = ov.detectedFaces[i];
            final (pid, _) = FaceClusterEngine.assignOrCreateCluster(
              rawEmbedding: vec,
              people: people,
              centroids: faceRec.centroids,
              threshold: threshold,
              coverAssetId: entity.id,
              faceBox: box,
              videoFrameUs: ov.bestVideoFrameUs,
            );
            box.personId = pid;
            if (!ov.personIds.contains(pid)) ov.personIds.add(pid);
            stored.add(StoredFaceEmbedding(
              boxIndex: i,
              personId: pid,
              embedding: vec,
              x: box.x,
              y: box.y,
              w: box.w,
              h: box.h,
              videoFrameUs: ov.bestVideoFrameUs,
            ));
            peopleMatched++;
          }
          if (stored.isNotEmpty) {
            faceRec.embeddingsByMedia[entity.id] = stored;
            embDirty = true;
          }
          ov.embeddingsChecked = true;
          dirty = true;
        }
      }

      if (!ov.smartScanned && !_bgStopRequested) {
        final smartRes = await smartScanner.analyzeMedia(
          media,
          videoFrameUs: ov.bestVideoFrameUs,
        );
        if (!smartRes.failed) {
          ov.smartScanned = true;
          ov.smartCategories = smartRes.categories;
          dirty = true;
        }
      }

      if (!ov.locationChecked && !_bgStopRequested) {
        final loc = await intel.extractLocation(media);
        ov.locationChecked = true;
        if (loc != null) {
          ov.lat = loc.lat;
          ov.lng = loc.lng;
          ov.city = loc.city;
          ov.region = loc.region;
          ov.country = loc.country;
          gpsFound++;
        }
        dirty = true;
      }

      scanned++;
      if (dirty && scanned % 5 == 0) {
        await saveOverlays();
        dirty = false;
        if (embDirty) {
          await faceRec.saveCache();
          embDirty = false;
        }
      }

      // Gentle yield keeps CPU cool and battery impact negligible.
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    if (dirty) await saveOverlays();
    if (embDirty) await faceRec.saveCache();

    await prefs.setString(_kPrefLastRunAt, DateTime.now().toIso8601String());
    await prefs.setString(
      _kPrefLastSummary,
      'Scanned $scanned item${scanned == 1 ? '' : 's'} · $facesWithPeople with faces · $peopleMatched clustered · $gpsFound GPS',
    );
  } finally {
    intel.dispose();
    faceRec.dispose();
    smartScanner.dispose();
  }
}

/// Manages battery-friendly Android WorkManager scheduling for background
/// face detection & GPS tagging even when DGallery is closed.
class BackgroundScanService extends ChangeNotifier {
  static const List<int> intervalChoicesHours = [1, 3, 6, 12, 24];
  static const List<int> batchChoices = [25, 50, 100, 150];

  bool enabled = true;
  bool onlyWhileCharging = false;
  bool onlyWhenIdle = false;
  int intervalHours = 6;
  int batchSize = 50;

  DateTime? lastRunAt;
  String? lastSummary;
  bool _initialized = false;
  int _settingsRev = 0;

  bool get _isSupported => !kIsWeb && Platform.isAndroid;

  Future<void> initialize() async {
    await reloadStatus();
    if (_isSupported && !_initialized) {
      try {
        await Workmanager().initialize(dgalleryBackgroundDispatcher);
        _initialized = true;
      } catch (_) {}
    }
    await syncSchedule();
  }

  Future<void> reloadStatus() async {
    final revAtStart = _settingsRev;
    try {
      final prefs = await SharedPreferences.getInstance();
      try {
        await prefs.reload();
      } catch (_) {}
      // Don't clobber settings if updateSettings ran while waiting on disk
      if (_settingsRev == revAtStart) {
        enabled = prefs.getBool(_kPrefEnabled) ?? true;
        onlyWhileCharging = prefs.getBool(_kPrefChargingOnly) ?? false;
        onlyWhenIdle = prefs.getBool(_kPrefIdleOnly) ?? false;
        intervalHours = prefs.getInt(_kPrefIntervalHours) ?? 6;
        batchSize = prefs.getInt(_kPrefBatchSize) ?? 50;
      }
      final iso = prefs.getString(_kPrefLastRunAt);
      lastRunAt = iso != null ? DateTime.tryParse(iso) : null;
      lastSummary = prefs.getString(_kPrefLastSummary);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> updateSettings({
    bool? enabled,
    bool? onlyWhileCharging,
    bool? onlyWhenIdle,
    int? intervalHours,
    int? batchSize,
  }) async {
    _settingsRev++;
    if (enabled != null) this.enabled = enabled;
    if (onlyWhileCharging != null) this.onlyWhileCharging = onlyWhileCharging;
    if (onlyWhenIdle != null) this.onlyWhenIdle = onlyWhenIdle;
    if (intervalHours != null) this.intervalHours = intervalHours;
    if (batchSize != null) this.batchSize = batchSize;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kPrefEnabled, this.enabled);
      await prefs.setBool(_kPrefChargingOnly, this.onlyWhileCharging);
      await prefs.setBool(_kPrefIdleOnly, this.onlyWhenIdle);
      await prefs.setInt(_kPrefIntervalHours, this.intervalHours);
      await prefs.setInt(_kPrefBatchSize, this.batchSize);
    } catch (_) {}

    await syncSchedule();
    notifyListeners();
  }

  Future<void> syncSchedule() async {
    if (!_isSupported || !_initialized) return;
    try {
      if (!enabled) {
        await Workmanager().cancelByUniqueName(_kPeriodicUniqueName);
        return;
      }
      await Workmanager().registerPeriodicTask(
        _kPeriodicUniqueName,
        _kTaskPeriodic,
        frequency: Duration(hours: intervalHours.clamp(1, 24)),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
        inputData: {'batchSize': batchSize},
        constraints: Constraints(
          networkType: NetworkType.notRequired,
          requiresBatteryNotLow: true,
          requiresStorageNotLow: true,
          requiresCharging: onlyWhileCharging,
          requiresDeviceIdle: onlyWhenIdle,
        ),
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(minutes: 30),
      );
    } catch (_) {}
  }

  /// Queues a single polite background batch right now so the user can close the app.
  Future<bool> queueOneOffRunNow() async {
    if (!_isSupported || !_initialized) return false;
    try {
      await Workmanager().registerOneOffTask(
        _kOneOffUniqueName,
        _kTaskOneOff,
        existingWorkPolicy: ExistingWorkPolicy.keep,
        inputData: {'batchSize': batchSize},
        constraints: Constraints(
          networkType: NetworkType.notRequired,
          requiresBatteryNotLow: true,
          requiresStorageNotLow: true,
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  String get formattedStatus {
    if (!enabled) return 'Background scan: Off';
    final parts = <String>['Every ${intervalHours}h', '$batchSize/run'];
    if (onlyWhileCharging) parts.add('Charging only');
    if (onlyWhenIdle) parts.add('Idle only');
    return 'Background: ${parts.join(' · ')}';
  }
}
