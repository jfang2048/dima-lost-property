import 'dart:convert';

import 'package:dima_lost_property/models/records.dart';
import 'package:dima_lost_property/providers/case_state.dart';
import 'package:dima_lost_property/repositories/cases_api.dart';
import 'package:dima_lost_property/screens/edit_open_report.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets(
    'correction sends the description without exposing the old clue',
    (tester) async {
      final requests = <http.Request>[];
      final api = CasesApi(
        MockClient((request) async {
          if (request.url.path == '/auth/login') {
            return http.Response(
              '{"token":"fixture","user":{"email":"passenger@example.test","role":"passenger"}}',
              200,
            );
          }
          requests.add(request);
          return http.Response('{}', 200);
        }),
        Uri.parse('https://test.invalid'),
      );
      final container = ProviderContainer(
        overrides: [apiProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);
      await container
          .read(sessionProvider.notifier)
          .signIn('passenger@example.test', 'fixture');
      final report = LostReport.fromJson({
        'id': 'case-001',
        'category': 'bag',
        'description': 'Blue canvas bag',
        'journey_id': 'demo-01',
        'occurred_at': '2026-01-03T14:00:00Z',
        'status': 'open',
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(body: EditOpenReportButton(report: report)),
          ),
        ),
      );
      await tester.tap(find.text('Edit report details'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      expect(
        tester.widget<TextFormField>(fields.first).controller!.text,
        'Blue canvas bag',
      );
      expect(
        tester.widget<TextFormField>(fields.last).controller!.text,
        isEmpty,
      );
      await tester.enterText(fields.first, 'Red rucksack');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(find.text('Save changes'), findsNothing);
      expect(requests.single.method, 'PATCH');
      expect(requests.single.url.path, '/reports/case-001');
      expect(jsonDecode(requests.single.body), {'description': 'Red rucksack'});
    },
  );
}
