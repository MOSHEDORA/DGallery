import '../models/gallery_models.dart';
import 'gallery_store.dart';

class _ParsedEntities {
  final List<String> personIds = [];
  final List<String> places = [];
  final List<String> countries = [];
  final List<String> timesOfDay = [];
  final List<String> seasons = [];
  final List<String> years = [];
  final List<String> categories = [];
  final List<String> scenes = [];
  final List<String> moods = [];
  final List<String> colors = [];
  final List<String> objects = [];
  final List<String> qualityFlags = [];
  final List<String> matchedPhotoIds = [];
  bool favoriteOnly = false;
  bool archivedOnly = false;
  bool trashedOnly = false;
  bool usesContext = false;
  bool wantsAll = false;

  bool get hasCriteria =>
      personIds.isNotEmpty ||
      places.isNotEmpty ||
      countries.isNotEmpty ||
      timesOfDay.isNotEmpty ||
      seasons.isNotEmpty ||
      years.isNotEmpty ||
      categories.isNotEmpty ||
      scenes.isNotEmpty ||
      moods.isNotEmpty ||
      colors.isNotEmpty ||
      objects.isNotEmpty ||
      qualityFlags.isNotEmpty ||
      favoriteOnly ||
      archivedOnly ||
      trashedOnly ||
      matchedPhotoIds.isNotEmpty;
}

class AiAgentService {
  static const List<String> suggestedPrompts = [
    'Summarize my gallery',
    'Who appears most?',
    'Show Maya at sunset',
    'Show Maya and Arjun together',
    'Golden hour photos',
    'Rename Unknown Person 1 to Kenji',
    'Favorite all Japan photos',
    'Create album Summer Vibes with beach & mountain',
    'Tag them vacation',
    'Move receipts to trash',
    'Where have I been?',
  ];

  static String _uid() => 'm_${DateTime.now().microsecondsSinceEpoch}';

  static _ParsedEntities _parse(GalleryStore store, String raw) {
    final q = raw.toLowerCase();
    final e = _ParsedEntities();
    e.usesContext = RegExp(r'\b(them|those|these|current|shown|above|selected|same)\b').hasMatch(q);
    e.wantsAll = RegExp(r'\b(all photos|every photo|everything|whole library|entire gallery)\b').hasMatch(q);

    for (final p in store.people) {
      final full = p.name.toLowerCase();
      final first = full.split(' ').first;
      if (q.contains(full) || (first.length >= 3 && first != 'unknown' && RegExp('\\b$first\\b').hasMatch(q))) {
        e.personIds.add(p.id);
      } else if (p.unnamed && RegExp(r'\bunknown(\s+person)?\s*#?1\b').hasMatch(q)) {
        e.personIds.add(p.id);
      }
    }

    for (final ph in store.photos) {
      final t = ph.title.toLowerCase();
      if (q.contains(t)) {
        e.matchedPhotoIds.add(ph.id);
      } else {
        final words = t
            .split(RegExp(r'\s+'))
            .where((w) => w.length >= 5 && !['photo', 'night', 'morning', 'spring', 'summer', 'winter', 'autumn', 'golden'].contains(w));
        if (words.any((w) => RegExp('\\b$w\\b').hasMatch(q))) {
          e.matchedPhotoIds.add(ph.id);
        }
      }
    }

    const cityAliases = {
      'kyoto': 'Kyoto', 'tokyo': 'Tokyo', 'santorini': 'Santorini', 'yosemite': 'Yosemite',
      'goa': 'Goa', 'interlaken': 'Interlaken', 'alps': 'Interlaken', 'swiss': 'Interlaken',
      'bengaluru': 'Bengaluru', 'bangalore': 'Bengaluru', 'reykjavik': 'Reykjavik',
      'mumbai': 'Mumbai', 'paris': 'Paris',
    };
    cityAliases.forEach((k, v) {
      if (RegExp('\\b$k\\b').hasMatch(q) && !e.places.contains(v)) e.places.add(v);
    });

    const countryAliases = {
      'japan': 'Japan', 'greece': 'Greece', 'usa': 'USA', 'america': 'USA',
      'india': 'India', 'switzerland': 'Switzerland', 'iceland': 'Iceland', 'france': 'France',
    };
    countryAliases.forEach((k, v) {
      if (RegExp('\\b$k\\b').hasMatch(q) && !e.countries.contains(v)) e.countries.add(v);
    });

    if (RegExp(r'\b(golden hour|sunset|dusk|evening)\b').hasMatch(q)) e.timesOfDay.add('Golden Hour');
    if (RegExp(r'\b(morning|sunrise|dawn|breakfast)\b').hasMatch(q)) e.timesOfDay.add('Morning');
    if (RegExp(r'\b(midday|noon|afternoon|sunny)\b').hasMatch(q)) e.timesOfDay.add('Midday');
    if (RegExp(r'\b(night|nights|dark|stars|late-night)\b').hasMatch(q)) e.timesOfDay.add('Night');

    if (RegExp(r'\bspring\b').hasMatch(q)) e.seasons.add('Spring');
    if (RegExp(r'\bsummer\b').hasMatch(q)) e.seasons.add('Summer');
    if (RegExp(r'\b(autumn|fall)\b').hasMatch(q)) e.seasons.add('Autumn');
    if (RegExp(r'\bwinter\b').hasMatch(q)) e.seasons.add('Winter');

    for (final m in RegExp(r'\b(2025|2026)\b').allMatches(q)) {
      final y = m.group(1)!;
      if (!e.years.contains(y)) e.years.add(y);
    }

    if (RegExp(r'\b(travel|trip|trips|vacation)\b').hasMatch(q)) e.categories.add('Travel');
    if (RegExp(r'\b(food|meal|dinner|ramen|noodles|coffee|cafe|espresso)\b').hasMatch(q)) e.categories.add('Food');
    if (RegExp(r'\b(pet|pets|dog|dogs|retriever)\b').hasMatch(q)) e.categories.add('Pets');
    if (RegExp(r'\b(portrait|portraits|selfie)\b').hasMatch(q)) e.categories.add('Portrait');
    if (RegExp(r'\b(nature|landscape|landscapes)\b').hasMatch(q)) e.categories.add('Nature');
    if (RegExp(r'\b(document|documents|receipt|receipts|passport|boarding|itinerary)\b').hasMatch(q)) e.categories.add('Document');
    if (RegExp(r'\b(architecture|bistro)\b').hasMatch(q)) e.categories.add('Architecture');
    if (RegExp(r'\b(friends|group|people)\b').hasMatch(q)) e.categories.add('People');

    if (RegExp(r'\bbeach\b').hasMatch(q)) e.scenes.add('Beach');
    if (RegExp(r'\b(mountain|mountains|hike|hiking|alpine|ridge)\b').hasMatch(q)) e.scenes.add('Mountain');
    if (RegExp(r'\bstreet\b').hasMatch(q)) e.scenes.add('Street');
    if (RegExp(r'\brooftop\b').hasMatch(q)) e.scenes.add('Rooftop');
    if (RegExp(r'\bcafe\b').hasMatch(q)) e.scenes.add('Cafe');
    if (RegExp(r'\bstudio\b').hasMatch(q)) e.scenes.add('Studio');
    if (RegExp(r'\b(aurora|northern lights|night sky)\b').hasMatch(q)) e.scenes.add('Night Sky');

    if (RegExp(r'\b(joyful|happy|smiling|laughing)\b').hasMatch(q)) e.moods.add('Joyful');
    if (RegExp(r'\b(serene|calm|peaceful)\b').hasMatch(q)) e.moods.add('Serene');
    if (RegExp(r'\bcozy\b').hasMatch(q)) e.moods.add('Cozy');
    if (RegExp(r'\b(adventurous|adventure)\b').hasMatch(q)) e.moods.add('Adventurous');
    if (RegExp(r'\b(nostalgic|vintage)\b').hasMatch(q)) e.moods.add('Nostalgic');
    if (RegExp(r'\b(productive|work|desk)\b').hasMatch(q)) e.moods.add('Productive');

    if (RegExp(r'\b(amber|warm|orange|gold)\b').hasMatch(q) && !q.contains('golden hour')) e.colors.add('Warm Amber');
    if (RegExp(r'\b(blue|ocean|turquoise|aqua)\b').hasMatch(q)) e.colors.add('Ocean Blue');
    if (RegExp(r'\b(green|emerald|forest)\b').hasMatch(q)) e.colors.add('Forest Green');
    if (RegExp(r'\b(coral|pink|peach)\b').hasMatch(q)) e.colors.add('Coral Sunset');
    if (RegExp(r'\b(neutral|beige|cream|minimal|linen)\b').hasMatch(q)) e.colors.add('Neutral Linen');

    for (final ob in const ['lantern', 'ramen', 'dog', 'laptop', 'coffee', 'bicycle', 'passport', 'receipt', 'monstera', 'plant', 'aurora', 'cabin', 'lake', 'river', 'wine']) {
      if (RegExp('\\b${ob}s?\\b').hasMatch(q)) e.objects.add(ob);
    }

    if (RegExp(r'\b(blur|blurry|soft)\b').hasMatch(q)) e.qualityFlags.add('Soft');
    if (RegExp(r'\b(duplicate|duplicates)\b').hasMatch(q)) e.qualityFlags.add('Duplicate');
    if (RegExp(r'\b(hero|best|sharp)\b').hasMatch(q)) e.qualityFlags.add('Hero Shot');
    if (RegExp(r'\b(low.?light)\b').hasMatch(q)) e.qualityFlags.add('Low-Light');

    if (RegExp(r'\b(favorite|favorites|starred|loved)\b').hasMatch(q) && !RegExp(r'^\s*(favorite|star|like|unfavorite|unstar)\b').hasMatch(q)) {
      e.favoriteOnly = true;
    }
    if (RegExp(r'\barchived\b').hasMatch(q)) e.archivedOnly = true;
    if (RegExp(r'\b(trashed|deleted)\b').hasMatch(q)) e.trashedOnly = true;

    return e;
  }

  static List<GalleryPhoto> _resolve(GalleryStore store, _ParsedEntities e, {bool includeTrashed = false, bool includeArchived = false}) {
    if (e.usesContext && !e.hasCriteria) {
      if (store.selectedIds.isNotEmpty) {
        return store.selectedIds.map(store.photoById).whereType<GalleryPhoto>().toList();
      }
      if (store.lastResultIds.isNotEmpty) {
        return store.lastResultIds.map(store.photoById).whereType<GalleryPhoto>().toList();
      }
    }

    var pool = store.photos.where((p) {
      if (includeTrashed) return true;
      if (e.trashedOnly) return p.trashed;
      if (p.trashed) return false;
      if (includeArchived) return true;
      if (e.archivedOnly) return p.archived;
      if (p.archived) return false;
      return true;
    }).toList();

    if (e.wantsAll && !e.hasCriteria) return pool;

    if (e.personIds.isNotEmpty) {
      pool = pool.where((p) => e.personIds.every((pid) => p.faces.any((fc) => fc.personId == pid))).toList();
    }
    if (e.places.isNotEmpty || e.countries.isNotEmpty) {
      pool = pool.where((p) => e.places.contains(p.place.city) || e.countries.contains(p.place.country)).toList();
    }
    if (e.timesOfDay.isNotEmpty) pool = pool.where((p) => e.timesOfDay.contains(p.timeOfDay)).toList();
    if (e.seasons.isNotEmpty) pool = pool.where((p) => e.seasons.contains(p.season)).toList();
    if (e.years.isNotEmpty) pool = pool.where((p) => e.years.any((y) => p.date.year.toString() == y)).toList();
    if (e.colors.isNotEmpty) pool = pool.where((p) => e.colors.contains(p.colorFamily)).toList();
    if (e.moods.isNotEmpty) pool = pool.where((p) => e.moods.contains(p.mood)).toList();
    if (e.favoriteOnly) pool = pool.where((p) => p.favorite).toList();
    if (e.qualityFlags.isNotEmpty) {
      pool = pool.where((p) => e.qualityFlags.any((qf) => p.qualityFlags.any((x) => x.toLowerCase().contains(qf.toLowerCase())))).toList();
    }
    if (e.categories.isNotEmpty || e.scenes.isNotEmpty || e.objects.isNotEmpty) {
      pool = pool.where((p) {
        final hitCat = e.categories.contains(p.category);
        final hitScn = e.scenes.contains(p.scene);
        final hitObj = e.objects.any((ob) =>
            p.objects.any((x) => x.toLowerCase().contains(ob)) ||
            p.tags.any((t) => t.toLowerCase().contains(ob)) ||
            p.title.toLowerCase().contains(ob));
        return hitCat || hitScn || hitObj;
      }).toList();
    }
    if (pool.isEmpty && e.matchedPhotoIds.isNotEmpty) {
      pool = e.matchedPhotoIds.map(store.photoById).whereType<GalleryPhoto>().where((p) => includeTrashed || !p.trashed).toList();
    } else if (e.matchedPhotoIds.isNotEmpty && e.personIds.isEmpty && e.places.isEmpty && e.countries.isEmpty && e.categories.isEmpty && e.scenes.isEmpty && e.objects.isEmpty && e.timesOfDay.isEmpty) {
      pool = pool.where((p) => e.matchedPhotoIds.contains(p.id)).toList();
    }

    pool.sort((a, b) => b.date.compareTo(a.date));
    return pool;
  }

  static void execute(GalleryStore store, String rawInput) {
    final text = rawInput.trim();
    if (text.isEmpty) return;
    store.addMessage(AgentMessage(id: _uid(), isUser: true, text: text));
    final q = text.toLowerCase();

    // 1. Undo
    if (RegExp(r'^(undo|revert|roll\s*back)\b').hasMatch(q)) {
      final undone = store.undoLast();
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: undone != null ? 'Undid: **$undone**.' : 'Nothing to undo yet — once you make a change, you can undo it anytime.',
      ));
      return;
    }

    // 2. Rename Person
    final renPerson = RegExp(r'^(?:rename|call|name|label)\s+(?:person\s+|face\s+)?(.+?)\s+(?:to|as)\s+(.+)$', caseSensitive: false).firstMatch(text);
    if (renPerson != null && !renPerson.group(1)!.toLowerCase().contains('album')) {
      final target = renPerson.group(1)!.trim().toLowerCase();
      final newName = renPerson.group(2)!.trim().replaceAll(RegExp(r'[.!?]+$'), '');
      PersonCluster? match;
      for (final p in store.people) {
        if (p.name.toLowerCase() == target || p.name.toLowerCase().contains(target) || (p.unnamed && RegExp(r'unknown(\s*person)?\s*#?1').hasMatch(target))) {
          match = p;
          break;
        }
      }
      if (match != null && newName.isNotEmpty) {
        final oldName = match.name;
        store.renamePerson(match.id, newName);
        final related = store.photos.where((ph) => ph.faces.any((f) => f.personId == match!.id)).map((ph) => ph.id).toList();
        store.addMessage(AgentMessage(
          id: _uid(),
          isUser: false,
          text: 'Done! Renamed **$oldName** to **$newName** across all ${related.length} photo${related.length == 1 ? '' : 's'}.',
          receipt: 'Renamed "$oldName" → "$newName"',
          canUndo: true,
          previewIds: related,
          actions: [AgentActionChip(label: "Show $newName", type: 'filter_person', payload: match.id)],
        ));
        return;
      }
    }

    // 3. Empty Trash / Restore
    if (RegExp(r'\bempty\s+(the\s+)?trash\b').hasMatch(q)) {
      final count = store.photos.where((p) => p.trashed).length;
      if (count == 0) {
        store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Your trash is already empty.'));
        return;
      }
      store.emptyTrash();
      store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Permanently removed **$count** item${count > 1 ? 's' : ''} from Trash.', receipt: 'Emptied Trash ($count)', canUndo: true));
      return;
    }

    if (RegExp(r'\brestore\b').hasMatch(q)) {
      final count = store.photos.where((p) => p.trashed).length;
      if (count == 0) {
        store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Trash is empty — nothing to restore.'));
        return;
      }
      store.restoreAllTrash();
      store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Restored **$count** photo${count > 1 ? 's' : ''} back to your gallery.', receipt: 'Restored $count photo(s)', canUndo: true));
      return;
    }

    // 4. Create Album
    final createAlb = RegExp(r'^(?:create|make|new)\s+(?:an?\s+|new\s+)?album\s+(?:called|named)?\s*([^"]+?)(?:\s+(?:with|and\s+add|containing)\s+(.+))?$', caseSensitive: false).firstMatch(text);
    if (createAlb != null) {
      final albName = createAlb.group(1)!.trim().replaceAll(RegExp(r'[.!?]+$'), '');
      final clause = createAlb.group(2)?.trim() ?? '';
      final targets = clause.isNotEmpty ? _resolve(store, _parse(store, clause)) : <GalleryPhoto>[];
      store.createAlbum(albName, clause.isNotEmpty ? 'From "$clause"' : 'Created by DGallery Agent', targets.map((p) => p.id).toList());
      final createdId = store.albums.last.id;
      store.lastResultIds = targets.map((p) => p.id).toList();
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: targets.isNotEmpty
            ? 'Created album **$albName** and added **${targets.length}** matching photo${targets.length > 1 ? 's' : ''}.'
            : 'Created empty album **$albName**.',
        receipt: 'Created album "$albName" (${targets.length} photos)',
        canUndo: true,
        previewIds: targets.map((p) => p.id).toList(),
        actions: [AgentActionChip(label: 'Open $albName', type: 'album', payload: createdId)],
      ));
      return;
    }

    // 5. Add to Album
    final addAlb = RegExp(r'^(?:add|put|save)\s+(.+?)\s+(?:to|in|into)\s+(?:the\s+)?(?:album\s+)?(.+)$', caseSensitive: false).firstMatch(text);
    if (addAlb != null && !addAlb.group(1)!.toLowerCase().contains('tag')) {
      final targets = _resolve(store, _parse(store, addAlb.group(1)!));
      final targetAlbName = addAlb.group(2)!.trim().replaceAll(RegExp(r'\balbum\b', caseSensitive: false), '').trim().replaceAll(RegExp(r'[.!?]+$'), '');
      if (targets.isNotEmpty && !['trash', 'archive', 'favorites'].contains(targetAlbName.toLowerCase())) {
        store.pushHistory('Add to album "$targetAlbName"');
        PhotoAlbum? alb;
        for (final a in store.albums) {
          if (a.name.toLowerCase().contains(targetAlbName.toLowerCase())) {
            alb = a;
            break;
          }
        }
        if (alb == null) {
          alb = PhotoAlbum(id: 'alb_${DateTime.now().millisecondsSinceEpoch}', name: targetAlbName, desc: 'Created by DGallery Agent', photoIds: []);
          store.albums.add(alb);
        }
        var added = 0;
        for (final p in targets) {
          if (!alb.photoIds.contains(p.id)) {
            alb.photoIds.add(p.id);
            added++;
          }
        }
        store.notifyChanged();
        store.addMessage(AgentMessage(
          id: _uid(),
          isUser: false,
          text: 'Added **$added** photo${added == 1 ? '' : 's'} to **${alb.name}**.',
          receipt: 'Updated "${alb.name}" (+$added)',
          canUndo: true,
          previewIds: targets.map((p) => p.id).toList(),
          actions: [AgentActionChip(label: 'Open ${alb.name}', type: 'album', payload: alb.id)],
        ));
        return;
      }
    }

    // 6. Favorite / Unfavorite
    if (RegExp(r'^(unfavorite|unstar|unlike|favorite|star|heart|like)\b').hasMatch(q)) {
      final unfav = RegExp(r'^(unfavorite|unstar|unlike)\b').hasMatch(q);
      final targets = _resolve(store, _parse(store, text.replaceFirst(RegExp(r'^(unfavorite|unstar|unlike|favorite|star|heart|like)\s*', caseSensitive: false), '')));
      if (targets.isEmpty) {
        store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'No matching photos found to ${unfav ? 'unfavorite' : 'favorite'}.'));
        return;
      }
      store.pushHistory('${unfav ? 'Unfavorite' : 'Favorite'} ${targets.length} photos');
      for (final p in targets) {
        p.favorite = !unfav;
      }
      store.notifyChanged();
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: '${unfav ? 'Removed' : 'Added'} **${targets.length}** photo${targets.length > 1 ? 's' : ''} ${unfav ? 'from' : 'to'} **Favorites**.',
        receipt: '${unfav ? 'Unfavorited' : 'Favorited'} ${targets.length} photo(s)',
        canUndo: true,
        previewIds: targets.map((p) => p.id).toList(),
        actions: const [AgentActionChip(label: 'Open Favorites', type: 'section', payload: LibrarySection.favorites)],
      ));
      return;
    }

    // 7. Tag photos ("add tag X to Y", "tag Y with X", "tag them X")
    final addTag = RegExp(r'^(?:add\s+tag\s+|tag\s+)(?:([a-z0-9_-]+)\s+to\s+(.+)|(.+?)\s+(?:with|as)\s+(?:tag\s+)?([a-z0-9_-]+)|(them|those|these|all|favorites)\s+([a-z0-9_-]+))$', caseSensitive: false).firstMatch(text);
    if (addTag != null) {
      final tag = (addTag.group(1) ?? addTag.group(4) ?? addTag.group(6))!.toLowerCase();
      final targetStr = (addTag.group(2) ?? addTag.group(3) ?? addTag.group(5))!;
      final targets = _resolve(store, _parse(store, targetStr));
      if (targets.isNotEmpty) {
        store.pushHistory('Add tag #$tag');
        for (final p in targets) {
          if (!p.tags.contains(tag)) p.tags.add(tag);
        }
        store.notifyChanged();
        store.addMessage(AgentMessage(
          id: _uid(),
          isUser: false,
          text: 'Added tag **#$tag** to **${targets.length}** photo${targets.length > 1 ? 's' : ''}.',
          receipt: 'Tagged #$tag (${targets.length})',
          canUndo: true,
          previewIds: targets.map((p) => p.id).toList(),
        ));
        return;
      }
    }

    // 8. Move to Trash / Delete
    if (RegExp(r'^(move\s+.+\s+to\s+trash|delete|trash|remove)\b').hasMatch(q) && !q.contains('album') && !q.contains('tag')) {
      final stripped = text.replaceFirst(RegExp(r'^(move|delete|trash|remove)\s+', caseSensitive: false), '').replaceFirst(RegExp(r'\s+to\s+trash$', caseSensitive: false), '');
      final targets = _resolve(store, _parse(store, stripped));
      if (targets.isEmpty) {
        store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'I couldn\'t find matching photos to move to Trash.'));
        return;
      }
      store.pushHistory('Move ${targets.length} to trash');
      for (final p in targets) {
        p.trashed = true;
        p.archived = false;
      }
      store.selectedIds.clear();
      store.notifyChanged();
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: 'Moved **${targets.length}** photo${targets.length > 1 ? 's' : ''} to **Trash**.',
        receipt: 'Trashed ${targets.length} photo(s)',
        canUndo: true,
        previewIds: targets.map((p) => p.id).toList(),
        actions: const [AgentActionChip(label: 'View Trash', type: 'section', payload: LibrarySection.trash)],
      ));
      return;
    }

    // 9. Archive / Unarchive
    if (RegExp(r'^(archive|unarchive)\b').hasMatch(q)) {
      final unarch = q.startsWith('unarchive');
      final targets = _resolve(store, _parse(store, text.replaceFirst(RegExp(r'^(archive|unarchive)\s*', caseSensitive: false), '')), includeArchived: unarch);
      if (targets.isNotEmpty) {
        store.pushHistory('${unarch ? 'Unarchive' : 'Archive'} ${targets.length}');
        for (final p in targets) {
          p.archived = !unarch;
        }
        store.notifyChanged();
        store.addMessage(AgentMessage(
          id: _uid(),
          isUser: false,
          text: '${unarch ? 'Unarchived' : 'Archived'} **${targets.length}** photo${targets.length > 1 ? 's' : ''}.',
          receipt: '${unarch ? 'Unarchived' : 'Archived'} ${targets.length}',
          canUndo: true,
          previewIds: targets.map((p) => p.id).toList(),
        ));
        return;
      }
    }

    // 10. Navigation Commands
    if (RegExp(r'^(open|go to|switch to|show)\s+(the\s+)?(people|faces)\b').hasMatch(q) && q.split(' ').length <= 4) {
      store.setTab(1);
      store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Opened **People & Faces**.'));
      return;
    }
    if (RegExp(r'^(open|go to|switch to|show)\s+(the\s+)?(places|map|locations)\b').hasMatch(q)) {
      store.setTab(2);
      store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Opened **Places & Map**.'));
      return;
    }
    if (RegExp(r'^(open|go to|switch to|show)\s+(the\s+)?(?:ai\s+)?(categories|tags|colors|objects|scenes|explore|time|moments)\b').hasMatch(q)) {
      store.setTab(3);
      store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Opened **Explore** — Time, Moments & AI Categories.'));
      return;
    }
    if (RegExp(r'^(open|go to|switch to|show)\s+(the\s+)?albums?\b').hasMatch(q)) {
      store.setTab(4);
      store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Opened **Albums** (${store.albums.length} collections).'));
      return;
    }
    if (RegExp(r'^(open|go to|switch to|show)\s+(the\s+)?(favorites|starred)\b').hasMatch(q)) {
      store.openSection(LibrarySection.favorites);
      store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Showing **Favorites**.'));
      return;
    }
    if (RegExp(r'^(open|go to|switch to|show)\s+(the\s+)?trash\b').hasMatch(q)) {
      store.openSection(LibrarySection.trash);
      store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Opened **Trash**.'));
      return;
    }
    if (RegExp(r'^(clear|reset)\s+filters?\b').hasMatch(q) || RegExp(r'^show\s+all(\s+photos)?$').hasMatch(q)) {
      store.clearFilters();
      store.setTab(0);
      store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Cleared filters and returned to **All Photos**.'));
      return;
    }

    // 11. Q&A / Analytics
    final active = store.activePhotos;

    if (RegExp(r'\b(summarize|summary|overview|stats|insights|storage)\b').hasMatch(q)) {
      final counts = store.people
          .map((p) => MapEntry(p.name, active.where((ph) => ph.faces.any((f) => f.personId == p.id)).length))
          .toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final countries = active.map((p) => p.place.country).toSet().toList();
      final unnamed = store.people.where((p) => p.unnamed).toList();
      final favs = active.where((p) => p.favorite).length;
      final totalMb = store.photos.fold<double>(0, (acc, p) => acc + p.sizeMb).toStringAsFixed(1);
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: '**Gallery Summary**\n'
            '• **${active.length}** active photos ($favs favorites, $totalMb MB)\n'
            '• **Top person**: ${counts.isNotEmpty ? counts.first.key : '—'} (${counts.isNotEmpty ? counts.first.value : 0} photos)\n'
            '• **${countries.length} countries**: ${countries.join(', ')}\n'
            '• **${store.albums.length} albums**: ${store.albums.map((a) => a.name).join(', ')}\n'
            '• **Golden Hour**: ${active.where((p) => p.timeOfDay == 'Golden Hour').length} · **Night**: ${active.where((p) => p.timeOfDay == 'Night').length} · **Morning**: ${active.where((p) => p.timeOfDay == 'Morning').length}',
        actions: unnamed.isNotEmpty
            ? [AgentActionChip(label: 'Name unknown face', type: 'rename_person', payload: unnamed.first.id)]
            : const [AgentActionChip(label: 'View Favorites', type: 'section', payload: LibrarySection.favorites)],
      ));
      return;
    }

    if (RegExp(r'\b(who appears|most photographed|top person|face stats)\b').hasMatch(q)) {
      final ranked = store.people
          .map((p) => MapEntry(p, active.where((ph) => ph.faces.any((f) => f.personId == p.id)).length))
          .toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final top = ranked.first;
      final topIds = active.where((ph) => ph.faces.any((f) => f.personId == top.key.id)).map((p) => p.id).toList();
      final lines = [
        for (var i = 0; i < ranked.length; i++)
          '${i + 1}. **${ranked[i].key.name}** — ${ranked[i].value} photo${ranked[i].value == 1 ? '' : 's'}${ranked[i].key.unnamed ? ' (unnamed)' : ''}',
      ].join('\n');
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: '**${top.key.name}** appears the most (**${top.value}** photos).\n\n$lines',
        previewIds: topIds,
        actions: [AgentActionChip(label: 'Show ${top.key.name.split(' ').first}', type: 'filter_person', payload: top.key.id)],
      ));
      return;
    }

    if (RegExp(r'\b(where have i been|list places|which countries)\b').hasMatch(q)) {
      final map = <String, int>{};
      for (final p in active) {
        final k = '${p.place.city}, ${p.place.country}';
        map[k] = (map[k] ?? 0) + 1;
      }
      final sorted = map.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: 'Photos across **${sorted.length} cities**:\n${sorted.map((e) => '• **${e.key}** — ${e.value}').join('\n')}',
        actions: const [AgentActionChip(label: 'Open Map', type: 'tab', payload: 2)],
      ));
      return;
    }

    if (q.startsWith('when')) {
      final matches = _resolve(store, _parse(store, q));
      if (matches.isNotEmpty) {
        final pick = RegExp(r'\b(first|oldest|earliest)\b').hasMatch(q) ? matches.last : matches.first;
        store.addMessage(AgentMessage(
          id: _uid(),
          isUser: false,
          text: 'Your matching photo is **${pick.title}**, taken on **${GalleryStore.formatShortDate(pick.date)}** at **${pick.place.venue}, ${pick.place.city}, ${pick.place.country}** (${pick.timeOfDay}).',
          previewIds: [pick.id],
          actions: [AgentActionChip(label: 'Inspect photo', type: 'inspect', payload: pick.id)],
        ));
      } else {
        store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'No matching photos found for that date query.'));
      }
      return;
    }

    if (q.startsWith('how many')) {
      final ents = _parse(store, q);
      final matches = ents.hasCriteria ? _resolve(store, ents) : active;
      final ids = matches.map((p) => p.id).toList();
      store.lastResultIds = ids;
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: 'You have **${matches.length}** matching photo${matches.length == 1 ? '' : 's'}.',
        previewIds: ids,
        actions: ids.isNotEmpty ? [AgentActionChip(label: 'Show in gallery', type: 'filter_ids', payload: ids)] : const [],
      ));
      return;
    }

    if (RegExp(r'^(tell me about|who is in|where was|describe|info about)\b').hasMatch(q)) {
      final matches = _resolve(store, _parse(store, q));
      if (matches.isNotEmpty) {
        final p = matches.first;
        final names = p.faces.map((f) => store.personById(f.personId)?.name).whereType<String>().toList();
        store.addMessage(AgentMessage(
          id: _uid(),
          isUser: false,
          text: '**${p.title}** (${GalleryStore.formatShortDate(p.date)}, ${p.timeOfDay}, ${p.season})\n'
              '• **Location**: ${p.place.venue}, ${p.place.city}, ${p.place.country}\n'
              '• **People**: ${names.isNotEmpty ? names.join(', ') : 'None'}\n'
              '• **Objects**: ${p.objects.join(', ')}\n'
              '• **Palette & Mood**: ${p.colorFamily} · ${p.mood}\n'
              '• **Camera**: ${p.exif.camera}, ${p.exif.lens} (Quality ${p.qualityScore}/100)',
          previewIds: [p.id],
          actions: [AgentActionChip(label: 'Open Inspector', type: 'inspect', payload: p.id)],
        ));
        return;
      }
    }

    // 12. Natural Search / Filter
    final ents = _parse(store, q);
    if (ents.hasCriteria || RegExp(r'^(show|find|filter|display|search|get)\b').hasMatch(q)) {
      final matches = _resolve(store, ents);
      if (matches.isNotEmpty) {
        final ids = matches.map((p) => p.id).toList();
        store.lastResultIds = ids;
        store.applyFilter(ActiveFilter(photoIds: ids, label: text.length > 22 ? '${text.substring(0, 22)}…' : text));
        store.addMessage(AgentMessage(
          id: _uid(),
          isUser: false,
          text: 'Showing **${matches.length}** matching photo${matches.length == 1 ? '' : 's'}. Follow up with *"favorite them"*, *"tag them vacation"*, or *"create album … with them"*.',
          previewIds: ids,
        ));
      } else {
        store.addMessage(AgentMessage(
          id: _uid(),
          isUser: false,
          text: 'No photos matched **"$text"**. Try searching by face (Maya, Arjun, Sofia), place (Kyoto, Santorini, Goa, Iceland), time (Golden Hour, Night), color (Ocean Blue, Warm Amber), or object (ramen, dog, laptop).',
        ));
      }
      return;
    }

    store.addMessage(AgentMessage(
      id: _uid(),
      isUser: false,
      text: 'I can answer questions, filter photos, or make undoable changes. Try:\n'
          '• **"Summarize my gallery"**\n'
          '• **"Show golden hour photos"**\n'
          '• **"Rename Unknown Person 1 to Kenji"**\n'
          '• **"Favorite all Japan photos"**',
    ));
  }
}
