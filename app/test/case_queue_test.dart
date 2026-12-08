import 'package:dima_lost_property/models/records.dart';
import 'package:dima_lost_property/providers/case_state.dart';
import 'package:dima_lost_property/screens/collections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class QueueReports extends ReportList {
  QueueReports() : super(('', ''));

  @override
  Future<List<LostReport>> build() async => [
    LostReport.fromJson({
      'id': 'case-001',
      'category': 'bag',
      'description': 'Green backpack',
      'journey_id': 'demo-01',
      'occurred_at': '2026-01-03T14:00:00Z',
      'status': 'open',
      'actionable_candidate_count': 2,
    }),
  ];
}

void main() {
  testWidgets('candidate count is visible only in the operator queue', (
    tester,
  ) async {
    for (final operator in [true, false]) {
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(operator),
          overrides: [
            reportsProvider(('', '')).overrideWith(QueueReports.new),
            journeysProvider.overrideWith((ref) async => []),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: CaseCollection(
                operator: operator,
                selected: null,
                onSelect: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Green backpack'), findsOneWidget);
      expect(
        find.text('2 candidates to review'),
        operator ? findsOneWidget : findsNothing,
      );
    }
  });
}
