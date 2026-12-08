import 'package:dima_lost_property/models/records.dart';
import 'package:dima_lost_property/providers/case_state.dart';
import 'package:dima_lost_property/screens/registration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final staff in [false, true]) {
    testWidgets(
      'journey finder fills the ${staff ? 'staff' : 'passenger'} form',
      (tester) async {
        tester.view.physicalSize = staff
            ? const Size(1024, 800)
            : const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              journeysProvider.overrideWith(
                (_) async => [
                  Journey.fromJson({
                    'id': 'demo-01',
                    'name': 'Milano Centrale to Como',
                    'stations': ['Milano Centrale', 'Como'],
                  }),
                  Journey.fromJson({
                    'id': 'trenord-s30',
                    'name': 'S30 · Cadenazzo to Gallarate',
                    'stations': ['Cadenazzo', 'Gallarate'],
                  }),
                  Journey.fromJson({
                    'id': 'trenord-s3',
                    'name': 'S3 · Saronno to Milano',
                    'stations': ['Saronno', 'Bollate Centro', 'Milano Cadorna'],
                  }),
                ],
              ),
              storageLocationsProvider.overrideWith((_) async => ['Milano']),
              transitSourceProvider.overrideWith(
                (_) async => TransitSource.fromJson({
                  'status': 'current',
                  'service_end': '2026-12-12',
                  'journey_ids': ['trenord-s3'],
                }),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Registration(staff: staff, onSaved: () {}),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final open = find.text('Find by line or station');
        await tester.ensureVisible(open);
        await tester.tap(open);
        await tester.pumpAndSettle();

        final search = find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        );
        final route = find.widgetWithText(ListTile, 'S3 · Saronno to Milano');
        await tester.enterText(search, 'missing station');
        await tester.pumpAndSettle();
        expect(find.text('No matching journeys'), findsOneWidget);

        await tester.enterText(search, 'S3');
        await tester.pumpAndSettle();
        expect(route, findsOneWidget);
        expect(find.byType(ListTile), findsNWidgets(2));
        expect(
          tester.getTopLeft(route).dy,
          lessThan(
            tester
                .getTopLeft(
                  find.widgetWithText(ListTile, 'S30 · Cadenazzo to Gallarate'),
                )
                .dy,
          ),
        );

        await tester.enterText(search, '  BOLLATE  ');
        await tester.pumpAndSettle();
        expect(find.text('Bollate Centro'), findsOneWidget);
        expect(route, findsOneWidget);
        await tester.tap(route);
        await tester.pumpAndSettle();

        final selection = find.descendant(
          of: find.byKey(const Key('journey')),
          matching: find.byType(DropdownButton<String>),
        );
        expect(
          tester.widget<DropdownButton<String>>(selection).value,
          'trenord-s3',
        );
        expect(
          find.text('Trenord schedule · through 2026-12-12'),
          findsOneWidget,
        );

        await tester.tap(open);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Close journey finder'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<DropdownButton<String>>(selection).value,
          'trenord-s3',
        );
      },
    );
  }
}
