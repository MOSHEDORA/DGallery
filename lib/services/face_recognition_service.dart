import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_litert/flutter_litert.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/gallery_models.dart';

/// Compact persisted embedding for a single detected face inside a photo or video.
class StoredFaceEmbedding {
  final int boxIndex;
  String? personId;
  final List<double> embedding;
  final double x;
  final double y;
  final double w;
  final double h;
  final int? videoFrameUs;

  StoredFaceEmbedding({
    required this.boxIndex,
    this.personId,
    required this.embedding,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    this.videoFrameUs,
  });

  Map<String, dynamic> toJson() {
    final f32 = Float32List.fromList(embedding);
    final b64 = base64Encode(f32.buffer.asUint8List());
    return {
      'i': boxIndex,
      if (personId != null) 'p': personId,
      'e': b64,
      'x': double.parse(x.toStringAsFixed(4)),
      'y': double.parse(y.toStringAsFixed(4)),
      'w': double.parse(w.toStringAsFixed(4)),
      'h': double.parse(h.toStringAsFixed(4)),
      if (videoFrameUs != null) 'f': videoFrameUs,
    };
  }

  factory StoredFaceEmbedding.fromJson(Map<String, dynamic> j) {
    final b64 = j['e'] as String;
    final raw = base64Decode(b64);
    final bd = ByteData.sublistView(raw);
    final count = raw.lengthInBytes ~/ 4;
    final vec = List<double>.generate(
      count,
      (i) => bd.getFloat32(i * 4, Endian.little),
      growable: false,
    );
    return StoredFaceEmbedding(
      boxIndex: (j['i'] as num?)?.toInt() ?? 0,
      personId: j['p'] as String?,
      embedding: vec,
      x: (j['x'] as num?)?.toDouble() ?? 0,
      y: (j['y'] as num?)?.toDouble() ?? 0,
      w: (j['w'] as num?)?.toDouble() ?? 0,
      h: (j['h'] as num?)?.toDouble() ?? 0,
      videoFrameUs: (j['f'] as num?)?.toInt(),
    );
  }
}

/// Pure, unit-testable vector math and clustering logic for MobileFaceNet 192-D embeddings.
class FaceClusterEngine {
  /// Balanced default cosine similarity threshold for MobileFaceNet embeddings.
  /// Same person frontal/slight-angle shots typically score 0.56–0.88.
  static const double balancedThreshold = 0.56;
  static const double looseThreshold = 0.48;
  static const double strictThreshold = 0.66;

  static int _clusterSeq = 0;

  static List<double> l2Normalize(List<double> v) {
    var sumSq = 0.0;
    for (final x in v) {
      sumSq += x * x;
    }
    if (sumSq <= 1e-12) return List<double>.filled(v.length, 0.0);
    final inv = 1.0 / math.sqrt(sumSq);
    return List<double>.generate(v.length, (i) => v[i] * inv, growable: false);
  }

  static double cosineSimilarity(List<double> a, List<double> b) {
    if (a.isEmpty || a.length != b.length) return -1.0;
    var dot = 0.0;
    var na = 0.0;
    var nb = 0.0;
    for (var i = 0; i < a.length; i++) {
      final x = a[i];
      final y = b[i];
      dot += x * y;
      na += x * x;
      nb += y * y;
    }
    final denom = math.sqrt(na) * math.sqrt(nb);
    if (denom <= 1e-12) return -1.0;
    return (dot / denom).clamp(-1.0, 1.0);
  }

  /// Updates an L2-normalized centroid using a running weighted average.
  static List<double> updateCentroid(
    List<double> current,
    int currentSamples,
    List<double> newEmbedding,
  ) {
    if (current.isEmpty || currentSamples <= 0 || current.length != newEmbedding.length) {
      return l2Normalize(newEmbedding);
    }
    final total = currentSamples + 1;
    final blended = List<double>.generate(
      current.length,
      (i) => (current[i] * currentSamples + newEmbedding[i]) / total,
      growable: false,
    );
    return l2Normalize(blended);
  }

  /// Merges two L2-normalized centroids weighted by their sample counts.
  static List<double> mergeCentroids(
    List<double> a,
    int samplesA,
    List<double> b,
    int samplesB,
  ) {
    if (a.isEmpty) return l2Normalize(b);
    if (b.isEmpty) return l2Normalize(a);
    final wa = samplesA > 0 ? samplesA : 1;
    final wb = samplesB > 0 ? samplesB : 1;
    final merged = List<double>.generate(
      a.length,
      (i) => (a[i] * wa + b[i] * wb) / (wa + wb),
      growable: false,
    );
    return l2Normalize(merged);
  }

  static String nextAutoPersonName(List<PersonCluster> existing) {
    final used = <int>{};
    final re = RegExp(r'^person\s+(\d+)$', caseSensitive: false);
    for (final p in existing) {
      final m = re.firstMatch(p.name.trim());
      if (m != null) {
        final n = int.tryParse(m.group(1)!);
        if (n != null) used.add(n);
      }
    }
    var n = 1;
    while (used.contains(n)) {
      n++;
    }
    return 'Person $n';
  }

  /// Assigns [rawEmbedding] to the closest matching cluster in [people] whose centroid
  /// is present in [centroids] with cosine similarity >= [threshold], or creates a new
  /// auto-generated `Person N` cluster.
  ///
  /// Returns `(personId, createdNewCluster)`.
  static (String personId, bool createdNew) assignOrCreateCluster({
    required List<double> rawEmbedding,
    required List<PersonCluster> people,
    required Map<String, List<double>> centroids,
    double threshold = balancedThreshold,
    String? coverAssetId,
    String? coverFilePath,
    DetectedFaceBox? faceBox,
    int? videoFrameUs,
    String? idPrefix,
  }) {
    final emb = l2Normalize(rawEmbedding);
    PersonCluster? bestPerson;
    var bestSim = threshold;

    for (final p in people) {
      if (p.hidden) continue;
      final c = centroids[p.id];
      if (c == null || c.length != emb.length) continue;
      final sim = cosineSimilarity(emb, c);
      if (sim >= bestSim) {
        bestSim = sim;
        bestPerson = p;
      }
    }

    if (bestPerson != null) {
      final prev = centroids[bestPerson.id]!;
      centroids[bestPerson.id] = updateCentroid(prev, bestPerson.faceSamples, emb);
      bestPerson.faceSamples = (bestPerson.faceSamples <= 0 ? 1 : bestPerson.faceSamples) + 1;
      // Prefer a sharper/larger face crop for the avatar if the existing cover face was tiny
      if (!bestPerson.hasFaceCrop && faceBox != null) {
        bestPerson.coverAssetId = coverAssetId;
        bestPerson.coverFilePath = coverFilePath;
        bestPerson.coverX = faceBox.x;
        bestPerson.coverY = faceBox.y;
        bestPerson.coverW = faceBox.w;
        bestPerson.coverH = faceBox.h;
        bestPerson.coverVideoFrameUs = videoFrameUs;
      }
      return (bestPerson.id, false);
    }

    final newId =
        '${idPrefix ?? 'per'}_${DateTime.now().microsecondsSinceEpoch}_${_clusterSeq++}';
    final created = PersonCluster(
      id: newId,
      name: nextAutoPersonName(people),
      coverAssetId: coverAssetId,
      coverFilePath: coverFilePath,
      coverX: faceBox?.x,
      coverY: faceBox?.y,
      coverW: faceBox?.w,
      coverH: faceBox?.h,
      coverVideoFrameUs: videoFrameUs,
      autoGenerated: true,
      faceSamples: 1,
    );
    people.add(created);
    centroids[newId] = emb;
    return (newId, true);
  }

  /// Computes a full fresh clustering pass from all stored embeddings while preserving
  /// user-renamed (or hidden) people clusters as anchors so custom names are never lost.
  static void reclusterAll({
    required Map<String, List<StoredFaceEmbedding>> embeddingsByMedia,
    required List<PersonCluster> people,
    required Map<String, List<double>> centroids,
    required double threshold,
    String? Function(String mediaId)? assetIdForMedia,
    String? Function(String mediaId)? filePathForMedia,
  }) {
    // Keep manually created or user-renamed people; drop unrenamed auto clusters so threshold changes apply cleanly
    final preserved = people.where((p) => !p.autoGenerated || p.hidden).toList();
    final preservedIds = preserved.map((p) => p.id).toSet();

    final preservedCentroids = <String, List<double>>{};
    for (final p in preserved) {
      p.faceSamples = 0;
      final existing = centroids[p.id];
      if (existing != null && p.hidden) {
        preservedCentroids[p.id] = List<double>.from(existing);
      }
    }

    // First pass: rebuild centroids for preserved named/hidden people from their previously tagged faces
    for (final entry in embeddingsByMedia.entries) {
      for (final f in entry.value) {
        final pid = f.personId;
        if (pid != null && preservedIds.contains(pid)) {
          final p = preserved.firstWhere((x) => x.id == pid);
          preservedCentroids[pid] = updateCentroid(
            preservedCentroids[pid] ?? const [],
            p.faceSamples,
            f.embedding,
          );
          p.faceSamples++;
        }
      }
    }

    people
      ..clear()
      ..addAll(preserved);
    centroids
      ..clear()
      ..addAll(preservedCentroids);

    // Second pass: assign every face embedding (sort largest faces first for cleaner seed centroids!)
    final allRecords = <({String mediaId, StoredFaceEmbedding face, double area})>[];
    embeddingsByMedia.forEach((mediaId, faces) {
      for (final f in faces) {
        allRecords.add((mediaId: mediaId, face: f, area: f.w * f.h));
      }
    });
    allRecords.sort((a, b) => b.area.compareTo(a.area));

    for (final rec in allRecords) {
      final f = rec.face;
      // Preserve explicit hidden or named tags if already mapped
      if (f.personId != null && preservedIds.contains(f.personId)) {
        continue;
      }
      final box = DetectedFaceBox(x: f.x, y: f.y, w: f.w, h: f.h);
      final (pid, _) = assignOrCreateCluster(
        rawEmbedding: f.embedding,
        people: people,
        centroids: centroids,
        threshold: threshold,
        coverAssetId: assetIdForMedia?.call(rec.mediaId),
        coverFilePath: filePathForMedia?.call(rec.mediaId),
        faceBox: box,
        videoFrameUs: f.videoFrameUs,
      );
      f.personId = pid;
    }
  }
}

/// Offline MobileFaceNet (LiteRT) embedding extractor + compact file-backed vector cache.
/// Works 100% on-device with zero API keys for both photos and videos.
class FaceRecognitionService {
  static const String modelAssetPath = 'assets/models/mobilefacenet.tflite';
  static const String _cacheFileName = 'dgallery_face_embeddings_v1.json';
  static const int inputSize = 112;
  static const int embeddingDim = 192;

  Interpreter? _interpreter;
  String? lastLoadError;
  bool _loadAttempted = false;

  final Map<String, List<StoredFaceEmbedding>> embeddingsByMedia = {};
  final Map<String, List<double>> centroids = {};

  bool get isReady => _interpreter != null;

  Future<bool> ensureLoaded() async {
    if (_interpreter != null) return true;
    if (_loadAttempted && lastLoadError != null) return false;
    _loadAttempted = true;
    try {
      final opts = InterpreterOptions()..threads = 2;
      _interpreter = await Interpreter.fromAsset(modelAssetPath, options: opts);
      lastLoadError = null;
      return true;
    } catch (e) {
      lastLoadError = e.toString();
      return false;
    }
  }

  Future<File> _cacheFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_cacheFileName');
  }

  Future<void> loadCache() async {
    try {
      final f = await _cacheFile();
      if (!await f.exists()) return;
      final raw = await f.readAsString();
      if (raw.isEmpty) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;

      embeddingsByMedia.clear();
      final rawMedia = map['media'] as Map<String, dynamic>? ?? const {};
      rawMedia.forEach((mediaId, list) {
        if (list is List) {
          final parsed = <StoredFaceEmbedding>[];
          for (final item in list) {
            if (item is Map<String, dynamic>) {
              parsed.add(StoredFaceEmbedding.fromJson(item));
            }
          }
          if (parsed.isNotEmpty) embeddingsByMedia[mediaId] = parsed;
        }
      });

      centroids.clear();
      final rawCent = map['centroids'] as Map<String, dynamic>? ?? const {};
      rawCent.forEach((pid, b64) {
        if (b64 is String && b64.isNotEmpty) {
          final rawBytes = base64Decode(b64);
          final bd = ByteData.sublistView(rawBytes);
          final count = rawBytes.lengthInBytes ~/ 4;
          centroids[pid] = List<double>.generate(
            count,
            (i) => bd.getFloat32(i * 4, Endian.little),
            growable: false,
          );
        }
      });
    } catch (_) {
      // Corrupt or missing cache file should never crash the gallery.
    }
  }

  Future<void> saveCache() async {
    try {
      final f = await _cacheFile();
      final mediaJson = <String, dynamic>{};
      embeddingsByMedia.forEach((k, v) {
        if (v.isNotEmpty) {
          mediaJson[k] = v.map((e) => e.toJson()).toList();
        }
      });
      final centJson = <String, String>{};
      centroids.forEach((pid, vec) {
        if (vec.isNotEmpty) {
          final f32 = Float32List.fromList(vec);
          centJson[pid] = base64Encode(f32.buffer.asUint8List());
        }
      });
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode({'v': 1, 'media': mediaJson, 'centroids': centJson}), flush: true);
      if (await tmp.exists()) {
        await tmp.rename(f.path);
      }
    } catch (_) {}
  }

  void removeMedia(String mediaId) {
    embeddingsByMedia.remove(mediaId);
  }

  void removePerson(String pid) {
    centroids.remove(pid);
    for (final faces in embeddingsByMedia.values) {
      for (final f in faces) {
        if (f.personId == pid) f.personId = null;
      }
    }
  }

  void mergePerson(String sourceId, int sourceSamples, String targetId, int targetSamples) {
    final cSrc = centroids.remove(sourceId);
    final cDst = centroids[targetId];
    if (cSrc != null && cDst != null) {
      centroids[targetId] = FaceClusterEngine.mergeCentroids(cDst, targetSamples, cSrc, sourceSamples);
    } else if (cSrc != null && cDst == null) {
      centroids[targetId] = cSrc;
    }
    for (final faces in embeddingsByMedia.values) {
      for (final f in faces) {
        if (f.personId == sourceId) f.personId = targetId;
      }
    }
  }

  /// Extracts a normalized 192-D embedding for each detected face box inside [frameBytes].
  /// Returns a list aligned 1:1 with [boxes] (null entries if a crop was degenerate).
  Future<List<List<double>?>> extractEmbeddingsFromBytes(
    Uint8List frameBytes,
    List<DetectedFaceBox> boxes,
  ) async {
    if (boxes.isEmpty) return const [];
    final ok = await ensureLoaded();
    if (!ok || _interpreter == null) return List<List<double>?>.filled(boxes.length, null);

    img.Image? decoded;
    try {
      decoded = img.decodeImage(frameBytes);
      if (decoded != null) decoded = img.bakeOrientation(decoded);
    } catch (_) {
      return List<List<double>?>.filled(boxes.length, null);
    }
    if (decoded == null) return List<List<double>?>.filled(boxes.length, null);

    final results = <List<double>?>[];
    for (final box in boxes) {
      try {
        final vec = _runSingleCrop(decoded, box);
        results.add(vec);
      } catch (_) {
        results.add(null);
      }
    }
    return results;
  }

  /// Fetches upright frame JPEG bytes for a photo or video (using [videoFrameUs] for videos)
  /// and runs MobileFaceNet embeddings across all [boxes].
  Future<List<List<double>?>> extractEmbeddingsForMedia(
    GalleryMedia media,
    List<DetectedFaceBox> boxes, {
    int? videoFrameUs,
  }) async {
    if (boxes.isEmpty) return const [];
    final ok = await ensureLoaded();
    if (!ok) return List<List<double>?>.filled(boxes.length, null);

    Uint8List? bytes;
    final entity = media.assetEntity;
    if (entity != null) {
      try {
        const maxFrameUs = 2000000000;
        final safeFrame = media.isVideo
            ? (videoFrameUs ?? (media.durationSeconds >= 3 ? 1000000 : 0)).clamp(0, maxFrameUs)
            : 0;
        bytes = await entity.thumbnailDataWithOption(
          ThumbnailOption(
            size: const ThumbnailSize(960, 960),
            format: ThumbnailFormat.jpeg,
            quality: 90,
            frame: safeFrame,
          ),
        );
      } catch (_) {}
      if ((bytes == null || bytes.isEmpty) && !media.isVideo) {
        try {
          final f = await entity.file ?? await entity.originFile;
          if (f != null && await f.exists()) {
            bytes = await f.readAsBytes();
          }
        } catch (_) {}
      }
    } else if (media.localFilePath != null && !media.isVideo) {
      try {
        final f = File(media.localFilePath!);
        if (await f.exists()) bytes = await f.readAsBytes();
      } catch (_) {}
    }

    if (bytes == null || bytes.isEmpty) {
      return List<List<double>?>.filled(boxes.length, null);
    }
    return extractEmbeddingsFromBytes(bytes, boxes);
  }

  List<double> _runSingleCrop(img.Image src, DetectedFaceBox box) {
    final iw = src.width.toDouble();
    final ih = src.height.toDouble();

    // Square padded crop (~20% padding around face for hair/jawline context)
    final rawW = (box.w * iw).clamp(8.0, iw);
    final rawH = (box.h * ih).clamp(8.0, ih);
    final side = (math.max(rawW, rawH) * 1.25).clamp(16.0, math.min(iw, ih));
    final cx = (box.x + box.w * 0.5) * iw;
    final cy = (box.y + box.h * 0.5) * ih;

    final left = (cx - side * 0.5).clamp(0.0, iw - side).round();
    final top = (cy - side * 0.5).clamp(0.0, ih - side).round();
    final maxSide = math.max(1, math.min(src.width - left, src.height - top));
    final sizePx = side.round().clamp(1, maxSide).toInt();

    final cropped = img.copyCrop(src, x: left, y: top, width: sizePx, height: sizePx);
    final resized = img.copyResize(
      cropped,
      width: inputSize,
      height: inputSize,
      interpolation: img.Interpolation.linear,
    );

    // MobileFaceNet expects [1, 112, 112, 3] float32 normalized to [-1, 1]
    final input = List.generate(
      1,
      (_) => List.generate(
        inputSize,
        (y) => List.generate(
          inputSize,
          (x) {
            final p = resized.getPixel(x, y);
            return [
              (p.r.toDouble() - 127.5) / 128.0,
              (p.g.toDouble() - 127.5) / 128.0,
              (p.b.toDouble() - 127.5) / 128.0,
            ];
          },
          growable: false,
        ),
        growable: false,
      ),
      growable: false,
    );

    final output = List.generate(
      1,
      (_) => List<double>.filled(embeddingDim, 0.0),
      growable: false,
    );

    _interpreter!.run(input, output);
    return FaceClusterEngine.l2Normalize(output[0]);
  }

  void dispose() {
    final old = _interpreter;
    _interpreter = null;
    try {
      old?.close();
    } catch (_) {}
  }
}
