import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dima_lost_property/main.dart';
import 'package:dima_lost_property/providers/case_state.dart';
import 'package:dima_lost_property/repositories/cases_api.dart';
import 'package:dima_lost_property/repositories/local_preferences.dart';
import 'package:dima_lost_property/repositories/photos.dart';
import 'package:dima_lost_property/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';

class MemoryPreferences extends LocalPreferences {
  String category = '';

  @override
  Future<String> readInventoryCategory() async => category;

  @override
  Future<void> saveInventoryCategory(String category) async =>
      this.category = category;
}

class PhotoPass extends PhotoRepository {
  PhotoPass({this.galleryPhoto}) : super(ImagePicker());

  final Uint8List? galleryPhoto;

  final requests = <ImageSource>[];

  @override
  Future<Uint8List?> choose(ImageSource source) async {
    requests.add(source);
    if (source == ImageSource.camera) {
      throw const FormatException(
        'Photo access is unavailable. Check your device permissions or choose another source.',
      );
    }
    return galleryPhoto;
  }
}

const report = {
  'id': 'case-001',
  'category': 'bag',
  'description': 'Green backpack',
  'journey_id': 'demo-01',
  'occurred_at': '2026-01-03T14:00:00Z',
  'status': 'ready_for_return',
  'collection_instructions': 'Collect at Milano Centrale.',
};

Future<void> mount(
  WidgetTester tester,
  String role, {
  Future<http.Response> Function(http.Request)? journeys,
  PhotoRepository? photos,
  LocalPreferences? preferences,
  bool Function()? collectionsOffline,
  String Function()? currentReportStatus,
}) async {
  final api = CasesApi(
    MockClient((request) async {
      final Object body;
      switch (request.url.path) {
        case '/auth/login':
          body = {
            'token': 'token-$role',
            'user': {'email': '$role@example.test', 'role': role},
          };
        case '/auth/logout':
          return http.Response('', 204);
        case '/journeys':
          if (journeys != null) return journeys(request);
          body = [
            {
              'id': 'demo-01',
              'name': 'Milano Centrale to Como',
              'stations': ['Milano Centrale', 'Como'],
            },
            {
              'id': 'trenord-s3',
              'name': 'S3 · Saronno to Milano',
              'stations': ['Saronno', 'Milano Cadorna'],
            },
          ];
        case '/transit/source':
          body = {
            'status': 'expired',
            'service_end': '2026-12-12',
            'journey_ids': ['trenord-s3'],
          };
        case '/storage-locations':
          body = ['Milano Centrale office'];
        case '/reports':
          if (collectionsOffline?.call() == true) {
            return http.Response('{"detail":"Connection lost"}', 503);
          }
          final q = request.url.queryParameters['q'] ?? '';
          final status = request.url.queryParameters['status'] ?? '';
          final matchesQuery =
              q.isEmpty ||
              report['description']!.toLowerCase().contains(q.toLowerCase());
          final currentStatus = currentReportStatus?.call() ?? report['status'];
          final matchesStatus = status.isEmpty || currentStatus == status;
          body = matchesQuery && matchesStatus
              ? [
                  {...report, 'status': currentStatus},
                ]
              : [];
        case '/reports/case-001':
          body = {
            ...report,
            'status': currentReportStatus?.call() ?? report['status'],
            'timeline': [
              {'event': 'reported', 'occurred_at': '2026-01-03T14:10:00Z'},
              {'event': 'ready', 'occurred_at': '2026-01-03T15:00:00Z'},
            ],
          };
        case '/items':
          if (collectionsOffline?.call() == true) {
            return http.Response('{"detail":"Connection lost"}', 503);
          }
          body = [
            {
              'id': 'item-001',
              'category': 'bag',
              'description': 'Recovered green backpack',
              'journey_id': 'demo-01',
              'found_at': '2026-01-03T14:20:00Z',
              'storage_location': 'Milano Centrale office',
              'status': 'stored',
            },
          ];
        case '/items/item-001':
          body = {
            'id': 'item-001',
            'category': 'bag',
            'description': 'Recovered green backpack',
            'journey_id': 'demo-01',
            'found_at': '2026-01-03T14:20:00Z',
            'storage_location': 'Milano Centrale office',
            'status': 'stored',
          };
        case '/items/item-001/photo':
          return http.Response.bytes(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jA1sAAAAASUVORK5CYII=',
            ),
            200,
          );
        case '/reports/case-001/matches':
          body = [];
        default:
          return http.Response('{"detail":"Unexpected request"}', 404);
      }
      return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
    }),
    Uri.parse('https://test.invalid'),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiProvider.overrideWithValue(api),
        preferencesRepositoryProvider.overrideWithValue(
          preferences ?? MemoryPreferences(),
        ),
        if (photos != null) photoRepositoryProvider.overrideWithValue(photos),
      ],
      child: const LostPropertyApp(),
    ),
  );
  await tester.enterText(find.byKey(const Key('email')), '$role@example.test');
  await tester.enterText(find.byKey(const Key('password')), 'fixture');
  await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
  await tester.pump();
}

void main() {
  testWidgets(
    'a passenger can copy their case reference and pickup instructions',
    (tester) async {
      final copied = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add(call.arguments['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await mount(tester, 'passenger');
      await tester.pumpAndSettle();
      await tester.tap(find.text('My cases'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Green backpack'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Copy case reference'));
      await tester.pumpAndSettle();
      expect(find.text('Case reference copied'), findsOneWidget);

      final pickup = find.text('Copy collection instructions');
      await tester.ensureVisible(pickup);
      await tester.tap(pickup);
      await tester.pumpAndSettle();
      expect(copied, ['case-001', 'Collect at Milano Centrale.']);
    },
  );

  testWidgets('case tab loads on first visit and refreshes on return', (
    tester,
  ) async {
    var status = 'ready_for_return';
    var requests = 0;
    await mount(
      tester,
      'passenger',
      currentReportStatus: () {
        requests++;
        return status;
      },
    );
    await tester.pumpAndSettle();
    expect(requests, 0);

    final rail = find.byType(NavigationRail);
    final cases = find.descendant(of: rail, matching: find.text('My cases'));
    await tester.tap(cases);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Green backpack'));
    await tester.pumpAndSettle();
    final badges = find.byType(StatusBadge);
    expect(
      find.descendant(of: badges, matching: find.text('Ready for collection')),
      findsNWidgets(2),
    );

    await tester.tap(
      find.descendant(of: rail, matching: find.text('Report loss')),
    );
    await tester.pumpAndSettle();
    status = 'closed';
    await tester.tap(cases);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: badges, matching: find.text('Closed')),
      findsNWidgets(2),
    );
    expect(find.text('Green backpack'), findsNWidgets(2));
  });

  testWidgets(
    'failed list refreshes retain rows, display a retry and recover',
    (tester) async {
      var offline = false;
      await mount(tester, 'operator', collectionsOffline: () => offline);
      await tester.pumpAndSettle();

      for (final (tab, item) in [
        ('Cases', 'Green backpack'),
        ('Inventory', 'Recovered green backpack'),
      ]) {
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationRail),
            matching: find.text(tab),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(item), findsOneWidget);

        offline = true;
        unawaited(
          tester
              .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
              .show(),
        );
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.text('Connection lost'), findsOneWidget);
        expect(find.text(item), findsOneWidget);

        offline = false;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(find.text(item), findsOneWidget);
        expect(find.text('Connection lost'), findsNothing);
      }
    },
  );

  testWidgets('passenger uses phone navigation and validates required fields', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await mount(tester, 'passenger');
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.text('Inventory'), findsNothing);
    final submit = find.widgetWithText(FilledButton, 'Submit report');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Required'), findsNWidgets(4));
    final help = find.text('Help with a real lost item');
    await tester.ensureVisible(help);
    await tester.pumpAndSettle();
    await tester.tap(help);
    await tester.pumpAndSettle();
    expect(find.text('Official Trenord help'), findsOneWidget);
    expect(
      find.text('https://www.trenord.it/en/assistance/services/lost-property/'),
      findsOneWidget,
    );
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My cases'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Green backpack'));
    await tester.pumpAndSettle();
    expect(find.text('Ready for collection'), findsWidgets);
    expect(find.text('Collect at Milano Centrale.'), findsOneWidget);
    expect(find.text('Candidate matches'), findsNothing);
    final history = find.text('Case history');
    await tester.scrollUntilVisible(history, 100);
    expect(history, findsOneWidget);
    expect(find.text('Loss reported'), findsOneWidget);
  });

  testWidgets('report drafts survive tab changes and clear after submission', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await mount(tester, 'passenger');
    await tester.pumpAndSettle();
    final description = find.byKey(const Key('description'));
    final details = find.byKey(const Key('details'));
    await tester.enterText(description, 'Draft backpack');
    await tester.enterText(details, 'Blue stitching inside');
    await tester.tap(find.text('My cases'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report loss').last);
    await tester.pumpAndSettle();
    expect(find.text('Draft backpack'), findsOneWidget);
    expect(find.text('Blue stitching inside'), findsOneWidget);

    await tester.tap(find.byKey(const Key('category')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bag').last);
    await tester.pumpAndSettle();
    final journey = find.byKey(const Key('journey'));
    await tester.ensureVisible(journey);
    await tester.tap(journey);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Milano Centrale to Como').last);
    await tester.pumpAndSettle();
    final submit = find.widgetWithText(FilledButton, 'Submit report');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report loss').last);
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(description).controller?.text, isEmpty);
    expect(tester.widget<TextFormField>(details).controller?.text, isEmpty);
  });

  testWidgets('operator uses rail and split case detail on tablet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await mount(tester, 'operator');
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Choose a case'), findsOneWidget);
    expect(find.text('Report loss'), findsNothing);
    await tester.tap(find.text('Green backpack'));
    await tester.pumpAndSettle();
    expect(find.text('Green backpack'), findsNWidgets(2));
    expect(find.text('No suggested matches'), findsOneWidget);
    final history = find.text('Case history');
    await tester.scrollUntilVisible(
      history,
      100,
      scrollable: find.descendant(
        of: find.byKey(const Key('report-detail-scroll')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(history);
    await tester.pumpAndSettle();
    expect(find.text('Loss reported'), findsOneWidget);
    expect(find.text('Operator'), findsOneWidget);

    await tester.tap(find.text('Inventory'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recovered green backpack'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Refresh item'), findsOneWidget);
    await tester.tap(find.byTooltip('Refresh item'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cases'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a case'), findsNothing);
    expect(find.text('No suggested matches'), findsOneWidget);

    await tester.tap(find.byKey(const Key('case-status-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open').last);
    await tester.pumpAndSettle();
    expect(find.text('No cases found'), findsOneWidget);
  });

  testWidgets(
    'narrow search text survives opening details and clears with one tap',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await mount(tester, 'operator');
      await tester.pumpAndSettle();

      final searchField = find.widgetWithText(TextField, 'Search cases');
      await tester.enterText(searchField, 'backpack');
      await tester.tap(find.byTooltip('Search'));
      await tester.pumpAndSettle();
      expect(find.text('Green backpack'), findsOneWidget);

      await tester.tap(find.text('Green backpack'));
      await tester.pumpAndSettle();
      expect(find.text('Match review'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(searchField).controller?.text,
        'backpack',
      );
      expect(find.byTooltip('Clear search'), findsOneWidget);

      await tester.enterText(searchField, 'missing');
      await tester.tap(find.byTooltip('Search'));
      await tester.pumpAndSettle();
      expect(find.text('No cases found'), findsOneWidget);

      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(searchField).controller?.text, isEmpty);
      expect(find.text('Green backpack'), findsOneWidget);
    },
  );

  testWidgets('an open case follows the layout across the width breakpoint', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await mount(tester, 'passenger');
    await tester.pumpAndSettle();
    await tester.tap(find.text('My cases'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Green backpack'));
    await tester.pumpAndSettle();
    expect(find.text('Case details'), findsOneWidget);
    expect(find.text('Collect at Milano Centrale.'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    tester.view.physicalSize = const Size(1024, 800);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Collect at Milano Centrale.'), findsOneWidget);

    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle();
    expect(find.text('Case details'), findsOneWidget);
    expect(find.text('Collect at Milano Centrale.'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Case details'), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('scheduled journeys show when their source has expired', (
    tester,
  ) async {
    await mount(tester, 'passenger');
    await tester.pumpAndSettle();
    final journey = find.byKey(const Key('journey'));
    await tester.ensureVisible(journey);
    await tester.pumpAndSettle();
    await tester.tap(journey);
    await tester.pumpAndSettle();
    await tester.tap(find.text('S3 · Saronno to Milano').last);
    await tester.pumpAndSettle();
    expect(
      find.text('Archived Trenord schedule · through 2026-12-12'),
      findsOneWidget,
    );
  });

  testWidgets('journey loading, failure and retry render through provider', (
    tester,
  ) async {
    final first = Completer<http.Response>();
    var requests = 0;
    await mount(
      tester,
      'passenger',
      journeys: (_) async {
        requests++;
        if (requests == 1) return first.future;
        return http.Response(
          '[{"id":"demo-01","name":"Milano to Como","stations":[]}]',
          200,
        );
      },
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    first.complete(http.Response('{"detail":"Temporarily unavailable"}', 503));
    await tester.pumpAndSettle();
    expect(find.text('Temporarily unavailable'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Submit report'), findsOneWidget);
    expect(requests, 2);
  });

  testWidgets('a staff photo draft survives opening inventory', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final photos = PhotoPass(
      galleryPhoto: base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jA1sAAAAASUVORK5CYII=',
      ),
    );
    await mount(tester, 'staff', photos: photos);
    await tester.pumpAndSettle();
    final gallery = find.text('Choose photo');
    await tester.ensureVisible(gallery);
    await tester.pumpAndSettle();
    await tester.tap(gallery);
    await tester.pumpAndSettle();
    final preview = find.bySemanticsLabel('Selected item photo');
    expect(preview, findsOneWidget);
    await tester.tap(find.text('Inventory'));
    await tester.pumpAndSettle();
    expect(preview, findsNothing);
    await tester.tap(find.text('Record item').last);
    await tester.pumpAndSettle();
    expect(preview, findsOneWidget);
    expect(photos.requests, [ImageSource.gallery]);
  });

  testWidgets(
    'staff requests picker on demand and handles denial and cancellation',
    (tester) async {
      final photos = PhotoPass();
      await mount(tester, 'staff', photos: photos);
      await tester.pumpAndSettle();
      expect(photos.requests, isEmpty);
      expect(find.text('Observed features (optional)'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('description')))
            .validator,
        isNull,
      );
      final camera = find.text('Use camera');
      await tester.ensureVisible(camera);
      await tester.pumpAndSettle();
      await tester.tap(camera);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Photo access is unavailable'),
        findsOneWidget,
      );
      final gallery = find.text('Choose photo');
      await tester.ensureVisible(gallery);
      await tester.pumpAndSettle();
      await tester.tap(gallery);
      await tester.pumpAndSettle();
      expect(photos.requests, [ImageSource.camera, ImageSource.gallery]);
      expect(find.textContaining('Photo access is unavailable'), findsNothing);
      expect(find.bySemanticsLabel('Selected item photo'), findsNothing);
      final save = find.text('Save item');
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Add a photo of the recovered item.'), findsOneWidget);
    },
  );
}
