import 'package:flutter/foundation.dart';
import 'package:photo_manager/photo_manager.dart';

enum MediaKind { image, video }

enum MediaTypeFilter { all, photos, videos }

enum PermissionState { loading, granted, limited, denied }

enum PeopleGroupFilter {
  allWithPeople,
  single,
  twoPeople,
  group,
  smiling,
  noPeople,
}

class DetectedFaceBox {
  /// Normalized 0..1 coordinates relative to the image frame.
  final double x;
  final double y;
  final double w;
  final double h;
  final bool smiling;

  const DetectedFaceBox({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    this.smiling = false,
  });

  Map<String, dynamic> toJson() => {
        'x': x,
        'y': y,
        'w': w,
        'h': h,
        'smiling': smiling,
      };

  factory DetectedFaceBox.fromJson(Map<String, dynamic> j) => DetectedFaceBox(
        x: (j['x'] as num).toDouble(),
        y: (j['y'] as num).toDouble(),
        w: (j['w'] as num).toDouble(),
        h: (j['h'] as num).toDouble(),
        smiling: j['smiling'] as bool? ?? false,
      );
}

class PersonCluster {
  final String id;
  String name;
  String? coverAssetId;
  String? coverFilePath;

  PersonCluster({
    required this.id,
    required this.name,
    this.coverAssetId,
    this.coverFilePath,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'coverAssetId': coverAssetId,
        'coverFilePath': coverFilePath,
      };

  factory PersonCluster.fromJson(Map<String, dynamic> j) => PersonCluster(
        id: j['id'] as String,
        name: j['name'] as String,
        coverAssetId: j['coverAssetId'] as String?,
        coverFilePath: j['coverFilePath'] as String?,
      );
}

class MediaPlace {
  bool hasLocation;
  String label; // readable city/country or device folder
  String? city;
  String? region;
  String? country;
  double? lat;
  double? lng;

  MediaPlace({
    required this.hasLocation,
    required this.label,
    this.city,
    this.region,
    this.country,
    this.lat,
    this.lng,
  });

  String get displayPlace {
    if (city != null && city!.isNotEmpty) {
      if (country != null && country!.isNotEmpty) return '$city, $country';
      return city!;
    }
    if (region != null && region!.isNotEmpty) return region!;
    if (country != null && country!.isNotEmpty) return country!;
    if (hasLocation && lat != null && lng != null) {
      return '${lat!.toStringAsFixed(3)}°, ${lng!.toStringAsFixed(3)}°';
    }
    return label;
  }

  /// Projects real GPS longitude (-180..180) onto stylized map X (0..100).
  double get mapX => lng != null ? ((lng! + 180) / 360 * 100).clamp(4.0, 96.0) : 50.0;

  /// Projects real GPS latitude (-90..90) onto stylized map Y (0..56).
  double get mapY => lat != null ? ((90 - lat!) / 180 * 56).clamp(4.0, 52.0) : 28.0;
}

class GalleryMedia {
  final String id;
  final String? assetId;
  final AssetEntity? assetEntity;
  final String? localFilePath;
  String title;
  final MediaKind kind;
  final int durationSeconds;
  final double aspectRatio;
  final DateTime date;
  final String timeOfDay;
  final String season;
  final String orientation;
  final String deviceAlbum;
  final List<String> deviceAlbums;
  final MediaPlace place;
  final List<String> personIds;
  final String category;
  final List<String> tags;
  bool favorite;
  bool archived;
  bool trashed;
  final int width;
  final int height;
  final String? mimeType;

  // On-device ML Kit face detection results (null = not scanned yet)
  int? faceCount;
  bool hasSmilingFace;
  List<DetectedFaceBox> detectedFaces;

  GalleryMedia({
    required this.id,
    this.assetId,
    this.assetEntity,
    this.localFilePath,
    required this.title,
    required this.kind,
    this.durationSeconds = 0,
    required this.aspectRatio,
    required this.date,
    required this.timeOfDay,
    required this.season,
    required this.orientation,
    required this.deviceAlbum,
    this.deviceAlbums = const [],
    required this.place,
    List<String>? personIds,
    required this.category,
    List<String>? tags,
    this.favorite = false,
    this.archived = false,
    this.trashed = false,
    required this.width,
    required this.height,
    this.mimeType,
    this.faceCount,
    this.hasSmilingFace = false,
    List<DetectedFaceBox>? detectedFaces,
  })  : personIds = personIds ?? [],
        tags = tags ?? [],
        detectedFaces = detectedFaces ?? [];

  bool get isVideo => kind == MediaKind.video;

  String get peopleGroupLabel {
    final c = faceCount;
    final unit = isVideo ? 'Video' : 'Photo';
    if (c == null) return 'Not scanned';
    if (c == 0) return 'No People';
    if (c == 1) return 'Single $unit';
    if (c == 2) return 'Two-Person $unit';
    return 'Group $unit ($c)';
  }

  String get formattedDuration {
    if (!isVideo || durationSeconds <= 0) return '';
    final m = durationSeconds ~/ 60;
    final s = durationSeconds % 60;
    if (m >= 60) {
      final h = m ~/ 60;
      final rm = m % 60;
      return '$h:${rm.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}

class PhotoAlbum {
  final String id;
  String name;
  String desc;
  final List<String> mediaIds;

  PhotoAlbum({
    required this.id,
    required this.name,
    required this.desc,
    required this.mediaIds,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'desc': desc,
        'mediaIds': mediaIds,
      };

  factory PhotoAlbum.fromJson(Map<String, dynamic> j) => PhotoAlbum(
        id: j['id'] as String,
        name: j['name'] as String,
        desc: j['desc'] as String? ?? '',
        mediaIds: List<String>.from(j['mediaIds'] as List),
      );
}

class MediaOverlay {
  String? customTitle;
  bool favorite;
  bool archived;
  bool trashed;
  List<String> tags;
  List<String> personIds;

  // Cached ML face detection results
  bool faceScanned;
  int? faceCount;
  bool hasSmilingFace;
  List<DetectedFaceBox> detectedFaces;

  // Cached real GPS / reverse-geocoded or manually set location
  bool locationChecked;
  double? lat;
  double? lng;
  String? city;
  String? region;
  String? country;

  MediaOverlay({
    this.customTitle,
    this.favorite = false,
    this.archived = false,
    this.trashed = false,
    List<String>? tags,
    List<String>? personIds,
    this.faceScanned = false,
    this.faceCount,
    this.hasSmilingFace = false,
    List<DetectedFaceBox>? detectedFaces,
    this.locationChecked = false,
    this.lat,
    this.lng,
    this.city,
    this.region,
    this.country,
  })  : tags = tags ?? [],
        personIds = personIds ?? [],
        detectedFaces = detectedFaces ?? [];

  bool get isDefault =>
      customTitle == null &&
      !favorite &&
      !archived &&
      !trashed &&
      tags.isEmpty &&
      personIds.isEmpty &&
      !faceScanned &&
      !locationChecked &&
      city == null;

  Map<String, dynamic> toJson() => {
        'customTitle': customTitle,
        'favorite': favorite,
        'archived': archived,
        'trashed': trashed,
        'tags': tags,
        'personIds': personIds,
        'faceScanned': faceScanned,
        'faceCount': faceCount,
        'hasSmilingFace': hasSmilingFace,
        'detectedFaces': detectedFaces.map((f) => f.toJson()).toList(),
        'locationChecked': locationChecked,
        'lat': lat,
        'lng': lng,
        'city': city,
        'region': region,
        'country': country,
      };

  factory MediaOverlay.fromJson(Map<String, dynamic> j) => MediaOverlay(
        customTitle: j['customTitle'] as String?,
        favorite: j['favorite'] as bool? ?? false,
        archived: j['archived'] as bool? ?? false,
        trashed: j['trashed'] as bool? ?? false,
        tags: List<String>.from(j['tags'] as List? ?? const []),
        personIds: List<String>.from(j['personIds'] as List? ?? const []),
        faceScanned: j['faceScanned'] as bool? ?? false,
        faceCount: (j['faceCount'] as num?)?.toInt(),
        hasSmilingFace: j['hasSmilingFace'] as bool? ?? false,
        detectedFaces: (j['detectedFaces'] as List? ?? const [])
            .map((e) => DetectedFaceBox.fromJson(e as Map<String, dynamic>))
            .toList(),
        locationChecked: j['locationChecked'] as bool? ?? false,
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
        city: j['city'] as String?,
        region: j['region'] as String?,
        country: j['country'] as String?,
      );
}

enum LibrarySection { all, favorites, archive, trash }

enum GallerySort { newest, oldest, title, duration }

class ActiveFilter {
  final String? personId;
  final List<String>? personIds;
  final PeopleGroupFilter? peopleGroup;
  final String? deviceAlbum;
  final String? city;
  final String? timeOfDay;
  final String? season;
  final String? year;
  final String? monthLabel;
  final String? category;
  final String? orientation;
  final String? tag;
  final bool? gpsOnly;
  final String? albumId;
  final List<String>? mediaIds;
  final String? label;

  const ActiveFilter({
    this.personId,
    this.personIds,
    this.peopleGroup,
    this.deviceAlbum,
    this.city,
    this.timeOfDay,
    this.season,
    this.year,
    this.monthLabel,
    this.category,
    this.orientation,
    this.tag,
    this.gpsOnly,
    this.albumId,
    this.mediaIds,
    this.label,
  });

  bool get isEmpty =>
      personId == null &&
      (personIds == null || personIds!.isEmpty) &&
      peopleGroup == null &&
      deviceAlbum == null &&
      city == null &&
      timeOfDay == null &&
      season == null &&
      year == null &&
      monthLabel == null &&
      category == null &&
      orientation == null &&
      tag == null &&
      gpsOnly == null &&
      albumId == null &&
      mediaIds == null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ActiveFilter &&
          personId == other.personId &&
          listEquals(personIds, other.personIds) &&
          peopleGroup == other.peopleGroup &&
          deviceAlbum == other.deviceAlbum &&
          city == other.city &&
          timeOfDay == other.timeOfDay &&
          season == other.season &&
          year == other.year &&
          monthLabel == other.monthLabel &&
          category == other.category &&
          orientation == other.orientation &&
          tag == other.tag &&
          gpsOnly == other.gpsOnly &&
          albumId == other.albumId &&
          listEquals(mediaIds, other.mediaIds) &&
          label == other.label;

  @override
  int get hashCode => Object.hash(
        personId,
        peopleGroup,
        deviceAlbum,
        city,
        timeOfDay,
        season,
        year,
        monthLabel,
        category,
        orientation,
        tag,
        gpsOnly,
        albumId,
        label,
      );
}

class AgentActionChip {
  final String label;
  final String type;
  final dynamic payload;

  const AgentActionChip({
    required this.label,
    required this.type,
    required this.payload,
  });
}

class AgentMessage {
  final String id;
  final bool isUser;
  final String text;
  final String? receipt;
  final bool canUndo;
  final List<String> previewIds;
  final List<AgentActionChip> actions;

  const AgentMessage({
    required this.id,
    required this.isUser,
    required this.text,
    this.receipt,
    this.canUndo = false,
    this.previewIds = const [],
    this.actions = const [],
  });
}
