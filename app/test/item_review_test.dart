import 'dart:async';
import 'dart:convert';

import 'package:dima_lost_property/models/records.dart';
import 'package:dima_lost_property/providers/case_state.dart';
import 'package:dima_lost_property/screens/operator_review.dart';
import 'package:dima_lost_property/widgets/item_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _reviewItem = {
  'id': 'item-001',
  'category': 'bag',
  'description': 'Green backpack',
  'journey_id': 'route-001',
  'found_at': '2026-01-03T14:00:00Z',
  'storage_location': 'Milano Cadorna My Link Point',
  'status': 'stored',
};

class ReviewInventory extends ItemList {
  ReviewInventory() : super(('', ''));

  @override
  Future<List<FoundItem>> build() async => [FoundItem.fromJson(_reviewItem)];
}

void main() {
  test(
    'an in-flight case action refreshes lists after leaving the case',
    () async {
      final response = Completer<http.Response>();
      var status = 'verifying';
      final container = ProviderContainer.test(
        overrides: [
          apiClientProvider.overrideWithValue(
            MockClient((request) async {
              if (request.url.path == '/auth/login') {
                return http.Response(
                  '{"token":"operator-token","user":{"email":"operator@example.test","role":"operator"}}',
                  200,
                );
              }
              if (request.method == 'POST') return response.future;
              if (request.url.path == '/reports') {
                return http.Response(
                  jsonEncode([
                    {
                      'id': 'case-a',
                      'category': 'bag',
                      'description': 'Backpack',
                      'journey_id': 'route-001',
                      'occurred_at': '2026-01-03T14:00:00Z',
                      'status': status,
                    },
                  ]),
                  200,
                );
              }
              return http.Response(
                jsonEncode([
                  {
                    'id': 'item-001',
                    'category': 'bag',
                    'description': 'Backpack',
                    'journey_id': 'route-001',
                    'found_at': '2026-01-03T15:00:00Z',
                    'storage_location': 'Milano Cadorna My Link Point',
                    'status': status == 'verifying' ? 'stored' : 'reserved',
                  },
                ]),
                200,
              );
            }),
          ),
        ],
      );
      await container
          .read(sessionProvider.notifier)
          .signIn('operator@example.test', 'fixture');
      final reports = reportsProvider(('', ''));
      final inventory = inventoryProvider(('', ''));
      final action = caseActionsProvider('case-a');
      container.listen(reports, (_, _) {});
      container.listen(inventory, (_, _) {});
      final selection = container.listen(action, (_, _) {});
      expect((await container.read(reports.future)).single.status, 'verifying');
      expect((await container.read(inventory.future)).single.status, 'stored');

      final pending = container.read(action.notifier).act('match-001', {
        'action': 'verify',
      });
      selection.close();
      await container.pump();
      status = 'ready_for_return';
      response.complete(http.Response('{}', 200));
      expect(await pending, isTrue);
      expect((await container.read(reports.future)).single.status, status);
      expect(
        (await container.read(inventory.future)).single.status,
        'reserved',
      );
    },
  );

  testWidgets('a recovered photo opens a zoomable viewer with the same bytes', (
    tester,
  ) async {
    final bytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jA1sAAAAASUVORK5CYII=',
    );
    var requests = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          itemPhotoProvider('item-001').overrideWith((ref) async {
            requests++;
            return bytes;
          }),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ItemPhoto(id: 'item-001')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enlarge photo'));
    await tester.pumpAndSettle();

    final viewer = find.byType(InteractiveViewer);
    expect(viewer, findsOneWidget);
    expect(tester.widget<InteractiveViewer>(viewer).maxScale, 4);
    final zoomImage = tester.widget<Image>(
      find.descendant(of: viewer, matching: find.byType(Image)),
    );
    expect((zoomImage.image as MemoryImage).bytes, same(bytes));
    expect(requests, 1);
    final center = tester.getCenter(viewer);
    final left = await tester.startGesture(center - const Offset(25, 0));
    final right = await tester.startGesture(center + const Offset(25, 0));
    await left.moveTo(center - const Offset(75, 0));
    await right.moveTo(center + const Offset(75, 0));
    await tester.pump();
    final imageTransform = tester.widget<Transform>(
      find.descendant(of: viewer, matching: find.byType(Transform)),
    );
    expect(imageTransform.transform.getMaxScaleOnAxis(), greaterThan(1));
    await left.up();
    await right.up();
    await tester.tap(find.byTooltip('Close photo'));
    await tester.pumpAndSettle();
    expect(viewer, findsNothing);
    expect(find.text('Enlarge photo'), findsOneWidget);
  });

  testWidgets('a manual candidate must be selected and explicitly added', (
    tester,
  ) async {
    String? added;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          inventoryProvider(('', '')).overrideWith(ReviewInventory.new),
          itemPhotoProvider('item-001').overrideWith(
            (ref) async => base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jA1sAAAAASUVORK5CYII=',
            ),
          ),
          journeysProvider.overrideWith(
            (ref) async => [
              Journey.fromJson({
                'id': 'route-001',
                'name': 'S3 Milano–Saronno',
                'stations': ['Milano', 'Saronno'],
              }),
            ],
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  added = await showDialog<String>(
                    context: context,
                    builder: (_) => const CandidateSearch(excluded: {}),
                  );
                },
                child: const Text('Open candidate search'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open candidate search'));
    await tester.pumpAndSettle();
    final add = find.widgetWithText(FilledButton, 'Add candidate');
    expect(tester.widget<FilledButton>(add).onPressed, isNull);
    expect(find.textContaining('S3 Milano–Saronno'), findsOneWidget);
    expect(find.textContaining('Milano Cadorna My Link Point'), findsOneWidget);
    await tester.tap(find.text('Green backpack'));
    await tester.pumpAndSettle();
    expect(added, isNull);
    expect(add, findsOneWidget);
    expect(tester.widget<ListTile>(find.byType(ListTile)).selected, isTrue);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(added, isNull);

    await tester.tap(find.text('Open candidate search'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bag · S3 Milano–Saronno'), findsOneWidget);
    await tester.tap(find.text('Green backpack'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Preview photo'));
    await tester.pumpAndSettle();
    expect(find.text('Hide photo'), findsOneWidget);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(added, 'item-001');
    expect(add, findsNothing);
  });

  testWidgets(
    'an open suggestion can be rejected without contacting the owner',
    (tester) async {
      final report = LostReport.fromJson({
        'id': 'case-001',
        'category': 'bag',
        'description': 'Missing backpack',
        'journey_id': 'route-001',
        'occurred_at': '2026-01-03T14:00:00Z',
        'status': 'open',
      });
      Json? sent;
      final container = ProviderContainer.test(
        overrides: [
          apiClientProvider.overrideWithValue(
            MockClient((request) async {
              switch (request.url.path) {
                case '/auth/login':
                  return http.Response(
                    '{"token":"operator-token","user":{"email":"operator@example.test","role":"operator"}}',
                    200,
                  );
                case '/reports/case-001/matches':
                  return http.Response(
                    jsonEncode([
                      {
                        'id': 'match-001',
                        'score': 95,
                        'status': sent == null ? 'suggested' : 'rejected',
                        'item': _reviewItem,
                        'notifications': [],
                      },
                    ]),
                    200,
                  );
                case '/matches/match-001/actions':
                  sent = jsonDecode(request.body) as Json;
                  return http.Response('{}', 200);
                default:
                  return http.Response('[]', 200);
              }
            }),
          ),
          itemPhotoProvider('item-001').overrideWith(
            (ref) async => base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jA1sAAAAASUVORK5CYII=',
            ),
          ),
        ],
      );
      await container
          .read(sessionProvider.notifier)
          .signIn('operator@example.test', 'fixture');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: OperatorReview(report: report),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(_reviewItem['description']!));
      await tester.pumpAndSettle();
      final reject = find.widgetWithText(OutlinedButton, 'Reject match');
      await tester.ensureVisible(reject);
      await tester.tap(reject);
      await tester.pumpAndSettle();
      expect(
        find.text('The case stays open. This action sends no email.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Reject candidate'));
      await tester.pumpAndSettle();
      expect(sent, {'action': 'reject'});
      expect(find.text('Rejected · 95/100'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Contact passenger'),
        findsNothing,
      );
    },
  );

  testWidgets('case action errors do not bleed into another selected case', (
    tester,
  ) async {
    final caseA = LostReport.fromJson({
      'id': 'case-a',
      'category': 'bag',
      'description': 'First backpack',
      'journey_id': 'route-001',
      'occurred_at': '2026-01-03T14:00:00Z',
      'status': 'open',
    });
    final caseB = LostReport.fromJson({
      'id': 'case-b',
      'category': 'bag',
      'description': 'Second backpack',
      'journey_id': 'route-001',
      'occurred_at': '2026-01-03T15:00:00Z',
      'status': 'open',
    });
    final container = ProviderContainer.test(
      overrides: [
        apiClientProvider.overrideWithValue(
          MockClient((request) async {
            if (request.url.path == '/auth/login') {
              return http.Response(
                jsonEncode({
                  'token': 'operator-token',
                  'user': {
                    'email': 'operator@example.test',
                    'role': 'operator',
                  },
                }),
                200,
              );
            }
            if (request.method == 'GET' &&
                request.url.path.endsWith('/matches')) {
              return http.Response('[]', 200);
            }
            return http.Response(
              '{"detail":"Only open cases and stored items can be paired."}',
              409,
            );
          }),
        ),
      ],
    );
    await container
        .read(sessionProvider.notifier)
        .signIn('operator@example.test', 'fixture');

    var active = caseA;
    late StateSetter setCase;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                setCase = setState;
                return OperatorReview(key: ValueKey(active.id), report: active);
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await container
        .read(caseActionsProvider('case-a').notifier)
        .addCandidate('item-001');
    await tester.pumpAndSettle();
    expect(
      find.text('Only open cases and stored items can be paired.'),
      findsOneWidget,
    );

    setCase(() => active = caseB);
    await tester.pumpAndSettle();
    expect(
      find.text('Only open cases and stored items can be paired.'),
      findsNothing,
    );
    expect(
      container.read(caseActionsProvider('case-b')),
      isA<AsyncData<void>>(),
    );
  });
}
