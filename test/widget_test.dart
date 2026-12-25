import 'package:flutter_test/flutter_test.dart';
import 'package:dgallery/main.dart';
import 'package:dgallery/services/ai_agent_service.dart';
import 'package:dgallery/services/gallery_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('DGalleryApp renders 5-tab mobile gallery shell', (tester) async {
    final store = GalleryStore();
    await store.init();

    await tester.pumpWidget(DGalleryApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('DGallery'), findsOneWidget);
    expect(find.text('Photos'), findsOneWidget);
    expect(find.text('People'), findsOneWidget);
    expect(find.text('Places'), findsOneWidget);
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('Albums'), findsOneWidget);
    expect(find.text('Ask Agent'), findsOneWidget);
  });

  test('AiAgentService answers, filters, edits, and undoes cleanly', () async {
    final store = GalleryStore();
    await store.init();
    expect(store.photos.length, 12);
    expect(store.people.length, 4);

    AiAgentService.execute(store, 'Summarize my gallery');
    expect(store.messages.last.text, contains('12'));

    AiAgentService.execute(store, 'Show Maya and Arjun together');
    expect(store.filter.photoIds?.length, 2);

    AiAgentService.execute(store, 'Rename Unknown Person 1 to Kenji');
    expect(store.personById('p_unknown1')?.name, 'Kenji');
    expect(store.personById('p_unknown1')?.unnamed, isFalse);

    AiAgentService.execute(store, 'Create album Summer Vibes with beach & mountain');
    expect(store.albums.any((a) => a.name == 'Summer Vibes'), isTrue);

    AiAgentService.execute(store, 'Tag them vacation');
    expect(store.photoById('ph_3')?.tags, contains('vacation'));

    AiAgentService.execute(store, 'Move receipts to trash');
    expect(store.photoById('ph_12')?.trashed, isTrue);

    AiAgentService.execute(store, 'Undo');
    expect(store.photoById('ph_12')?.trashed, isFalse);
  });
}
