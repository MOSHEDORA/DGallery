import 'dart:io';

import 'package:exif/exif.dart';
import 'package:geocoding/geocoding.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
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

  const FaceDetectionResult({
    required this.faceCount,
    required this.hasSmilingFace,
    required this.boxes,
  });
}

class MediaIntelligenceService {
  FaceDetector? _faceDetectorInstance;
  FaceDetector get _faceDetector => _faceDetectorInstance ??= FaceDetector(
        options: FaceDetectorOptions(
          performanceMode: FaceDetectorMode.fast,
          enableClassification: true,
          minFaceSize: 0.08,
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

    // Reverse geocode with rounded ~1 km grid cache
    final cacheKey = '${lat.toStringAsFixed(2)},${lng.toStringAsFixed(2)}';
    Map<String, String?>? place = geocodeCache[cacheKey];
    if (place == null && _geocoderAvailable) {
      try {
        final present = await _geocoder.isPresent();
        if (!present) {
          _geocoderAvailable = false;
        } else {
          final marks = await _geocoder.placemarkFromCoordinates(lat, lng);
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

  /// Detects faces using on-device Google ML Kit (100% offline).
  Future<FaceDetectionResult?> detectFaces(GalleryMedia media) async {
    if (media.isVideo) return null;

    File? tempFile;
    try {
      String? pathToAnalyze;
      int imgW = media.width;
      int imgH = media.height;

      if (media.assetEntity != null) {
        // Prefer a reasonably sized JPEG thumbnail so ML Kit runs super fast & respects EXIF rotation!
        final bytes = await media.assetEntity!.thumbnailDataWithSize(
          const ThumbnailSize(720, 720),
          quality: 88,
        );
        if (bytes != null && bytes.isNotEmpty) {
          final tmpDir = await getTemporaryDirectory();
          tempFile = File('${tmpDir.path}/dgallery_face_${media.id.hashCode}.jpg');
          await tempFile.writeAsBytes(bytes, flush: true);
          pathToAnalyze = tempFile.path;
          final dims = _readJpegSize(bytes);
          if (dims != null) {
            imgW = dims.$1;
            imgH = dims.$2;
          }
        } else {
          final f = await media.assetEntity!.file;
          pathToAnalyze = f?.path;
        }
      } else if (media.localFilePath != null) {
        pathToAnalyze = media.localFilePath;
      }

      if (pathToAnalyze == null) return null;

      final input = InputImage.fromFilePath(pathToAnalyze);
      final faces = await _faceDetector.processImage(input);

      final safeW = imgW > 0 ? imgW.toDouble() : 1.0;
      final safeH = imgH > 0 ? imgH.toDouble() : 1.0;
      var smiling = false;
      final boxes = <DetectedFaceBox>[];

      for (final f in faces) {
        final rect = f.boundingBox;
        final isSmile = (f.smilingProbability ?? 0.0) >= 0.65;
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
      );
    } catch (_) {
      return null;
    } finally {
      if (tempFile != null) {
        try {
          if (await tempFile.exists()) await tempFile.delete();
        } catch (_) {}
      }
    }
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

  /// Fast JPEG SOF header parser so we get exact thumbnail dimensions with zero decode overhead.
  (int, int)? _readJpegSize(List<int> bytes) {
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
    _faceDetectorInstance?.close();
  }
}
