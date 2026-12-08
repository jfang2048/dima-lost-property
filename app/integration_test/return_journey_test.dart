import 'dart:typed_data';

import 'package:dima_lost_property/main.dart';
import 'package:dima_lost_property/providers/case_state.dart';
import 'package:dima_lost_property/repositories/photos.dart';
import 'package:dima_lost_property/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:integration_test/integration_test.dart';

class SyntheticPhotoPicker extends ImagePicker {
  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    final photo = img.Image(width: 1600, height: 900, numChannels: 3);
    img.fill(photo, color: img.ColorRgb8(26, 108, 72));
    final bytes = Uint8List.fromList(img.encodeJpg(photo));
    return XFile.fromData(bytes, name: 'synthetic.jpg', mimeType: 'image/jpeg');
  }
}

const journey = 'Milano Centrale → Como S. Giovanni';
const storage = 'Milano Centrale office';
const instructions = 'Collect at Milano Centrale office with your case email.';
const privateDetails = 'Purple triangle sewn inside the inner pocket';
const verificationNote =
    'Passenger described the hidden triangle and inner pocket';
const detailScroll = Key('report-detail-scroll');

Future<void> settle(WidgetTester tester) => tester.pumpAndSettle(
  const Duration(milliseconds: 60),
  EnginePhase.sendSemanticsUpdate,
  const Duration(seconds: 40),
);

Future<void> makeVisible(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty &&
      find.byKey(detailScroll).evaluate().isNotEmpty) {
    final scroll = find
        .descendant(
          of: find.byKey(detailScroll),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      finder,
      170,
      scrollable: scroll,
      maxScrolls: 20,
    );
  }
  await tester.ensureVisible(finder);
  await settle(tester);
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await makeVisible(tester, finder);
  await tester.tap(finder);
  await settle(tester);
}

Future<void> button(WidgetTester tester, String label) =>
    tap(tester, find.widgetWithText(FilledButton, label));

Future<void> candidateButton(
  WidgetTester tester,
  String item,
  String label,
) async {
  final action = find.widgetWithText(FilledButton, label);
  if (action.evaluate().isEmpty) await makeVisible(tester, find.text(item));
  if (action.evaluate().isEmpty) await tap(tester, find.text(item));
  await tap(tester, action);
}

Future<void> enter(WidgetTester tester, String key, String value) async {
  final field = find.byKey(Key(key));
  await makeVisible(tester, field);
  await tester.enterText(field, value);
  await settle(tester);
}

Future<void> choose(WidgetTester tester, String field, String label) async {
  await tap(tester, find.byKey(Key(field)));
  await tap(tester, find.text(label).last);
}

Future<void> login(WidgetTester tester, String name) async {
  await enter(tester, 'email', '$name@example.test');
  await enter(tester, 'password', 'DemoPass2026!');
  FocusManager.instance.primaryFocus?.unfocus();
  await settle(tester);
  await button(tester, 'Sign in');
  expect(find.text('Sign out'), findsOneWidget);
}

Future<void> logout(WidgetTester tester) async {
  if (find.byType(BackButton).evaluate().isNotEmpty) {
    await tester.pageBack();
    await settle(tester);
  }
  await tap(tester, find.text('Sign out'));
  expect(find.byKey(const Key('email')), findsOneWidget);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'native app sends a loss through physical return using live HTTP',
    (tester) async {
      final run = DateTime.now().microsecondsSinceEpoch;
      final draft = 'Green backpack $run';
      final loss = 'Green backpack with silver zip $run';
      final findDescription = '$loss found under seat';
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            photoRepositoryProvider.overrideWithValue(
              PhotoRepository(SyntheticPhotoPicker()),
            ),
          ],
          child: const LostPropertyApp(),
        ),
      );
      await settle(tester);

      await login(tester, 'passenger');
      expect(find.text('Inventory'), findsNothing);
      await choose(tester, 'category', 'Bag');
      await enter(tester, 'description', draft);
      await enter(tester, 'details', privateDetails);
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(tester);
      await choose(tester, 'journey', journey);
      await button(tester, 'Submit report');
      await tap(tester, find.text(draft));
      final referenceField = find.ancestor(
        of: find.text('Case reference'),
        matching: find.byType(RecordDetail),
      );
      await makeVisible(tester, referenceField);
      final reference = tester.widget<RecordDetail>(referenceField).value;
      await tap(tester, find.text('Edit report details'));
      final correction = find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextFormField),
          )
          .first;
      await tester.enterText(correction, loss);
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(tester);
      await button(tester, 'Save changes');
      expect(find.text(loss), findsOneWidget);
      await logout(tester);

      await login(tester, 'staff');
      await choose(tester, 'category', 'Bag');
      await enter(tester, 'description', findDescription);
      await enter(tester, 'details', 'Coach 2, seat 14');
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(tester);
      await choose(tester, 'journey', journey);
      await choose(tester, 'storage', storage);
      await tap(tester, find.text('Choose photo'));
      expect(find.bySemanticsLabel('Selected item photo'), findsOneWidget);
      await button(tester, 'Save item');
      expect(find.text(findDescription), findsOneWidget);
      await logout(tester);

      await login(tester, 'operator');
      final search = find.widgetWithText(TextField, 'Search cases');
      await tester.enterText(search, reference);
      await tap(tester, find.byTooltip('Search'));
      expect(find.text('1 candidate to review'), findsOneWidget);
      await tap(tester, find.text(loss));
      expect(find.text(privateDetails), findsOneWidget);
      await tap(tester, find.text(findDescription));
      await button(tester, 'Contact passenger');
      await button(tester, 'Send update');
      await candidateButton(tester, findDescription, 'Verify ownership');
      await enter(tester, 'verification-note', verificationNote);
      await enter(tester, 'collection-instructions', instructions);
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(tester);
      await button(tester, 'Save verification');
      await candidateButton(tester, findDescription, 'Confirm return');
      await button(tester, 'Close case');
      await logout(tester);

      await login(tester, 'passenger');
      final tab = find.text('My cases');
      await tap(tester, tab);
      await tap(tester, find.text(loss));
      expect(find.text('Closed'), findsWidgets);
      expect(find.text('Edit report details'), findsNothing);
      await makeVisible(tester, find.text(instructions));
      expect(find.text(instructions), findsOneWidget);
      await makeVisible(tester, find.text('Case closed'));
      expect(find.text('Case closed'), findsOneWidget);
      expect(find.text('Case history'), findsOneWidget);
      expect(find.text(privateDetails), findsNothing);
      expect(find.text(verificationNote), findsNothing);
      expect(find.text('Candidate matches'), findsNothing);
    },
  );
}
