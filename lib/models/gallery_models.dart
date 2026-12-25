import 'package:flutter/foundation.dart';

class FaceBox {
  final String personId;
  final double x; // 0..100 percentage
  final double y;
  final double w;
  final double h;

  const FaceBox({
    required this.personId,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
  });

  Map<String, dynamic> toJson() => {
        'personId': personId,
        'x': x,
        'y': y,
        'w': w,
        'h': h,
      };

  factory FaceBox.fromJson(Map<String, dynamic> j) => FaceBox(
        personId: j['personId'] as String,
        x: (j['x'] as num).toDouble(),
        y: (j['y'] as num).toDouble(),
        w: (j['w'] as num).toDouble(),
        h: (j['h'] as num).toDouble(),
      );
}

class PersonCluster {
  final String id;
  String name;
  bool unnamed;
  final String avatarPath;
  final bool isLocalAvatar;
  final String note;

  PersonCluster({
    required this.id,
    required this.name,
    required this.unnamed,
    required this.avatarPath,
    this.isLocalAvatar = false,
    required this.note,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'unnamed': unnamed,
        'avatarPath': avatarPath,
        'isLocalAvatar': isLocalAvatar,
        'note': note,
      };

  factory PersonCluster.fromJson(Map<String, dynamic> j) => PersonCluster(
        id: j['id'] as String,
        name: j['name'] as String,
        unnamed: j['unnamed'] as bool? ?? false,
        avatarPath: j['avatarPath'] as String,
        isLocalAvatar: j['isLocalAvatar'] as bool? ?? false,
        note: j['note'] as String? ?? '',
      );
}

class PhotoPlace {
  String city;
  String country;
  String venue;
  double lat;
  double lng;
  double mapX; // 0..100
  double mapY; // 0..56

  PhotoPlace({
    required this.city,
    required this.country,
    required this.venue,
    required this.lat,
    required this.lng,
    required this.mapX,
    required this.mapY,
  });

  Map<String, dynamic> toJson() => {
        'city': city,
        'country': country,
        'venue': venue,
        'lat': lat,
        'lng': lng,
        'mapX': mapX,
        'mapY': mapY,
      };

  factory PhotoPlace.fromJson(Map<String, dynamic> j) => PhotoPlace(
        city: j['city'] as String,
        country: j['country'] as String,
        venue: j['venue'] as String,
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        mapX: (j['mapX'] as num).toDouble(),
        mapY: (j['mapY'] as num).toDouble(),
      );
}

class PhotoExif {
  final String camera;
  final String lens;
  final String aperture;
  final String shutter;
  final int iso;

  const PhotoExif({
    required this.camera,
    required this.lens,
    required this.aperture,
    required this.shutter,
    required this.iso,
  });

  Map<String, dynamic> toJson() => {
        'camera': camera,
        'lens': lens,
        'aperture': aperture,
        'shutter': shutter,
        'iso': iso,
      };

  factory PhotoExif.fromJson(Map<String, dynamic> j) => PhotoExif(
        camera: j['camera'] as String,
        lens: j['lens'] as String,
        aperture: j['aperture'] as String,
        shutter: j['shutter'] as String,
        iso: (j['iso'] as num).toInt(),
      );
}

class GalleryPhoto {
  final String id;
  String title;
  final String path;
  final bool isLocalFile;
  final double aspectRatio;
  final DateTime date;
  final String timeOfDay;
  final String season;
  final PhotoPlace place;
  final List<FaceBox> faces;
  final String scene;
  final String category;
  final List<String> objects;
  final String mood;
  final String colorFamily;
  final List<String> palette;
  final List<String> tags;
  final String caption;
  bool favorite;
  bool archived;
  bool trashed;
  final int qualityScore;
  final List<String> qualityFlags;
  final int width;
  final int height;
  final double sizeMb;
  final PhotoExif exif;

  GalleryPhoto({
    required this.id,
    required this.title,
    required this.path,
    this.isLocalFile = false,
    required this.aspectRatio,
    required this.date,
    required this.timeOfDay,
    required this.season,
    required this.place,
    required this.faces,
    required this.scene,
    required this.category,
    required this.objects,
    required this.mood,
    required this.colorFamily,
    required this.palette,
    required this.tags,
    required this.caption,
    this.favorite = false,
    this.archived = false,
    this.trashed = false,
    required this.qualityScore,
    required this.qualityFlags,
    required this.width,
    required this.height,
    required this.sizeMb,
    required this.exif,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'path': path,
        'isLocalFile': isLocalFile,
        'aspectRatio': aspectRatio,
        'date': date.toIso8601String(),
        'timeOfDay': timeOfDay,
        'season': season,
        'place': place.toJson(),
        'faces': faces.map((f) => f.toJson()).toList(),
        'scene': scene,
        'category': category,
        'objects': objects,
        'mood': mood,
        'colorFamily': colorFamily,
        'palette': palette,
        'tags': tags,
        'caption': caption,
        'favorite': favorite,
        'archived': archived,
        'trashed': trashed,
        'qualityScore': qualityScore,
        'qualityFlags': qualityFlags,
        'width': width,
        'height': height,
        'sizeMb': sizeMb,
        'exif': exif.toJson(),
      };

  factory GalleryPhoto.fromJson(Map<String, dynamic> j) => GalleryPhoto(
        id: j['id'] as String,
        title: j['title'] as String,
        path: j['path'] as String,
        isLocalFile: j['isLocalFile'] as bool? ?? false,
        aspectRatio: (j['aspectRatio'] as num).toDouble(),
        date: DateTime.parse(j['date'] as String),
        timeOfDay: j['timeOfDay'] as String,
        season: j['season'] as String,
        place: PhotoPlace.fromJson(j['place'] as Map<String, dynamic>),
        faces: (j['faces'] as List)
            .map((e) => FaceBox.fromJson(e as Map<String, dynamic>))
            .toList(),
        scene: j['scene'] as String,
        category: j['category'] as String,
        objects: List<String>.from(j['objects'] as List),
        mood: j['mood'] as String,
        colorFamily: j['colorFamily'] as String,
        palette: List<String>.from(j['palette'] as List),
        tags: List<String>.from(j['tags'] as List),
        caption: j['caption'] as String,
        favorite: j['favorite'] as bool? ?? false,
        archived: j['archived'] as bool? ?? false,
        trashed: j['trashed'] as bool? ?? false,
        qualityScore: (j['qualityScore'] as num).toInt(),
        qualityFlags: List<String>.from(j['qualityFlags'] as List),
        width: (j['width'] as num).toInt(),
        height: (j['height'] as num).toInt(),
        sizeMb: (j['sizeMb'] as num).toDouble(),
        exif: PhotoExif.fromJson(j['exif'] as Map<String, dynamic>),
      );
}

class PhotoAlbum {
  final String id;
  String name;
  String desc;
  final List<String> photoIds;

  PhotoAlbum({
    required this.id,
    required this.name,
    required this.desc,
    required this.photoIds,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'desc': desc,
        'photoIds': photoIds,
      };

  factory PhotoAlbum.fromJson(Map<String, dynamic> j) => PhotoAlbum(
        id: j['id'] as String,
        name: j['name'] as String,
        desc: j['desc'] as String? ?? '',
        photoIds: List<String>.from(j['photoIds'] as List),
      );
}

enum LibrarySection { all, favorites, archive, trash }

enum GallerySort { newest, oldest, quality, title }

class ActiveFilter {
  final String? personId;
  final List<String>? personIds;
  final String? place;
  final String? country;
  final String? timeOfDay;
  final String? season;
  final String? monthLabel;
  final String? scene;
  final String? object;
  final String? mood;
  final String? colorFamily;
  final String? category;
  final String? qualityFlag;
  final String? camera;
  final String? albumId;
  final List<String>? photoIds;
  final String? label;

  const ActiveFilter({
    this.personId,
    this.personIds,
    this.place,
    this.country,
    this.timeOfDay,
    this.season,
    this.monthLabel,
    this.scene,
    this.object,
    this.mood,
    this.colorFamily,
    this.category,
    this.qualityFlag,
    this.camera,
    this.albumId,
    this.photoIds,
    this.label,
  });

  bool get isEmpty =>
      personId == null &&
      (personIds == null || personIds!.isEmpty) &&
      place == null &&
      country == null &&
      timeOfDay == null &&
      season == null &&
      monthLabel == null &&
      scene == null &&
      object == null &&
      mood == null &&
      colorFamily == null &&
      category == null &&
      qualityFlag == null &&
      camera == null &&
      albumId == null &&
      photoIds == null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ActiveFilter &&
          personId == other.personId &&
          listEquals(personIds, other.personIds) &&
          place == other.place &&
          country == other.country &&
          timeOfDay == other.timeOfDay &&
          season == other.season &&
          monthLabel == other.monthLabel &&
          scene == other.scene &&
          object == other.object &&
          mood == other.mood &&
          colorFamily == other.colorFamily &&
          category == other.category &&
          qualityFlag == other.qualityFlag &&
          camera == other.camera &&
          albumId == other.albumId &&
          listEquals(photoIds, other.photoIds) &&
          label == other.label;

  @override
  int get hashCode => Object.hash(
        personId,
        place,
        country,
        timeOfDay,
        season,
        monthLabel,
        scene,
        object,
        mood,
        colorFamily,
        category,
        qualityFlag,
        camera,
        albumId,
        label,
      );
}

class AgentActionChip {
  final String label;
  final String type; // 'tab' | 'filter_person' | 'filter_ids' | 'section' | 'album' | 'inspect' | 'rename_person' | 'prompt'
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
