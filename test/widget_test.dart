import 'package:dgallery/main.dart';
import 'package:dgallery/models/gallery_models.dart';
import 'package:dgallery/services/ai_agent_service.dart';
import 'package:dgallery/services/gallery_store.dart';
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
    expect(find.text('Places'), findsOneWidget);
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('Albums'), findsOneWidget);
    expect(find.text('Ask Agent'), findsOneWidget);
  });

  test('AiAgentService filters real images/videos, edits, and undoes cleanly', () async {
    final store = GalleryStore();
    await store.init(autoScan: false);
    store.items = [
      GalleryMedia(
        id: 'm1',
        title: 'IMG 1001',
        kind: MediaKind.image,
        aspectRatio: 0.75,
        date: DateTime(2026, 12, 1, 17, 30),
        timeOfDay: 'Golden Hour',
        season: 'Winter',
        orientation: 'Portrait',
        deviceAlbum: 'Camera',
        deviceAlbums: const ['Camera'],
        place: MediaPlace(hasLocation: true, label: '19.076°, 72.878°', lat: 19.076, lng: 72.878),
        category: 'Camera',
        width: 1080,
        height: 1440,
      ),
      GalleryMedia(
        id: 'v1',
        title: 'VID 2026',
        kind: MediaKind.video,
        durationSeconds: 95,
        aspectRatio: 1.77,
        date: DateTime(2026, 12, 2, 21, 10),
        timeOfDay: 'Night',
        season: 'Winter',
        orientation: 'Landscape',
        deviceAlbum: 'Camera',
        deviceAlbums: const ['Camera'],
        place: MediaPlace(hasLocation: false, label: 'Camera'),
        category: 'Video',
        width: 1920,
        height: 1080,
      ),
      GalleryMedia(
        id: 's1',
        title: 'Screenshot 123',
        kind: MediaKind.image,
        aspectRatio: 0.5,
        date: DateTime(2026, 12, 3, 10, 5),
        timeOfDay: 'Morning',
        season: 'Winter',
        orientation: 'Portrait',
        deviceAlbum: 'Screenshots',
        deviceAlbums: const ['Screenshots'],
        place: MediaPlace(hasLocation: false, label: 'Screenshots'),
        category: 'Screenshot',
        width: 1080,
        height: 2160,
      ),
    ];

    AiAgentService.execute(store, 'Summarize my gallery');
    expect(store.messages.last.text, contains('2** photos'));
    expect(store.messages.last.text, contains('1** videos'));

    AiAgentService.execute(store, 'Show videos');
    expect(store.filter.mediaIds, ['v1']);

    AiAgentService.execute(store, 'Favorite them');
    expect(store.mediaById('v1')?.favorite, isTrue);

    AiAgentService.execute(store, 'Create album Clips with videos');
    expect(store.albums.any((a) => a.name == 'Clips' && a.mediaIds.contains('v1')), isTrue);

    AiAgentService.execute(store, 'Move screenshots to trash');
    expect(store.mediaById('s1')?.trashed, isTrue);

    AiAgentService.execute(store, 'Undo');
    expect(store.mediaById('s1')?.trashed, isFalse);

    AiAgentService.execute(store, 'Show GPS photos');
    expect(store.filter.mediaIds, ['m1']);
  });
}
