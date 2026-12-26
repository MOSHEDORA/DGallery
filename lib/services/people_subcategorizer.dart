import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/gallery_models.dart';
import 'gallery_store.dart';

enum DateBucketMode { month, year, day, timeOfDay, season }

class SubGroupBucket {
  final String id;
  final String label;
  final String subtitle;
  final List<GalleryMedia> items;
  final IconData icon;
  final String? personId;

  const SubGroupBucket({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.items,
    required this.icon,
    this.personId,
  });

  GalleryMedia? get cover => items.isNotEmpty ? items.first : null;
}

class FaceSubGroups {
  final List<SubGroupBucket> namedOrPairs;
  final List<SubGroupBucket> expressions;
  final List<SubGroupBucket> framing;
  final List<GalleryMedia> untagged;

  const FaceSubGroups({
    required this.namedOrPairs,
    required this.expressions,
    required this.framing,
    required this.untagged,
  });
}

class PlaceSubGroups {
  final List<SubGroupBucket> gpsPlaces;
  final List<SubGroupBucket> folders;

  const PlaceSubGroups({
    required this.gpsPlaces,
    required this.folders,
  });
}

/// Pure, offline sub-categorizer for photos inside Single, Two-Person, Group,
/// Smiling, All With People, or No People collections.
class PeopleSubcategorizer {
  static String groupTitle(PeopleGroupFilter g) => switch (g) {
        PeopleGroupFilter.single => 'Single',
        PeopleGroupFilter.twoPeople => 'Two-Person',
        PeopleGroupFilter.group => 'Group (3+)',
        PeopleGroupFilter.allWithPeople => 'All With People',
        PeopleGroupFilter.smiling => 'Smiling',
        PeopleGroupFilter.noPeople => 'No People',
      };

  static String countLabel(List<GalleryMedia> list) {
    final vids = list.where((m) => m.isVideo).length;
    final pics = list.length - vids;
    if (vids == 0) return '$pics ${pics == 1 ? 'photo' : 'photos'}';
    if (pics == 0) return '$vids ${vids == 1 ? 'video' : 'videos'}';
    return '$pics photo${pics == 1 ? '' : 's'} · $vids video${vids == 1 ? '' : 's'}';
  }

  static FaceSubGroups byFace(
    List<GalleryMedia> items,
    PeopleGroupFilter group,
    List<PersonCluster> people,
  ) {
    final nameById = {for (final p in people) p.id: p.name};
    final namedOrPairs = <SubGroupBucket>[];
    final untagged = <GalleryMedia>[];

    if (group == PeopleGroupFilter.twoPeople) {
      // Group Two-Person items by exact pair of tagged names (or single tagged person)
      final pairMap = <String, List<GalleryMedia>>{};
      final pairLabel = <String, String>{};
      for (final m in items) {
        final known = m.personIds.where(nameById.containsKey).toList()..sort();
        if (known.isEmpty) {
          untagged.add(m);
          continue;
        }
        final key = known.join('|');
        pairMap.putIfAbsent(key, () => []).add(m);
        if (known.length >= 2) {
          final sortedNames = [nameById[known[0]]!, nameById[known[1]]!]..sort();
          pairLabel[key] = '${sortedNames[0]} + ${sortedNames[1]}';
        } else {
          pairLabel[key] = '${nameById[known[0]]} + ?';
        }
      }
      pairMap.forEach((key, list) {
        namedOrPairs.add(SubGroupBucket(
          id: 'pair_$key',
          label: pairLabel[key]!,
          subtitle: countLabel(list),
          items: _sortedNewest(list),
          icon: Icons.people_outline,
        ));
      });
    } else {
      final personMap = <String, List<GalleryMedia>>{};
      for (final m in items) {
        final known = m.personIds.where(nameById.containsKey).toList();
        if (known.isEmpty) {
          untagged.add(m);
          continue;
        }
        for (final pid in known) {
          personMap.putIfAbsent(pid, () => []).add(m);
        }
      }
      personMap.forEach((pid, list) {
        namedOrPairs.add(SubGroupBucket(
          id: 'person_$pid',
          label: nameById[pid]!,
          subtitle: countLabel(list),
          items: _sortedNewest(list),
          icon: Icons.person_outline,
          personId: pid,
        ));
      });
    }
    namedOrPairs.sort((a, b) => b.items.length.compareTo(a.items.length));

    // Expressions using real ML Kit per-face smiling flags
    final expressions = <SubGroupBucket>[];
    if (group == PeopleGroupFilter.twoPeople) {
      final bothSmile = <GalleryMedia>[];
      final oneSmile = <GalleryMedia>[];
      final neutral = <GalleryMedia>[];
      for (final m in items) {
        final sc = m.detectedFaces.where((f) => f.smiling).length;
        if (sc >= 2) {
          bothSmile.add(m);
        } else if (sc == 1 || m.hasSmilingFace) {
          oneSmile.add(m);
        } else {
          neutral.add(m);
        }
      }
      if (bothSmile.isNotEmpty) {
        expressions.add(SubGroupBucket(
          id: 'exp_both_smile',
          label: 'Both Smiling',
          subtitle: countLabel(bothSmile),
          items: _sortedNewest(bothSmile),
          icon: Icons.sentiment_very_satisfied,
        ));
      }
      if (oneSmile.isNotEmpty) {
        expressions.add(SubGroupBucket(
          id: 'exp_one_smile',
          label: 'One Smiling',
          subtitle: countLabel(oneSmile),
          items: _sortedNewest(oneSmile),
          icon: Icons.sentiment_satisfied_alt,
        ));
      }
      if (neutral.isNotEmpty) {
        expressions.add(SubGroupBucket(
          id: 'exp_neutral',
          label: 'Calm / Neutral',
          subtitle: countLabel(neutral),
          items: _sortedNewest(neutral),
          icon: Icons.sentiment_neutral,
        ));
      }
    } else if (group != PeopleGroupFilter.noPeople) {
      final smiling = items.where((m) => m.hasSmilingFace).toList();
      final neutral = items.where((m) => !m.hasSmilingFace).toList();
      if (smiling.isNotEmpty) {
        expressions.add(SubGroupBucket(
          id: 'exp_smile',
          label: 'Smiling',
          subtitle: countLabel(smiling),
          items: _sortedNewest(smiling),
          icon: Icons.sentiment_very_satisfied,
        ));
      }
      if (neutral.isNotEmpty) {
        expressions.add(SubGroupBucket(
          id: 'exp_neutral',
          label: 'Calm / Neutral',
          subtitle: countLabel(neutral),
          items: _sortedNewest(neutral),
          icon: Icons.sentiment_neutral,
        ));
      }
    }

    // Shot framing computed from real ML Kit detected face bounding boxes
    final closeUp = <GalleryMedia>[];
    final portrait = <GalleryMedia>[];
    final wide = <GalleryMedia>[];
    for (final m in items) {
      if (m.detectedFaces.isEmpty) continue;
      final maxArea = m.detectedFaces.fold<double>(0.0, (acc, b) => math.max(acc, b.w * b.h));
      if (maxArea >= 0.045) {
        closeUp.add(m);
      } else if (maxArea >= 0.012) {
        portrait.add(m);
      } else {
        wide.add(m);
      }
    }

    final framing = <SubGroupBucket>[
      if (closeUp.isNotEmpty)
        SubGroupBucket(
          id: 'frame_closeup',
          label: 'Close-up / Selfie',
          subtitle: countLabel(closeUp),
          items: _sortedNewest(closeUp),
          icon: Icons.camera_front_outlined,
        ),
      if (portrait.isNotEmpty)
        SubGroupBucket(
          id: 'frame_portrait',
          label: 'Portrait Shot',
          subtitle: countLabel(portrait),
          items: _sortedNewest(portrait),
          icon: Icons.portrait_outlined,
        ),
      if (wide.isNotEmpty)
        SubGroupBucket(
          id: 'frame_wide',
          label: 'Full Body / Wide',
          subtitle: countLabel(wide),
          items: _sortedNewest(wide),
          icon: Icons.accessibility_new_outlined,
        ),
    ];

    return FaceSubGroups(
      namedOrPairs: namedOrPairs,
      expressions: expressions,
      framing: framing,
      untagged: _sortedNewest(untagged),
    );
  }

  static PlaceSubGroups byPlace(List<GalleryMedia> items) {
    final gpsMap = <String, List<GalleryMedia>>{};
    final folderMap = <String, List<GalleryMedia>>{};

    for (final m in items) {
      if (m.place.hasLocation) {
        final key = (m.place.city != null && m.place.city!.isNotEmpty)
            ? m.place.city!
            : (m.place.country != null && m.place.country!.isNotEmpty)
                ? m.place.country!
                : '${m.place.lat?.toStringAsFixed(2) ?? '0'}, ${m.place.lng?.toStringAsFixed(2) ?? '0'}';
        gpsMap.putIfAbsent(key, () => []).add(m);
      } else {
        final folder = m.deviceAlbum.trim().isEmpty ? 'Other' : m.deviceAlbum.trim();
        folderMap.putIfAbsent(folder, () => []).add(m);
      }
    }

    final gpsPlaces = gpsMap.entries
        .map((e) {
          final country = e.value.first.place.country;
          final sub = country != null && country.isNotEmpty && country != e.key
              ? '$country · ${e.value.length}'
              : countLabel(e.value);
          return SubGroupBucket(
            id: 'gps_${e.key}',
            label: e.key,
            subtitle: sub,
            items: _sortedNewest(e.value),
            icon: Icons.location_on_outlined,
          );
        })
        .toList()
      ..sort((a, b) => b.items.length.compareTo(a.items.length));

    final folders = folderMap.entries
        .map((e) => SubGroupBucket(
              id: 'folder_${e.key}',
              label: e.key,
              subtitle: countLabel(e.value),
              items: _sortedNewest(e.value),
              icon: Icons.folder_outlined,
            ))
        .toList()
      ..sort((a, b) => b.items.length.compareTo(a.items.length));

    return PlaceSubGroups(gpsPlaces: gpsPlaces, folders: folders);
  }

  static List<SubGroupBucket> byDate(List<GalleryMedia> items, DateBucketMode mode) {
    final map = <String, List<GalleryMedia>>{};
    final orderKeys = <String, DateTime>{};

    for (final m in items) {
      final key = switch (mode) {
        DateBucketMode.month => GalleryStore.formatMonthYear(m.date),
        DateBucketMode.year => '${m.date.year}',
        DateBucketMode.day => GalleryStore.formatShortDate(m.date),
        DateBucketMode.timeOfDay => m.timeOfDay,
        DateBucketMode.season => m.season,
      };
      map.putIfAbsent(key, () => []).add(m);
      final prev = orderKeys[key];
      if (prev == null || m.date.isAfter(prev)) {
        orderKeys[key] = m.date;
      }
    }

    final icon = switch (mode) {
      DateBucketMode.month => Icons.calendar_month_outlined,
      DateBucketMode.year => Icons.event_outlined,
      DateBucketMode.day => Icons.today_outlined,
      DateBucketMode.timeOfDay => Icons.wb_twilight_outlined,
      DateBucketMode.season => Icons.eco_outlined,
    };

    final buckets = map.entries
        .map((e) => SubGroupBucket(
              id: 'date_${mode.name}_${e.key}',
              label: e.key,
              subtitle: countLabel(e.value),
              items: _sortedNewest(e.value),
              icon: icon,
            ))
        .toList();

    if (mode == DateBucketMode.timeOfDay) {
      const rank = {'Morning': 0, 'Midday': 1, 'Golden Hour': 2, 'Night': 3};
      buckets.sort((a, b) => (rank[a.label] ?? 9).compareTo(rank[b.label] ?? 9));
    } else if (mode == DateBucketMode.season) {
      const rank = {'Spring': 0, 'Summer': 1, 'Autumn': 2, 'Winter': 3};
      buckets.sort((a, b) => (rank[a.label] ?? 9).compareTo(rank[b.label] ?? 9));
    } else {
      buckets.sort((a, b) => (orderKeys[b.label] ?? DateTime(0)).compareTo(orderKeys[a.label] ?? DateTime(0)));
    }
    return buckets;
  }

  static List<GalleryMedia> _sortedNewest(List<GalleryMedia> input) {
    final copy = List<GalleryMedia>.from(input);
    copy.sort((a, b) => b.date.compareTo(a.date));
    return copy;
  }
}
