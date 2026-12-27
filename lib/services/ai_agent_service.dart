import 'dart:async';

import '../models/gallery_models.dart';
import 'gallery_store.dart';

class _ParsedEntities {
  final List<String> personIds = [];
  PeopleGroupFilter? peopleGroup;
  final List<String> deviceAlbums = [];
  final List<String> cities = [];
  final List<String> timesOfDay = [];
  final List<String> seasons = [];
  final List<String> years = [];
  final List<String> categories = [];
  final List<String> orientations = [];
  final List<String> tags = [];
  final List<String> smartCategories = [];
  final List<String> matchedIds = [];
  MediaKind? onlyKind;
  bool longVideoOnly = false;
  bool shortVideoOnly = false;
  bool gpsOnly = false;
  bool favoriteOnly = false;
  bool archivedOnly = false;
  bool trashedOnly = false;
  bool usesContext = false;
  bool wantsAll = false;

  bool get hasCriteria =>
      personIds.isNotEmpty ||
      peopleGroup != null ||
      deviceAlbums.isNotEmpty ||
      cities.isNotEmpty ||
      timesOfDay.isNotEmpty ||
      seasons.isNotEmpty ||
      years.isNotEmpty ||
      categories.isNotEmpty ||
      orientations.isNotEmpty ||
      tags.isNotEmpty ||
      smartCategories.isNotEmpty ||
      matchedIds.isNotEmpty ||
      onlyKind != null ||
      longVideoOnly ||
      shortVideoOnly ||
      gpsOnly ||
      favoriteOnly ||
      archivedOnly ||
      trashedOnly;
}

class AiAgentService {
  static const List<String> suggestedPrompts = [
    'Categorize my photos',
    'Show Aadhaar cards',
    'Show QR codes',
    'Show bills and receipts',
    'Group by person',
    'Show single photos',
    'Show two person photos',
    'Show group photos',
    'Summarize my gallery',
    'Show GPS photos',
    'Show videos',
  ];

  static String _uid() => 'm_${DateTime.now().microsecondsSinceEpoch}';

  static _ParsedEntities _parse(GalleryStore store, String raw) {
    final q = raw.toLowerCase();
    final e = _ParsedEntities();
    e.usesContext = RegExp(r'\b(them|those|these|current|shown|above|selected|same)\b').hasMatch(q);
    e.wantsAll = RegExp(r'\b(all photos|all media|every photo|everything|whole library|entire gallery)\b').hasMatch(q);

    // Auto-detected People Groups
    if (RegExp(r'\b(group\s*photos?|group\s*shots?|groups|3\+\s*people|three\s*or\s*more)\b').hasMatch(q)) {
      e.peopleGroup = PeopleGroupFilter.group;
    } else if (RegExp(r'\b(two[\s-]*person|two[\s-]*people|2[\s-]*person|2[\s-]*people|couple|couples|duo)\b').hasMatch(q)) {
      e.peopleGroup = PeopleGroupFilter.twoPeople;
    } else if (RegExp(r'\b(single[\s-]*photos?|solo[\s-]*photos?|solo|selfie|selfies|one[\s-]*person|1[\s-]*person)\b').hasMatch(q)) {
      e.peopleGroup = PeopleGroupFilter.single;
    } else if (RegExp(r'\b(smiling|smile|smiles|happy faces?)\b').hasMatch(q)) {
      e.peopleGroup = PeopleGroupFilter.smiling;
    } else if (RegExp(r'\b(no[\s-]*people|without[\s-]*people|empty scenes?|no faces?)\b').hasMatch(q)) {
      e.peopleGroup = PeopleGroupFilter.noPeople;
    } else if (RegExp(r'\b(with[\s-]*people|people[\s-]*photos?|faces?\s*photos?|portraits?)\b').hasMatch(q)) {
      e.peopleGroup = PeopleGroupFilter.allWithPeople;
    }

    // Media kind
    if (RegExp(r'\b(video|videos|clip|clips|movie|movies|recording|recordings)\b').hasMatch(q)) {
      e.onlyKind = MediaKind.video;
    } else if (RegExp(r'\b(photos? only|images? only|pictures? only|still photos)\b').hasMatch(q)) {
      e.onlyKind = MediaKind.image;
    }
    if (RegExp(r'\blong videos?\b').hasMatch(q)) {
      e.onlyKind = MediaKind.video;
      e.longVideoOnly = true;
    }
    if (RegExp(r'\bshort (videos?|clips?)\b').hasMatch(q)) {
      e.onlyKind = MediaKind.video;
      e.shortVideoOnly = true;
    }

    // People labeled by user
    for (final p in store.people) {
      final full = p.name.toLowerCase();
      final first = full.split(' ').first;
      if (q.contains(full) || (first.length >= 2 && RegExp('\\b${RegExp.escape(first)}\\b').hasMatch(q))) {
        e.personIds.add(p.id);
      }
    }

    // Reverse-geocoded cities & countries
    final knownPlaces = <String>{};
    for (final m in store.items) {
      if (m.place.city != null && m.place.city!.length >= 3) knownPlaces.add(m.place.city!);
      if (m.place.country != null && m.place.country!.length >= 3) knownPlaces.add(m.place.country!);
    }
    for (final pl in knownPlaces) {
      if (q.contains(pl.toLowerCase())) e.cities.add(pl);
    }

    // Device folders / albums
    for (final alb in store.deviceAlbums) {
      final n = alb.name.toLowerCase();
      if (n.length >= 3 && q.contains(n)) e.deviceAlbums.add(alb.name);
    }

    // Smart auto-detected content categories (IDs, QR, UPI, bills, scenes)
    if (RegExp(r'\b(aadha?rs?|adhars?|uidai)\b').hasMatch(q)) e.smartCategories.add('aadhaar');
    if (RegExp(r'\b(pan\s*cards?|pancards?|e-pan)\b').hasMatch(q)) e.smartCategories.add('pan_card');
    if (RegExp(r'\bpassports?\b').hasMatch(q)) e.smartCategories.add('passport');
    if (RegExp(r'\b(driving\s*licen[cs]es?|dl\s*cards?|driver.?s\s*licen[cs]e)\b').hasMatch(q)) {
      e.smartCategories.add('driving_license');
    }
    if (RegExp(r'\b(voter\s*ids?|epic\s*cards?)\b').hasMatch(q)) e.smartCategories.add('voter_id');
    if (RegExp(r'\b(id\s*cards?|identity\s*cards?)\b').hasMatch(q)) e.smartCategories.add('id_card');
    if (RegExp(r'\b(qr\s*codes?|qrs?|qrcodes?)\b').hasMatch(q)) e.smartCategories.add('qr_code');
    if (RegExp(r'\b(upi|phonepe|gpay|google\s*pay|paytm|payments?)\b').hasMatch(q)) e.smartCategories.add('upi_payment');
    if (RegExp(r'\bbarcodes?\b').hasMatch(q)) e.smartCategories.add('barcode');
    if (RegExp(r'\b(bills?|receipts?|invoices?)\b').hasMatch(q)) e.smartCategories.add('bill_receipt');
    if (RegExp(r'\b(tickets?|boarding\s*pass|irctc|pnr)\b').hasMatch(q)) e.smartCategories.add('ticket_pass');
    if (RegExp(r'\b(certificates?|marksheets?|forms?)\b').hasMatch(q)) e.smartCategories.add('certificate');
    if (RegExp(r'\b(business\s*cards?|visiting\s*cards?)\b').hasMatch(q)) e.smartCategories.add('business_card');
    if (RegExp(r'\b(notes?|whiteboards?)\b').hasMatch(q)) e.smartCategories.add('notes_text');
    if (RegExp(r'\b(documents?|docs?|scans?|papers?)\b').hasMatch(q)) e.smartCategories.add('document');
    if (RegExp(r'\b(food|meals?|dishes?|coffee|cakes?|drinks?)\b').hasMatch(q)) e.smartCategories.add('food');
    if (RegExp(r'\b(pets?|dogs?|cats?|animals?)\b').hasMatch(q)) e.smartCategories.add('pets_animals');
    if (RegExp(r'\b(nature|mountains?|beaches?|sunsets?|landscapes?)\b').hasMatch(q)) e.smartCategories.add('nature');
    if (RegExp(r'\b(flowers?|plants?)\b').hasMatch(q)) e.smartCategories.add('flowers_plants');
    if (RegExp(r'\b(vehicles?|cars?|bikes?|motorcycles?)\b').hasMatch(q)) e.smartCategories.add('vehicles');
    if (RegExp(r'\b(celebrations?|weddings?|parties?|birthdays?|festivals?)\b').hasMatch(q)) {
      e.smartCategories.add('celebration');
    }
    if (RegExp(r'\b(buildings?|temples?|monuments?|architecture)\b').hasMatch(q)) e.smartCategories.add('architecture');
    if (RegExp(r'\b(fashion|sarees?|dresses?|outfits?)\b').hasMatch(q)) e.smartCategories.add('fashion');
    if (RegExp(r'\b(sports?|cricket|gym|fitness)\b').hasMatch(q)) e.smartCategories.add('sports');
    if (RegExp(r'\b(tech|gadgets?|laptops?|electronics?)\b').hasMatch(q)) e.smartCategories.add('electronics');

    // Folder-based categories
    if (RegExp(r'\bscreenshots?\b').hasMatch(q)) e.categories.add('Screenshot');
    if (RegExp(r'\bcamera\b').hasMatch(q)) e.categories.add('Camera');
    if (RegExp(r'\bwhatsapp\b').hasMatch(q)) e.categories.add('WhatsApp');
    if (RegExp(r'\bdownloads?\b').hasMatch(q)) e.categories.add('Download');
    if (RegExp(r'\brecordings?\b').hasMatch(q)) e.categories.add('Recording');

    // Time of day
    if (RegExp(r'\b(golden hour|sunset|dusk|evening)\b').hasMatch(q)) e.timesOfDay.add('Golden Hour');
    if (RegExp(r'\b(morning|sunrise|dawn)\b').hasMatch(q)) e.timesOfDay.add('Morning');
    if (RegExp(r'\b(midday|noon|afternoon)\b').hasMatch(q)) e.timesOfDay.add('Midday');
    if (RegExp(r'\b(night|nights|late night)\b').hasMatch(q)) e.timesOfDay.add('Night');

    // Seasons
    if (RegExp(r'\bspring\b').hasMatch(q)) e.seasons.add('Spring');
    if (RegExp(r'\bsummer\b').hasMatch(q)) e.seasons.add('Summer');
    if (RegExp(r'\b(autumn|fall)\b').hasMatch(q)) e.seasons.add('Autumn');
    if (RegExp(r'\bwinter\b').hasMatch(q)) e.seasons.add('Winter');

    // Years
    for (final m in RegExp(r'\b(20\d{2})\b').allMatches(q)) {
      final y = m.group(1)!;
      if (!e.years.contains(y)) e.years.add(y);
    }

    // Orientation
    if (RegExp(r'\b(portrait|vertical|tall)\b').hasMatch(q) && e.peopleGroup != PeopleGroupFilter.allWithPeople) {
      e.orientations.add('Portrait');
    }
    if (RegExp(r'\b(landscape|horizontal|wide)\b').hasMatch(q)) e.orientations.add('Landscape');
    if (RegExp(r'\bsquare\b').hasMatch(q)) e.orientations.add('Square');

    // GPS
    if (RegExp(r'\b(gps|location|locations|geotagged|mapped|places)\b').hasMatch(q)) e.gpsOnly = true;

    // Flags
    if (RegExp(r'\b(favorite|favorites|starred|loved)\b').hasMatch(q) && !RegExp(r'^\s*(favorite|star|like|unfavorite|unstar)\b').hasMatch(q)) {
      e.favoriteOnly = true;
    }
    if (RegExp(r'\barchived\b').hasMatch(q)) e.archivedOnly = true;
    if (RegExp(r'\b(trashed|deleted)\b').hasMatch(q)) e.trashedOnly = true;

    // Custom tags
    final knownTags = store.items.expand((m) => m.tags).toSet();
    for (final tg in knownTags) {
      if (tg.length >= 2 && RegExp('\\b${RegExp.escape(tg.toLowerCase())}\\b').hasMatch(q)) e.tags.add(tg);
    }

    // Title matches
    for (final m in store.items) {
      final t = m.title.toLowerCase();
      if (t.length >= 4 && q.contains(t)) e.matchedIds.add(m.id);
    }

    return e;
  }

  static List<GalleryMedia> _resolve(GalleryStore store, _ParsedEntities e, {bool includeTrashed = false, bool includeArchived = false}) {
    if (e.usesContext && !e.hasCriteria) {
      if (store.selectedIds.isNotEmpty) {
        return store.selectedIds.map(store.mediaById).whereType<GalleryMedia>().toList();
      }
      if (store.lastResultIds.isNotEmpty) {
        return store.lastResultIds.map(store.mediaById).whereType<GalleryMedia>().toList();
      }
    }

    var pool = store.items.where((m) {
      if (includeTrashed) return true;
      if (e.trashedOnly) return m.trashed;
      if (m.trashed) return false;
      if (includeArchived) return true;
      if (e.archivedOnly) return m.archived;
      if (m.archived) return false;
      return true;
    }).toList();

    if (e.wantsAll && !e.hasCriteria) return pool;

    if (e.peopleGroup != null) {
      pool = pool.where((m) {
        final c = m.faceCount;
        if (c == null) return false;
        switch (e.peopleGroup!) {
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
    if (e.onlyKind != null) pool = pool.where((m) => m.kind == e.onlyKind).toList();
    if (e.longVideoOnly) pool = pool.where((m) => m.isVideo && m.durationSeconds >= 60).toList();
    if (e.shortVideoOnly) pool = pool.where((m) => m.isVideo && m.durationSeconds > 0 && m.durationSeconds < 30).toList();
    if (e.personIds.isNotEmpty) pool = pool.where((m) => e.personIds.every(m.personIds.contains)).toList();
    if (e.cities.isNotEmpty) {
      pool = pool.where((m) => e.cities.any((ci) =>
          (m.place.city?.toLowerCase() == ci.toLowerCase()) ||
          (m.place.country?.toLowerCase() == ci.toLowerCase()))).toList();
    }
    if (e.deviceAlbums.isNotEmpty) {
      pool = pool.where((m) => e.deviceAlbums.any((a) => m.deviceAlbum == a || m.deviceAlbums.contains(a))).toList();
    }
    if (e.categories.isNotEmpty) pool = pool.where((m) => e.categories.contains(m.category)).toList();
    if (e.smartCategories.isNotEmpty) {
      pool = pool
          .where((m) => e.smartCategories.every((sc) => m.smartCategories.contains(sc)))
          .toList();
    }
    if (e.timesOfDay.isNotEmpty) pool = pool.where((m) => e.timesOfDay.contains(m.timeOfDay)).toList();
    if (e.seasons.isNotEmpty) pool = pool.where((m) => e.seasons.contains(m.season)).toList();
    if (e.years.isNotEmpty) pool = pool.where((m) => e.years.contains(m.date.year.toString())).toList();
    if (e.orientations.isNotEmpty) pool = pool.where((m) => e.orientations.contains(m.orientation)).toList();
    if (e.gpsOnly) pool = pool.where((m) => m.place.hasLocation).toList();
    if (e.favoriteOnly) pool = pool.where((m) => m.favorite).toList();
    if (e.tags.isNotEmpty) pool = pool.where((m) => e.tags.any((t) => m.tags.contains(t))).toList();
    if (e.matchedIds.isNotEmpty) pool = pool.where((m) => e.matchedIds.contains(m.id)).toList();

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
        text: undone != null ? 'Undid: **$undone**.' : 'Nothing to undo yet.',
      ));
      return;
    }

    // 2. Group by person / Smart Categories / Scan faces / Scan locations / Rescan device
    if (RegExp(r'\b(group|categorize|categorise|cluster|sort|organize|organise)\s+(?:all\s+|my\s+)?(?:by\s+)?(person|persons|people|faces?)\b').hasMatch(q)) {
      store.autoGroupByPerson(force: false);
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: 'Grouping your photos & videos **by person** using offline **MobileFaceNet** face embeddings…\n\nOnce grouped, you can rename **Person 1** → *Mom*, merge duplicates, or tap any person to browse by **Together With**, **Places**, or **Dates**.',
        actions: const [AgentActionChip(label: 'Open People', type: 'tab', payload: 1)],
      ));
      return;
    }
    if (RegExp(r'\b(categorize|categorise|scan\s+(?:my\s+)?(?:documents?|docs?|qr|aadha?rs?|adhars?|bills?|receipts?|categories))\b').hasMatch(q)) {
      store.analyzeSmartCategories(force: false);
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: 'Scanning your photos offline to auto-detect **QR Codes**, **UPI Payments**, **Aadhaar Cards**, **PAN Cards**, **Passports**, **Driving Licences**, **Bills & Receipts**, **Tickets**, **Documents**, **Food**, **Pets**, **Nature**, and more…\n\n*Privacy: raw OCR text & QR payloads are never saved — only category labels.*',
      ));
      return;
    }
    if (RegExp(r'\bscan\s+(faces?|people)\b').hasMatch(q)) {
      store.analyzeAllFaces(force: true);
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: 'Running on-device **ML Kit face detection** + **MobileFaceNet person clustering** to categorize Single, Two-Person, Group, Smiling, and individual People…',
        actions: const [AgentActionChip(label: 'Open People', type: 'tab', payload: 1)],
      ));
      return;
    }
    if (RegExp(r'\bscan\s+(locations?|gps|places)\b').hasMatch(q)) {
      store.resolveAllLocations(force: true);
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: 'Scanning **GPS EXIF coordinates** (`latlngAsync` + file EXIF) and resolving city names…',
        actions: const [AgentActionChip(label: 'Open Places', type: 'tab', payload: 2)],
      ));
      return;
    }
    if (RegExp(r'\b(rescan|refresh|sync|reload)\b').hasMatch(q)) {
      store.scanDeviceMedia(requestPermission: true);
      store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Rescanning device images, videos, faces, and GPS locations…'));
      return;
    }

    // 3. Restore Trash
    if (RegExp(r'\brestore\b').hasMatch(q)) {
      final count = store.items.where((m) => m.trashed).length;
      if (count == 0) {
        store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Trash is empty.'));
        return;
      }
      store.restoreAllTrash();
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: 'Restored **$count** item${count == 1 ? '' : 's'}.',
        receipt: 'Restored $count item(s)',
        canUndo: true,
      ));
      return;
    }

    // 4. Create Album
    final createAlb = RegExp(r'^(?:create|make|new)\s+(?:an?\s+|new\s+)?album\s+(?:called|named)?\s*([^"]+?)(?:\s+(?:with|and\s+add|containing)\s+(.+))?$', caseSensitive: false).firstMatch(text);
    if (createAlb != null) {
      final albName = createAlb.group(1)!.trim().replaceAll(RegExp(r'[.!?]+$'), '');
      final clause = createAlb.group(2)?.trim() ?? '';
      final targets = clause.isNotEmpty ? _resolve(store, _parse(store, clause)) : <GalleryMedia>[];
      store.createAlbum(albName, clause.isNotEmpty ? 'From "$clause"' : 'Created by DGallery Agent', targets.map((m) => m.id).toList());
      final createdId = store.albums.last.id;
      store.lastResultIds = targets.map((m) => m.id).toList();
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: 'Created album **$albName** with **${targets.length}** item${targets.length == 1 ? '' : 's'}.',
        receipt: 'Created album "$albName" (${targets.length})',
        canUndo: true,
        previewIds: targets.map((m) => m.id).toList(),
        actions: [AgentActionChip(label: 'Open $albName', type: 'album', payload: createdId)],
      ));
      return;
    }

    // 5. Add to Album
    final addAlb = RegExp(r'^(?:add|put|save)\s+(.+?)\s+(?:to|in|into)\s+(?:the\s+)?(?:album\s+)?(.+)$', caseSensitive: false).firstMatch(text);
    if (addAlb != null && !addAlb.group(1)!.toLowerCase().contains('tag')) {
      final targets = _resolve(store, _parse(store, addAlb.group(1)!));
      final targetAlbName = addAlb.group(2)!.trim().replaceAll(RegExp(r'\balbum\b', caseSensitive: false), '').trim();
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
          alb = PhotoAlbum(id: 'alb_${DateTime.now().millisecondsSinceEpoch}', name: targetAlbName, desc: 'Created by DGallery Agent', mediaIds: []);
          store.albums.add(alb);
        }
        var added = 0;
        for (final m in targets) {
          if (!alb.mediaIds.contains(m.id)) {
            alb.mediaIds.add(m.id);
            added++;
          }
        }
        store.syncOverlaysFromItems();
        store.addMessage(AgentMessage(
          id: _uid(),
          isUser: false,
          text: 'Added **$added** item${added == 1 ? '' : 's'} to **${alb.name}**.',
          receipt: 'Updated "${alb.name}" (+$added)',
          canUndo: true,
          previewIds: targets.map((m) => m.id).toList(),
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
        store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'No matching items found to ${unfav ? 'unfavorite' : 'favorite'}.'));
        return;
      }
      store.pushHistory('${unfav ? 'Unfavorite' : 'Favorite'} ${targets.length} item(s)');
      for (final m in targets) {
        m.favorite = !unfav;
      }
      store.syncOverlaysFromItems();
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: '${unfav ? 'Removed' : 'Added'} **${targets.length}** item${targets.length == 1 ? '' : 's'} ${unfav ? 'from' : 'to'} **Favorites**.',
        receipt: '${unfav ? 'Unfavorited' : 'Favorited'} ${targets.length}',
        canUndo: true,
        previewIds: targets.map((m) => m.id).toList(),
        actions: const [AgentActionChip(label: 'Open Favorites', type: 'section', payload: LibrarySection.favorites)],
      ));
      return;
    }

    // 7. Tag items
    final addTag = RegExp(r'^(?:add\s+tag\s+|tag\s+)(?:([a-z0-9_-]+)\s+to\s+(.+)|(.+?)\s+(?:with|as)\s+(?:tag\s+)?([a-z0-9_-]+)|(them|those|these|all|videos|photos)\s+([a-z0-9_-]+))$', caseSensitive: false).firstMatch(text);
    if (addTag != null) {
      final tag = (addTag.group(1) ?? addTag.group(4) ?? addTag.group(6))!.toLowerCase();
      final targetStr = (addTag.group(2) ?? addTag.group(3) ?? addTag.group(5))!;
      final targets = _resolve(store, _parse(store, targetStr));
      if (targets.isNotEmpty) {
        store.pushHistory('Add tag #$tag');
        for (final m in targets) {
          if (!m.tags.contains(tag)) m.tags.add(tag);
        }
        store.syncOverlaysFromItems();
        store.addMessage(AgentMessage(
          id: _uid(),
          isUser: false,
          text: 'Added tag **#$tag** to **${targets.length}** item${targets.length == 1 ? '' : 's'}.',
          receipt: 'Tagged #$tag (${targets.length})',
          canUndo: true,
          previewIds: targets.map((m) => m.id).toList(),
        ));
        return;
      }
    }

    // 8. Move to virtual Trash
    if (RegExp(r'^(move\s+.+\s+to\s+trash|delete|trash|remove)\b').hasMatch(q) && !q.contains('album') && !q.contains('tag')) {
      final stripped = text.replaceFirst(RegExp(r'^(move|delete|trash|remove)\s+', caseSensitive: false), '').replaceFirst(RegExp(r'\s+to\s+trash$', caseSensitive: false), '');
      final targets = _resolve(store, _parse(store, stripped));
      if (targets.isEmpty) {
        store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'No matching items found to move to Trash.'));
        return;
      }
      store.pushHistory('Move ${targets.length} to trash');
      for (final m in targets) {
        m.trashed = true;
        m.archived = false;
      }
      store.selectedIds.clear();
      store.syncOverlaysFromItems();
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: 'Moved **${targets.length}** item${targets.length == 1 ? '' : 's'} to DGallery **Trash**.',
        receipt: 'Trashed ${targets.length} item(s)',
        canUndo: true,
        previewIds: targets.map((m) => m.id).toList(),
        actions: const [AgentActionChip(label: 'View Trash', type: 'section', payload: LibrarySection.trash)],
      ));
      return;
    }

    // 9. Navigation
    if (RegExp(r'^(open|go to|switch to)\s+(the\s+)?(people|faces)\b').hasMatch(q)) {
      store.setTab(1);
      store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Opened **People**.'));
      return;
    }
    if (RegExp(r'\b(open studio|open templates?|edit video|edit photo|make a reel|video editor|photo editor|clone\s+video|style\s+clone|auto[\s-]*edit|edit\s+like|ai\s+editor)\b').hasMatch(q)) {
      store.setTab(2);
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: 'Opened **Studio** — tap **AI Style Clone** to copy any reference video\'s cuts, color, effects, transitions & audio onto your raw photos and videos!',
      ));
      return;
    }
    if (RegExp(r'^(open|go to|switch to)\s+(the\s+)?(places|map)\b').hasMatch(q)) {
      store.setTab(3);
      store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Opened **Places & Map**.'));
      return;
    }
    if (RegExp(r'^(open|go to|switch to)\s+(the\s+)?albums?\b').hasMatch(q)) {
      store.setTab(4);
      store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Opened **Albums**.'));
      return;
    }
    if (RegExp(r'^(clear|reset)\s+filters?\b').hasMatch(q)) {
      store.clearFilters();
      store.setTab(0);
      store.addMessage(AgentMessage(id: _uid(), isUser: false, text: 'Cleared filters.'));
      return;
    }

    // 10. Q&A / Analytics
    final active = store.activeItems;
    final imgCount = active.where((m) => !m.isVideo).length;
    final vidItems = active.where((m) => m.isVideo).toList();
    final totalVidSec = vidItems.fold<int>(0, (acc, v) => acc + v.durationSeconds);

    if (RegExp(r'\b(summarize|summary|overview|stats|insights)\b').hasMatch(q)) {
      final solo = store.itemsForPeopleGroup(PeopleGroupFilter.single).length;
      final duo = store.itemsForPeopleGroup(PeopleGroupFilter.twoPeople).length;
      final grp = store.itemsForPeopleGroup(PeopleGroupFilter.group).length;
      final smile = store.itemsForPeopleGroup(PeopleGroupFilter.smiling).length;
      final gpsCount = active.where((m) => m.place.hasLocation).length;
      final cities = store.citySummaries.take(4).map((c) => '${c.city} (${c.count})').join(', ');
      final topSmart = store.smartCategorySummaries
          .take(5)
          .map((s) => '${s.meta.shortLabel} (${s.count})')
          .join(', ');
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: '**Device Library Summary**\n'
            '• **${active.length}** total (**$imgCount** photos, **${vidItems.length}** videos · ${GalleryStore.formatTotalDuration(totalVidSec)})\n'
            '• **People**: $solo Single · $duo Two-Person · $grp Group · $smile Smiling\n'
            '• **Smart Categories**: ${topSmart.isNotEmpty ? topSmart : 'Not scanned yet'}\n'
            '• **Locations**: $gpsCount GPS-tagged${cities.isNotEmpty ? ' ($cities)' : ''}\n'
            '• **Custom albums**: ${store.albums.length} · **People**: ${store.visiblePeople.length}',
        actions: const [
          AgentActionChip(label: 'Categorize photos', type: 'prompt', payload: 'Categorize my photos'),
          AgentActionChip(label: 'Single photos', type: 'prompt', payload: 'Show single photos'),
        ],
      ));
      return;
    }

    if (RegExp(r'\b(total.*duration|how long.*videos?)\b').hasMatch(q)) {
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: 'You have **${vidItems.length}** video${vidItems.length == 1 ? '' : 's'} totaling **${GalleryStore.formatTotalDuration(totalVidSec)}**.',
        previewIds: vidItems.take(6).map((v) => v.id).toList(),
      ));
      return;
    }

    if (q.startsWith('how many')) {
      final ents = _parse(store, q);
      final matches = ents.hasCriteria ? _resolve(store, ents) : active;
      final ids = matches.map((m) => m.id).toList();
      store.lastResultIds = ids;
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: 'Found **${matches.length}** matching item${matches.length == 1 ? '' : 's'}.',
        previewIds: ids,
        actions: ids.isNotEmpty ? [AgentActionChip(label: 'Show in gallery', type: 'filter_ids', payload: ids)] : const [],
      ));
      return;
    }

    // 11. Local AI / LLM Manager command
    if (RegExp(r'\b(local\s*(ai|llm)|offline\s*(ai|llm)|download\s*(ai|llm|model)|manage\s*models?|open\s*models?|hugging\s*face|gguf)\b').hasMatch(q)) {
      final llm = store.llm;
      final status = llm.isLoaded && llm.activeModelName != null
          ? 'Active offline model: **${llm.activeModelName}** (100% on-device, zero API key).'
          : 'No offline LLM loaded yet. Download a free HuggingFace GGUF model (**SmolLM2 360M**, **Qwen2.5 0.5B**, **Llama 3.2 1B**, or **Qwen2.5 1.5B**) — runs fully offline inside DGallery!';
      store.addMessage(AgentMessage(
        id: _uid(),
        isUser: false,
        text: status,
        actions: const [AgentActionChip(label: 'Manage Local LLMs', type: 'models', payload: null)],
      ));
      return;
    }

    // 12. Natural Search / Filter
    final ents = _parse(store, q);
    if (ents.hasCriteria || RegExp(r'^(show|find|filter|display|search|get)\b').hasMatch(q)) {
      final matches = _resolve(store, ents);
      if (matches.isNotEmpty) {
        final ids = matches.map((m) => m.id).toList();
        store.lastResultIds = ids;
        store.applyFilter(ActiveFilter(mediaIds: ids, label: text.length > 22 ? '${text.substring(0, 22)}…' : text));
        store.addMessage(AgentMessage(
          id: _uid(),
          isUser: false,
          text: 'Showing **${matches.length}** matching item${matches.length == 1 ? '' : 's'}. Follow up with *"favorite them"*, *"tag them trip"*, or *"create album … with them"*.',
          previewIds: ids,
        ));
      } else {
        store.addMessage(AgentMessage(
          id: _uid(),
          isUser: false,
          text: ents.peopleGroup != null && store.isAnalyzingFaces
              ? 'Still scanning faces (${store.faceDone}/${store.faceTotal}) — try again in a few seconds!'
              : 'No items matched **"$text"**. Try *"Scan faces"*, *"Scan locations"*, *"Show single photos"*, *"Show group photos"*, or *"Show videos"*.',
        ));
      }
      return;
    }

    // 13. Hybrid Free On-Device LLM Fallback (streaming!)
    if (store.llm.isLoaded || store.llm.activeModelPath != null) {
      final replyId = _uid();
      final modelLabel = store.llm.activeModelName ?? 'Local LLM';
      store.addMessage(AgentMessage(
        id: replyId,
        isUser: false,
        text: 'Thinking locally with **$modelLabel**…',
      ));
      final ctx = _buildGalleryContext(store);
      unawaited(() async {
        final finalText = await store.llm.generateReply(
          text,
          galleryContext: ctx,
          onToken: (partial) => store.updateMessageText(replyId, partial),
        );
        if (finalText == null || finalText.isEmpty) {
          store.updateMessageText(
            replyId,
            'Could not generate a local response right now. Check your offline model in **Manage Local LLMs**.',
            actions: const [AgentActionChip(label: 'Manage Local LLMs', type: 'models', payload: null)],
          );
        }
      }());
      return;
    }

    store.addMessage(AgentMessage(
      id: _uid(),
      isUser: false,
      text: 'Try asking:\n'
          '• **"Show single photos"** / **"Show two person photos"** / **"Show group photos"**\n'
          '• **"Show smiling photos"** / **"Scan faces"**\n'
          '• **"Show GPS photos"** / **"Scan locations"**\n'
          '• **"Summarize my gallery"**\n\n'
          'Want free **offline chat, reel ideas & AI captions**? Download a zero-API **HuggingFace GGUF model** to run right inside DGallery:',
      actions: const [AgentActionChip(label: 'Download Free Local LLM', type: 'models', payload: null)],
    ));
  }

  static String _buildGalleryContext(GalleryStore store) {
    final active = store.activeItems;
    final photos = active.where((m) => !m.isVideo).length;
    final videos = active.where((m) => m.isVideo).toList();
    final vidDur = GalleryStore.formatTotalDuration(videos.fold<int>(0, (a, v) => a + v.durationSeconds));
    final solo = store.itemsForPeopleGroup(PeopleGroupFilter.single).length;
    final duo = store.itemsForPeopleGroup(PeopleGroupFilter.twoPeople).length;
    final grp = store.itemsForPeopleGroup(PeopleGroupFilter.group).length;
    final smiling = store.itemsForPeopleGroup(PeopleGroupFilter.smiling).length;
    final cities = store.citySummaries.take(5).map((c) => '${c.city} (${c.count})').join(', ');
    final folders = store.deviceAlbums.take(5).map((f) => '${f.name} (${f.count})').join(', ');
    final albums = store.albums.map((a) => '${a.name} (${a.mediaIds.length})').join(', ');
    return 'Total: ${active.length} items ($photos photos, ${videos.length} videos totaling $vidDur).\n'
        'People detected: $solo single, $duo two-person, $grp group, $smiling smiling.\n'
        'Top cities: ${cities.isEmpty ? 'none yet' : cities}.\n'
        'Device folders: ${folders.isEmpty ? 'none' : folders}.\n'
        'Custom albums: ${albums.isEmpty ? 'none' : albums}.';
  }
}
