import 'dart:convert';

import 'package:dima_lost_property/models/records.dart';
import 'package:dima_lost_property/providers/case_state.dart';
import 'package:dima_lost_property/screens/operator_review.dart';
import 'package:dima_lost_property/widgets/item_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class ReviewInventory extends ItemList {
  ReviewInventory() : super(('', ''));

  @override
  Future<List<FoundItem>> build() async => [
    FoundItem.fromJson({
      'id': 'item-001',
      'category': 'bag',
      'description': 'Green backpack',
      'journey_id': 'route-001',
      'found_at': '2026-01-03T14:00:00Z',
      'storage_location': 'Milano Cadorna My Link Point',
      'status': 'stored',
    }),
  ];
}

void main() {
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
    await tester.tap(find.text('Green backpack'));
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(added, 'item-001');
    expect(add, findsNothing);
  });
}
