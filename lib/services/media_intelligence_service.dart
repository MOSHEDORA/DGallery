import 'dart:io';
import 'dart:typed_data';

import 'package:exif/exif.dart';
import 'package:geocoding/geocoding.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/gallery_models.dart';

class ResolvedLocation {
  final double lat;
  final double lng;
  final String? city;
  final String? region;
  final String? country;

  const ResolvedLocation({
    required this.lat,
    required this.lng,
    this.city,
    this.region,
    this.country,
  });
}

class FaceDetectionResult {
  final int faceCount;
  final bool hasSmilingFace;
  final List<DetectedFaceBox> boxes;
  final int? videoFrameUs;
  final bool failed;
  final String? errorMessage;

  const FaceDetectionResult({
    required this.faceCount,
    required this.hasSmilingFace,
    required this.boxes,
    this.videoFrameUs,
    this.failed = false,
    this.errorMessage,
  });

  const FaceDetectionResult.error(String message)
      : faceCount = 0,
        hasSmilingFace = false,
        boxes = const [],
        videoFrameUs = null,
        failed = true,
        errorMessage = message;
}

class MediaIntelligenceService {
  FaceDetector? _faceDetectorInstance;
  FaceDetector get _faceDetector => _faceDetectorInstance ??= FaceDetector(
        options: FaceDetectorOptions(
          // Accurate mode detects side profiles, tilted heads, sunglasses,
          // low-light portraits, and smaller faces in two-person & group shots.
          performanceMode: FaceDetectorMode.accurate,
          enableLandmarks: true,
          enableClassification: true,
          minFaceSize: 0.03,
        ),
      );

  Geocoding? _geocoderInstance;
  Geocoding get _geocoder => _geocoderInstance ??= Geocoding();

  /// Cache rounded (~1.1 km) lat,lng -> readable city/region/country
  final Map<String, Map<String, String?>> geocodeCache = {};

  bool _geocoderAvailable = true;

  void loadGeocodeCache(Map<String, dynamic> raw) {
    geocodeCache.clear();
    raw.forEach((k, v) {
      if (v is Map) {
        geocodeCache[k] = {
          'city': v['city'] as String?,
          'region': v['region'] as String?,
          'country': v['country'] as String?,
        };
      }
    });
  }

  Map<String, dynamic> exportGeocodeCache() => geocodeCache;

  /// Extracts real GPS latitude & longitude on Android 10–16 & iOS using:
  /// 1. AssetEntity synchronous coords (if present)
  /// 2. `await entity.latlngAsync()` (required on Android scoped storage!)
  /// 3. Fallback EXIF GPS rational tag parser on `originFile` bytes
  Future<ResolvedLocation?> extractLocation(GalleryMedia media) async {
    double? lat;
    double? lng;

    final entity = media.assetEntity;
    if (entity != null) {
      if (_isValidCoord(entity.latitude, entity.longitude)) {
        lat = entity.latitude;
        lng = entity.longitude;
      } else {
        try {
          final ll = await entity.latlngAsync();
          if (ll != null && _isValidCoord(ll.latitude, ll.longitude)) {
            lat = ll.latitude;
            lng = ll.longitude;
          }
        } catch (_) {}
      }

      // Fallback: parse raw EXIF GPS tags from original file (handles OEM galleries)
      if ((lat == null || lng == null) && !media.isVideo) {
        try {
          final file = await entity.originFile;
          if (file != null) {
            final parsed = await _readGpsFromExifFile(file);
            if (parsed != null) {
              lat = parsed.$1;
              lng = parsed.$2;
            }
          }
        } catch (_) {}
      }
    } else if (media.localFilePath != null && !media.isVideo) {
      try {
        final parsed = await _readGpsFromExifFile(File(media.localFilePath!));
        if (parsed != null) {
          lat = parsed.$1;
          lng = parsed.$2;
        }
      } catch (_) {}
    }

    if (lat == null || lng == null || !_isValidCoord(lat, lng)) return null;

    // Reverse geocode with rounded ~1 km grid cache and 4s timeout so it never stalls
    final cacheKey = '${lat.toStringAsFixed(2)},${lng.toStringAsFixed(2)}';
    Map<String, String?>? place = geocodeCache[cacheKey];
    if (place == null && _geocoderAvailable) {
      try {
        final present = await _geocoder.isPresent().timeout(const Duration(seconds: 3));
        if (!present) {
          _geocoderAvailable = false;
        } else {
          final marks = await _geocoder
              .placemarkFromCoordinates(lat, lng)
              .timeout(const Duration(seconds: 4));
          if (marks.isNotEmpty) {
            final m = marks.first;
            final city = _firstNonEmpty([m.locality, m.subAdministrativeArea, m.administrativeArea]);
            place = {
              'city': city,
              'region': _firstNonEmpty([m.administrativeArea]),
              'country': _firstNonEmpty([m.country]),
            };
            geocodeCache[cacheKey] = place;
          }
        }
      } catch (_) {
        // Offline or geocoder unavailable — still keep real lat/lng!
      }
    }

    return ResolvedLocation(
      lat: lat,
      lng: lng,
      city: place?['city'],
      region: place?['region'],
      country: place?['country'],
    );
  }

  /// Multi-pass offline Google ML Kit face detection engineered for Android OEM reliability:
  /// - For **videos**: samples representative frames (`1s`, midpoint; 4 frames on [deepScan])
  ///   via Glide `ThumbnailOption.frame` (microseconds, clamped to signed 32-bit max) and picks
  ///   the frame with the highest detected face count.
  /// - For **photos**: Pass 1 (960px upright JPEG thumbnail) -> Pass 2 (full-res file) ->
  ///   Pass 3 (`bakeOrientation` baseline JPEG when native passes fail or during [deepScan]) ->
  ///   Pass 4 (0°/90°/180°/270° rotation retries when [deepScan] is true).
  ///
  /// Errors are reported via [FaceDetectionResult.failed] instead of silently becoming 0 faces!
  Future<FaceDetectionResult> detectFaces(
    GalleryMedia media, {
    bool deepScan = false,
  }) async {
    if (media.isVideo) {
      return _detectVideoFaces(media, deepScan: deepScan);
    }

    final tmpDir = await getTemporaryDirectory();
    final createdTemps = <File>[];
    String? lastErr;
    var anyPassSucceeded = false;

    try {
      Future<FaceDetectionResult?> runOnPath(String path, {int fallbackW = 1, int fallbackH = 1}) async {
        try {
          final input = InputImage.fromFilePath(path);
          final faces = await _faceDetector.processImage(input);
          anyPassSucceeded = true;

          int imgW = fallbackW;
          int imgH = fallbackH;
          try {
            final dims = await _readImageDimensions(File(path));
            if (dims != null) {
              imgW = dims.$1;
              imgH = dims.$2;
            }
          } catch (_) {}

          return _facesToResult(faces, imgW, imgH);
        } catch (e) {
          lastErr = e.toString();
          // Reset detector instance in case native handle got into a bad state
          _resetDetector();
          return null;
        }
      }

      File makeTempFile(String suffix) {
        final f = File('${tmpDir.path}/dgallery_face_${DateTime.now().microsecondsSinceEpoch}_$suffix.jpg');
        createdTemps.add(f);
        return f;
      }

      final entity = media.assetEntity;

      // Pass 1: Fast crisp 960px JPEG thumbnail from photo_manager (EXIF uprighted by Glide)
      if (entity != null) {
        try {
          final bytes = await entity.thumbnailDataWithOption(
            const ThumbnailOption(
              size: ThumbnailSize(960, 960),
              format: ThumbnailFormat.jpeg,
              quality: 90,
            ),
          );
          if (bytes != null && bytes.isNotEmpty) {
            final tf = makeTempFile('p1');
            await tf.writeAsBytes(bytes, flush: true);
            final dims = _readJpegSize(bytes);
            final res = await runOnPath(
              tf.path,
              fallbackW: dims?.$1 ?? media.width,
              fallbackH: dims?.$2 ?? media.height,
            );
            if (res != null && res.faceCount > 0) return res;
          }
        } catch (e) {
          lastErr = e.toString();
        }
      }

      // Resolve real file path for Pass 2 & Pass 3
      File? realFile;
      if (entity != null) {
        try {
          realFile = await entity.file;
          if (realFile == null || !await realFile.exists()) {
            realFile = await entity.originFile;
          }
        } catch (e) {
          lastErr ??= e.toString();
        }
      } else if (media.localFilePath != null) {
        final candidate = File(media.localFilePath!);
        if (await candidate.exists()) realFile = candidate;
      }

      // Pass 2: Full-resolution real file directly via ML Kit (handles small/distant/group faces)
      if (realFile != null && await realFile.exists()) {
        final res = await runOnPath(
          realFile.path,
          fallbackW: media.width,
          fallbackH: media.height,
        );
        if (res != null && res.faceCount > 0) return res;
      }

      // Pass 3: Pure-Dart decode + bakeOrientation (only when native passes failed or during explicit Deep Scan)
      if ((!anyPassSucceeded || deepScan) && realFile != null && await realFile.exists()) {
        try {
          final len = await realFile.length();
          if (len > 0 && len < 25 * 1024 * 1024) {
            final rawBytes = await realFile.readAsBytes();
            final decoded = img.decodeImage(rawBytes);
            if (decoded != null) {
              var upright = img.bakeOrientation(decoded);
              final longest = upright.width > upright.height ? upright.width : upright.height;
              if (longest > 1440) {
                upright = upright.width >= upright.height
                    ? img.copyResize(upright, width: 1440)
                    : img.copyResize(upright, height: 1440);
              }
              final cleanJpg = Uint8List.fromList(img.encodeJpg(upright, quality: 92));
              final tf = makeTempFile('p3');
              await tf.writeAsBytes(cleanJpg, flush: true);
              final res = await runOnPath(
                tf.path,
                fallbackW: upright.width,
                fallbackH: upright.height,
              );
              if (res != null && res.faceCount > 0) return res;

              // Pass 4: Deep rotation retries (only on explicit Deep Scan for sideways shots lacking EXIF)
              if (deepScan) {
                for (final angle in const [90, 270, 180]) {
                  final rotated = img.copyRotate(upright, angle: angle);
                  final rotBytes = Uint8List.fromList(img.encodeJpg(rotated, quality: 90));
                  final rtf = makeTempFile('rot$angle');
                  await rtf.writeAsBytes(rotBytes, flush: true);
                  final rotRes = await runOnPath(
                    rtf.path,
                    fallbackW: rotated.width,
                    fallbackH: rotated.height,
                  );
                  if (rotRes != null && rotRes.faceCount > 0) {
                    return rotRes;
                  }
                }
              }
            }
          }
        } catch (e) {
          lastErr ??= e.toString();
        }
      }

      if (anyPassSucceeded) {
        return const FaceDetectionResult(faceCount: 0, hasSmilingFace: false, boxes: []);
      }
      return FaceDetectionResult.error(lastErr ?? 'Could not read image for face detection');
    } catch (e) {
      return FaceDetectionResult.error(e.toString());
    } finally {
      for (final f in createdTemps) {
        try {
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
  }

  /// Extracts representative video frames via Glide (`ThumbnailOption.frame` in microseconds)
  /// and returns the frame with the highest detected face count (smiling tie-breaker).
  Future<FaceDetectionResult> _detectVideoFaces(
    GalleryMedia media, {
    bool deepScan = false,
  }) async {
    final entity = media.assetEntity;
    if (entity == null) {
      return const FaceDetectionResult(faceCount: 0, hasSmilingFace: false, boxes: []);
    }

    // Android photo_manager casts `frame` as signed 32-bit int microseconds (~35 min max)
    const maxFrameUs = 2000000000;
    final durUs = (media.durationSeconds > 0 ? media.durationSeconds * 1000000 : 1000000)
        .clamp(0, maxFrameUs);

    final candidateFramesUs = <int>[];
    if (deepScan && media.durationSeconds >= 2) {
      candidateFramesUs.addAll([
        (durUs * 0.1).round().clamp(0, maxFrameUs),
        (durUs * 0.35).round().clamp(0, maxFrameUs),
        (durUs * 0.6).round().clamp(0, maxFrameUs),
        (durUs * 0.82).round().clamp(0, maxFrameUs),
      ]);
    } else if (media.durationSeconds >= 3) {
      // Skip frame 0 (often black fade-in) — try ~1s and midpoint
      candidateFramesUs.add(1000000.clamp(0, durUs));
      candidateFramesUs.add((durUs ~/ 2).clamp(0, maxFrameUs));
    } else {
      candidateFramesUs.add(0);
    }

    final tmpDir = await getTemporaryDirectory();
    final createdTemps = <File>[];
    FaceDetectionResult? best;
    String? lastErr;

    try {
      for (final frameUs in candidateFramesUs.toSet()) {
        try {
          final bytes = await entity.thumbnailDataWithOption(
            ThumbnailOption(
              size: const ThumbnailSize(960, 960),
              format: ThumbnailFormat.jpeg,
              quality: 90,
              frame: frameUs,
            ),
          );
          if (bytes == null || bytes.isEmpty) continue;
          final tf = File('${tmpDir.path}/dgallery_vface_${DateTime.now().microsecondsSinceEpoch}.jpg');
          createdTemps.add(tf);
          await tf.writeAsBytes(bytes, flush: true);

          final input = InputImage.fromFilePath(tf.path);
          final faces = await _faceDetector.processImage(input);
          final dims = _readJpegSize(bytes);
          final res = _facesToResult(
            faces,
            dims?.$1 ?? media.width,
            dims?.$2 ?? media.height,
            videoFrameUs: frameUs,
          );

          if (best == null ||
              res.faceCount > best.faceCount ||
              (res.faceCount == best.faceCount && res.hasSmilingFace && !best.hasSmilingFace)) {
            best = res;
          }
          // In fast auto-scan, stop after finding faces on the first valid frame
          if (!deepScan && best.faceCount > 0) return best;
        } catch (e) {
          lastErr = e.toString();
          _resetDetector();
        }
      }

      if (best != null) return best;
      return FaceDetectionResult.error(lastErr ?? 'Could not extract video frame for face detection');
    } catch (e) {
      return FaceDetectionResult.error(e.toString());
    } finally {
      for (final f in createdTemps) {
        try {
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
  }

  FaceDetectionResult _facesToResult(
    List<Face> faces,
    int imgW,
    int imgH, {
    int? videoFrameUs,
  }) {
    final safeW = imgW > 0 ? imgW.toDouble() : 1.0;
    final safeH = imgH > 0 ? imgH.toDouble() : 1.0;
    var smiling = false;
    final boxes = <DetectedFaceBox>[];

    for (final f in faces) {
      final rect = f.boundingBox;
      final isSmile = (f.smilingProbability ?? 0.0) >= 0.50;
      if (isSmile) smiling = true;
      boxes.add(DetectedFaceBox(
        x: (rect.left / safeW).clamp(0.0, 1.0),
        y: (rect.top / safeH).clamp(0.0, 1.0),
        w: (rect.width / safeW).clamp(0.02, 1.0),
        h: (rect.height / safeH).clamp(0.02, 1.0),
        smiling: isSmile,
      ));
    }

    return FaceDetectionResult(
      faceCount: faces.length,
      hasSmilingFace: smiling,
      boxes: boxes,
      videoFrameUs: videoFrameUs,
    );
  }

  void _resetDetector() {
    final old = _faceDetectorInstance;
    _faceDetectorInstance = null;
    try {
      old?.close();
    } catch (_) {}
  }

  bool _isValidCoord(double? lat, double? lng) {
    if (lat == null || lng == null) return false;
    if (lat == 0.0 && lng == 0.0) return false;
    return lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180;
  }

  String? _firstNonEmpty(List<String?> candidates) {
    for (final c in candidates) {
      if (c != null && c.trim().isNotEmpty) return c.trim();
    }
    return null;
  }

  Future<(int, int)?> _readImageDimensions(File file) async {
    final len = await file.length();
    final maxRead = len < 131072 ? len : 131072;
    final raf = await file.open();
    try {
      final bytes = await raf.read(maxRead);
      final dims = _readJpegSize(bytes);
      if (dims == null) return null;
      // Check EXIF orientation 5..8 (swapped width/height after rotation)
      try {
        final tags = await readExifFromBytes(bytes);
        final orient = tags['Image Orientation']?.values.toList().firstOrNull;
        final orientInt = orient is int ? orient : int.tryParse('$orient');
        if (orientInt != null && orientInt >= 5 && orientInt <= 8) {
          return (dims.$2, dims.$1);
        }
      } catch (_) {}
      return dims;
    } finally {
      await raf.close();
    }
  }

  Future<(double, double)?> _readGpsFromExifFile(File file) async {
    final len = await file.length();
    // Read first 128 KB (EXIF headers sit at the start of JPEGs/HEICs)
    final maxRead = len < 131072 ? len : 131072;
    final raf = await file.open();
    try {
      final bytes = await raf.read(maxRead);
      final tags = await readExifFromBytes(bytes);
      final latTag = tags['GPS GPSLatitude'];
      final latRef = tags['GPS GPSLatitudeRef']?.printable.trim().toUpperCase();
      final lngTag = tags['GPS GPSLongitude'];
      final lngRef = tags['GPS GPSLongitudeRef']?.printable.trim().toUpperCase();
      if (latTag == null || lngTag == null) return null;
      final lat = _dmsToDecimal(latTag.values.toList(), latRef == 'S');
      final lng = _dmsToDecimal(lngTag.values.toList(), lngRef == 'W');
      if (lat == null || lng == null || !_isValidCoord(lat, lng)) return null;
      return (lat, lng);
    } finally {
      await raf.close();
    }
  }

  double? _dmsToDecimal(List<dynamic> values, bool negative) {
    if (values.length < 3) return null;
    double toDouble(dynamic v) {
      if (v is Ratio) return v.denominator == 0 ? 0 : v.numerator / v.denominator;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString()) ?? 0;
    }

    final deg = toDouble(values[0]);
    final min = toDouble(values[1]);
    final sec = toDouble(values[2]);
    final val = deg + (min / 60.0) + (sec / 3600.0);
    return negative ? -val : val;
  }

  /// Fast JPEG SOF header parser so we get exact dimensions with zero decode overhead.
  (int, int)? _readJpegSize(List<int> bytes) {
    if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) return null;
    var i = 2;
    while (i + 9 < bytes.length) {
      if (bytes[i] != 0xFF) {
        i++;
        continue;
      }
      final marker = bytes[i + 1];
      if (marker == 0xC0 || marker == 0xC1 || marker == 0xC2) {
        final h = (bytes[i + 5] << 8) + bytes[i + 6];
        final w = (bytes[i + 7] << 8) + bytes[i + 8];
        if (w > 0 && h > 0) return (w, h);
      }
      final segLen = (bytes[i + 2] << 8) + bytes[i + 3];
      if (segLen < 2) break;
      i += 2 + segLen;
    }
    return null;
  }

  void dispose() {
    _resetDetector();
  }
}
