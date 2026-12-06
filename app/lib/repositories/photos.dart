import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

class PhotoRepository {
  PhotoRepository(this._picker);

  final ImagePicker _picker;

  Future<Uint8List?> choose(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        requestFullMetadata: false,
      );
      if (file == null) return null;
      if (await file.length() > 25 * 1024 * 1024) {
        throw const FormatException('Choose a photo smaller than 25 MB.');
      }
      return await processPhotoOffMainIsolate(await file.readAsBytes());
    } on PlatformException catch (error) {
      if (error.code.contains('access_denied') ||
          error.code.contains('restricted')) {
        throw const FormatException(
          'Photo access is unavailable. Check your device permissions or choose another source.',
        );
      }
      throw const FormatException(
        'Could not open the photo source. Try again.',
      );
    }
  }
}

Future<Uint8List> processPhotoOffMainIsolate(Uint8List bytes) =>
    compute(resizePhoto, bytes);

Uint8List resizePhoto(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException(
      'Choose a supported image, such as a JPEG or PNG.',
    );
  }
  final oriented = img.bakeOrientation(decoded);
  const maxSide = 1200;
  final img.Image resized;
  if (oriented.width >= oriented.height && oriented.width > maxSide) {
    resized = img.copyResize(
      oriented,
      width: maxSide,
      interpolation: img.Interpolation.average,
    );
  } else if (oriented.height > maxSide) {
    resized = img.copyResize(
      oriented,
      height: maxSide,
      interpolation: img.Interpolation.average,
    );
  } else {
    resized = oriented;
  }
  final clean = img.Image(
    width: resized.width,
    height: resized.height,
    numChannels: 3,
  );
  img.compositeImage(clean, resized);
  return img.encodeJpg(clean, quality: 85);
}
