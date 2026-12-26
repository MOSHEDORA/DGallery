import 'package:dgallery/main.dart';
import 'package:dgallery/models/gallery_models.dart';
import 'package:dgallery/models/studio_models.dart';
import 'package:dgallery/services/ai_agent_service.dart';
import 'package:dgallery/services/ai_style_clone_service.dart';
import 'package:dgallery/services/gallery_store.dart';
import 'package:dgallery/services/local_llm_service.dart';
import 'package:dgallery/services/people_subcategorizer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('DGalleryApp renders cleanly with zero dummy data', (tester) async {
    final store = GalleryStore();
    await store.init(autoScan: false);
    expect(store.items, isEmpty);
    expect(store.people, isEmpty);
    expect(store.albums, isEmpty);

    await tester.pumpWidget(DGalleryApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('DGallery'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('People'), findsOneWidget);
    expect(find.text('Studio'), findsOneWidget);
    expect(find.text('Places'), findsOneWidget);
    expect(find.text('Albums'), findsOneWidget);
    expect(find.text('Ask Agent'), findsOneWidget);
  });

  test('Auto face groups (Single / Two-Person / Group / Smiling) & cities work', () async {
    final store = GalleryStore();
    await store.init(autoScan: false);
    store.items = [
      GalleryMedia(
        id: 'solo',
        title: 'Solo Portrait',
        kind: MediaKind.image,
        aspectRatio: 0.75,
        date: DateTime(2026, 12, 1, 17, 30),
        timeOfDay: 'Golden Hour',
        season: 'Winter',
        orientation: 'Portrait',
        deviceAlbum: 'Camera',
        deviceAlbums: const ['Camera'],
        place: MediaPlace(hasLocation: true, label: 'Hyderabad, India', city: 'Hyderabad', country: 'India', lat: 17.385, lng: 78.487),
        category: 'Camera',
        width: 1080,
        height: 1440,
        faceCount: 1,
        hasSmilingFace: true,
      ),
      GalleryMedia(
        id: 'duo',
        title: 'Two Friends',
        kind: MediaKind.image,
        aspectRatio: 1.33,
        date: DateTime(2026, 12, 2, 12, 0),
        timeOfDay: 'Midday',
        season: 'Winter',
        orientation: 'Landscape',
        deviceAlbum: 'Camera',
        deviceAlbums: const ['Camera'],
        place: MediaPlace(hasLocation: true, label: 'Hyderabad, India', city: 'Hyderabad', country: 'India', lat: 17.385, lng: 78.487),
        category: 'Camera',
        width: 1440,
        height: 1080,
        faceCount: 2,
        hasSmilingFace: false,
      ),
      GalleryMedia(
        id: 'grp',
        title: 'Family Group',
        kind: MediaKind.image,
        aspectRatio: 1.5,
        date: DateTime(2026, 12, 3, 20, 0),
        timeOfDay: 'Night',
        season: 'Winter',
        orientation: 'Landscape',
        deviceAlbum: 'Camera',
        deviceAlbums: const ['Camera'],
        place: MediaPlace(hasLocation: true, label: 'Mumbai, India', city: 'Mumbai', country: 'India', lat: 19.076, lng: 72.878),
        category: 'Camera',
        width: 1920,
        height: 1280,
        faceCount: 4,
        hasSmilingFace: true,
      ),
      GalleryMedia(
        id: 'none',
        title: 'Sunset Sky',
        kind: MediaKind.image,
        aspectRatio: 1.33,
        date: DateTime(2026, 12, 4, 18, 0),
        timeOfDay: 'Golden Hour',
        season: 'Winter',
        orientation: 'Landscape',
        deviceAlbum: 'Camera',
        deviceAlbums: const ['Camera'],
        place: MediaPlace(hasLocation: false, label: 'Camera'),
        category: 'Camera',
        width: 1600,
        height: 1200,
        faceCount: 0,
      ),
    ];

    expect(store.itemsForPeopleGroup(PeopleGroupFilter.single).map((m) => m.id), ['solo']);
    expect(store.itemsForPeopleGroup(PeopleGroupFilter.twoPeople).map((m) => m.id), ['duo']);
    expect(store.itemsForPeopleGroup(PeopleGroupFilter.group).map((m) => m.id), ['grp']);
    expect(store.itemsForPeopleGroup(PeopleGroupFilter.smiling).map((m) => m.id), ['solo', 'grp']);
    expect(store.itemsForPeopleGroup(PeopleGroupFilter.noPeople).map((m) => m.id), ['none']);
    expect(store.citySummaries.map((c) => c.city), ['Hyderabad', 'Mumbai']);

    AiAgentService.execute(store, 'Show single photos');
    expect(store.filter.mediaIds, ['solo']);

    AiAgentService.execute(store, 'Show two person photos');
    expect(store.filter.mediaIds, ['duo']);

    AiAgentService.execute(store, 'Show group photos');
    expect(store.filter.mediaIds, ['grp']);

    AiAgentService.execute(store, 'Show photos from Hyderabad');
    expect(store.filter.mediaIds?.length, 2);

    AiAgentService.execute(store, 'Summarize my gallery');
    expect(store.messages.last.text, contains('1 Single'));
    expect(store.messages.last.text, contains('1 Two-Person'));
    expect(store.messages.last.text, contains('1 Group'));
    expect(store.messages.last.text, contains('Hyderabad (2)'));

    AiAgentService.execute(store, 'Open local AI models');
    expect(store.messages.last.actions.any((a) => a.type == 'models'), isTrue);
  });

  test('v2.0 Studio templates, blended filters, export sizes & free LLM catalog', () {
    expect(StudioTemplate.templates.length, 12);
    expect(StudioFilterPreset.presets.length, 18);
    expect(StudioEffect.effects.length, 12);
    expect(StudioTransition.transitions.length, 12);
    expect(FreeLlmModelSpec.catalog.length, 4);

    final vivid = StudioFilterPreset.byId('vivid');
    final zero = vivid.blendedMatrix(0.0);
    final half = vivid.blendedMatrix(0.5);
    expect(zero[0], 1.0);
    expect(half[0], closeTo(1.125, 0.001));

    final portrait = StudioAspect.byId('9_16');
    expect(portrait.dimensionsFor(ExportQuality.hd720), (720, 1280));
    expect(portrait.dimensionsFor(ExportQuality.fhd1080), (1080, 1920));
    final landscape = StudioAspect.byId('16_9');
    expect(landscape.dimensionsFor(ExportQuality.sd480), (852, 480));
  });

  test('Legacy v1 face cache is invalidated on upgrade & manual override works', () async {
    SharedPreferences.setMockInitialValues({
      'dgallery_device_overlays_v2': '{"people":[],"albums":[],"overlays":{"p1":{"faceScanned":true,"faceCount":0}}}',
    });
    final store = GalleryStore();
    await store.init(autoScan: false);
    store.items = [
      GalleryMedia(
        id: 'p1',
        title: 'Portrait',
        kind: MediaKind.image,
        aspectRatio: 0.75,
        date: DateTime(2026, 12, 5),
        timeOfDay: 'Morning',
        season: 'Winter',
        orientation: 'Portrait',
        deviceAlbum: 'Camera',
        place: MediaPlace(hasLocation: false, label: 'Camera'),
        category: 'Camera',
        width: 1080,
        height: 1440,
      ),
    ];
    // Re-init applies invalidated overlay cleanly (faceCount remains null -> queued for rescan)
    await store.init(autoScan: false);
    expect(store.mediaById('p1')?.faceCount, isNull);

    // Manual override updates group classification immediately
    store.setManualFaceCount('p1', 2);
    expect(store.itemsForPeopleGroup(PeopleGroupFilter.twoPeople).map((m) => m.id), ['p1']);
    store.setManualFaceCount('p1', 1);
    expect(store.itemsForPeopleGroup(PeopleGroupFilter.single).map((m) => m.id), ['p1']);
  });

  test('PeopleSubcategorizer groups photos & videos by Face, Place, and Date', () async {
    final store = GalleryStore();
    await store.init(autoScan: false);
    final rahul = store.createPerson('Rahul');
    final priya = store.createPerson('Priya');

    final p1 = GalleryMedia(
      id: 'd1',
      title: 'Couple Selfie',
      kind: MediaKind.image,
      aspectRatio: 0.75,
      date: DateTime(2026, 12, 10, 17, 30),
      timeOfDay: 'Golden Hour',
      season: 'Winter',
      orientation: 'Portrait',
      deviceAlbum: 'Camera',
      place: MediaPlace(hasLocation: true, label: 'Goa, India', city: 'Goa', country: 'India', lat: 15.3, lng: 74.1),
      personIds: [rahul.id, priya.id],
      category: 'Camera',
      width: 1080,
      height: 1440,
      faceCount: 2,
      hasSmilingFace: true,
      detectedFaces: const [
        DetectedFaceBox(x: 0.1, y: 0.2, w: 0.3, h: 0.25, smiling: true),
        DetectedFaceBox(x: 0.5, y: 0.2, w: 0.28, h: 0.24, smiling: true),
      ],
    );
    final v1 = GalleryMedia(
      id: 'v1',
      title: 'Duo Dance Clip',
      kind: MediaKind.video,
      durationSeconds: 12,
      aspectRatio: 0.56,
      date: DateTime(2026, 12, 11, 21, 0),
      timeOfDay: 'Night',
      season: 'Winter',
      orientation: 'Portrait',
      deviceAlbum: 'Snapchat',
      place: MediaPlace(hasLocation: false, label: 'Snapchat'),
      category: 'Video',
      width: 1080,
      height: 1920,
      faceCount: 2,
      hasSmilingFace: true,
      detectedFaces: const [
        DetectedFaceBox(x: 0.2, y: 0.2, w: 0.15, h: 0.12, smiling: true),
        DetectedFaceBox(x: 0.55, y: 0.2, w: 0.14, h: 0.11, smiling: false),
      ],
    );
    store.items = [p1, v1];

    // Videos are included inside Two-Person people group!
    final twoItems = store.itemsForPeopleGroup(PeopleGroupFilter.twoPeople);
    expect(twoItems.map((m) => m.id).toSet(), {'d1', 'v1'});
    expect(v1.peopleGroupLabel, 'Two-Person Video');
    expect(PeopleSubcategorizer.countLabel(twoItems), '1 photo · 1 video');

    // Face sub-groups (Pairs, Both Smiling / One Smiling, Close-up / Portrait, Untagged)
    final fg = PeopleSubcategorizer.byFace(twoItems, PeopleGroupFilter.twoPeople, store.people);
    expect(fg.namedOrPairs.map((b) => b.label), ['Priya + Rahul']);
    expect(fg.expressions.map((b) => b.label), ['Both Smiling', 'One Smiling']);
    expect(fg.framing.map((b) => b.label), ['Close-up / Selfie', 'Portrait Shot']);
    expect(fg.untagged.map((m) => m.id), ['v1']);

    // Place sub-groups (GPS vs Folder)
    final pg = PeopleSubcategorizer.byPlace(twoItems);
    expect(pg.gpsPlaces.map((b) => b.label), ['Goa']);
    expect(pg.folders.map((b) => b.label), ['Snapchat']);

    // Date sub-groups
    final months = PeopleSubcategorizer.byDate(twoItems, DateBucketMode.month);
    expect(months.map((b) => b.label), ['December 2026']);
    final tod = PeopleSubcategorizer.byDate(twoItems, DateBucketMode.timeOfDay);
    expect(tod.map((b) => b.label), ['Golden Hour', 'Night']);
  });

  test('BackgroundScanService persists low-battery settings & store reloads background progress', () async {
    final store = GalleryStore();
    await store.init(autoScan: false);
    store.items = [
      GalleryMedia(
        id: 'bg1',
        title: 'Sunset Walk',
        kind: MediaKind.image,
        aspectRatio: 0.75,
        date: DateTime(2026, 12, 20),
        timeOfDay: 'Golden Hour',
        season: 'Winter',
        orientation: 'Portrait',
        deviceAlbum: 'Camera',
        place: MediaPlace(hasLocation: false, label: 'Camera'),
        category: 'Camera',
        width: 1080,
        height: 1440,
      ),
    ];

    await store.bgScan.updateSettings(
      enabled: true,
      onlyWhileCharging: true,
      onlyWhenIdle: true,
      intervalHours: 12,
      batchSize: 25,
    );
    expect(store.bgScan.formattedStatus, 'Background: Every 12h · 25/run · Charging only · Idle only');

    // Simulate the headless WorkManager worker saving a scanned photo into SharedPreferences
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      GalleryStore.storageKey,
      '{"faceEngineVersion":${GalleryStore.faceEngineVersion},"people":[],"albums":[],"overlays":{"bg1":{"faceScanned":true,"faceCount":2,"hasSmilingFace":true,"locationChecked":true,"city":"Bengaluru","country":"India","lat":12.97,"lng":77.59}}}',
    );
    await store.reloadBackgroundProgress();
    expect(store.mediaById('bg1')?.faceCount, 2);
    expect(store.mediaById('bg1')?.place.city, 'Bengaluru');
    expect(store.itemsForPeopleGroup(PeopleGroupFilter.twoPeople).map((m) => m.id), ['bg1']);
  });

  test('AiStyleCloneService parses FFmpeg cuts, classifies Style DNA & auto-edits timeline', () async {
    // 1. Parse FFmpeg showinfo pts_time scene cuts (deduplicates too-close bursts)
    const sampleLog = '''
[Parsed_showinfo_1 @ 0x0] n:0 pts:15000 pts_time:1.25 duration:300
[Parsed_showinfo_1 @ 0x0] n:1 pts:16000 pts_time:1.35 duration:300
[Parsed_showinfo_1 @ 0x0] n:2 pts:30000 pts_time:2.60 duration:300
[Parsed_showinfo_1 @ 0x0] n:3 pts:45000 pts_time:4.10 duration:300
''';
    expect(AiStyleCloneService.parseSceneCutTimestamps(sampleLog), [1.25, 2.60, 4.10]);

    // 2. Monochrome + letterbox -> noir + cinema_bars + fadeblack
    final noirStyle = AiStyleCloneService.classifyStyleFromMetrics(
      metrics: const VisualFrameMetrics(
        brightness: -0.1,
        contrast: 1.28,
        saturation: 0.03,
        warmth: 0.0,
        vignetteStrength: 0.3,
        hasLetterbox: true,
        isMonochrome: true,
      ),
      segmentDurations: const [3.2, 3.0],
    );
    expect(noirStyle.filterId, 'noir');
    expect(noirStyle.effectId, 'cinema_bars');
    expect(noirStyle.transitionId, 'fadeblack');
    expect(noirStyle.pacingLabel, 'Slow Cinematic');

    // 3. Natural language prompt planner
    final cyber = AiStyleCloneService.planPromptStyleRuleBased('Fast cyberpunk neon glitch reel');
    expect(cyber.filterId, 'cyber');
    expect(cyber.effectId, 'glitch');
    expect(cyber.aspectId, '9_16');
    expect(cyber.pacingLabel, 'Fast Beat Cut');

    // 4. Smart auto-edit builds timeline matching reference cut durations & hero hook order
    final rawA = GalleryMedia(
      id: 'raw_a',
      title: 'Landscape Clip',
      kind: MediaKind.video,
      durationSeconds: 10,
      aspectRatio: 1.77,
      date: DateTime(2026, 12, 1),
      timeOfDay: 'Midday',
      season: 'Winter',
      orientation: 'Landscape',
      deviceAlbum: 'Camera',
      place: MediaPlace(hasLocation: false, label: 'Camera'),
      category: 'Video',
      width: 1920,
      height: 1080,
    );
    final rawB = GalleryMedia(
      id: 'raw_b',
      title: 'Hero Smile',
      kind: MediaKind.image,
      aspectRatio: 0.75,
      date: DateTime(2026, 12, 2),
      timeOfDay: 'Golden Hour',
      season: 'Winter',
      orientation: 'Portrait',
      deviceAlbum: 'Camera',
      place: MediaPlace(hasLocation: true, label: 'Jaipur, India', city: 'Jaipur', country: 'India', lat: 26.9, lng: 75.8),
      category: 'Camera',
      width: 1080,
      height: 1440,
      favorite: true,
      faceCount: 1,
      hasSmilingFace: true,
    );
    final edited = await AiStyleCloneService.buildEditedProject(
      rawMedia: [rawA, rawB],
      style: cyber,
      smartOrder: true,
      autoCaptions: true,
    );
    // Favorite smiling portrait becomes opening hook!
    expect(edited.clips.first.media.id, 'raw_b');
    expect(edited.clips.first.transitionId, 'cut');
    expect(edited.clips[1].transitionId, cyber.transitionId);
    expect(edited.captions, isNotEmpty);
    expect(edited.captions.first.text, contains('Jaipur'));
  });
}
