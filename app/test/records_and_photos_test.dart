import 'dart:convert';
import 'dart:typed_data';

import 'package:dima_lost_property/models/records.dart';
import 'package:dima_lost_property/repositories/photos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('loss draft survives JSON transport and normalizes timezone', () {
    final draft = LossDraft(
      category: 'bag',
      description: 'Green backpack',
      distinguishingDetails: 'Triangle patch',
      journeyId: 'demo-01',
      occurredAt: DateTime.parse('2026-01-03T14:00:00+01:00'),
    );
    final copy = LossDraft.fromJson(
      jsonDecode(jsonEncode(draft.toJson())) as Json,
    );
    expect(copy.toJson(), draft.toJson());
    expect(copy.occurredAt.toIso8601String(), '2026-01-03T13:00:00.000Z');
  });

  test('photo resizes, rotates and drops source EXIF', () {
    final input = img.Image(width: 1600, height: 800, numChannels: 3);
    input.exif.imageIfd.orientation = 6;
    final output = img.decodeJpg(resizePhoto(img.encodeJpg(input)))!;
    expect((output.width, output.height), (600, 1200));
    expect(output.exif.imageIfd.hasOrientation, isFalse);
  });

  test('invalid images produce a recoverable form error', () {
    expect(() => resizePhoto(Uint8List(20)), throwsFormatException);
  });
}
