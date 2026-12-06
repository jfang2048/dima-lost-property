import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

class LocalPreferences {
  const LocalPreferences();

  Future<File> _settings() async =>
      File('${(await getApplicationSupportDirectory()).path}/preferences.json');

  Future<String> readInventoryCategory() async {
    if (kIsWeb) return '';
    try {
      final file = await _settings();
      if (await file.exists()) {
        final json = jsonDecode(await file.readAsString());
        if (json is Map && json['inventory_category'] is String) {
          return json['inventory_category'] as String;
        }
      }
    } on FileSystemException {
      return '';
    } on FormatException {
      return '';
    }
    return '';
  }

  Future<void> saveInventoryCategory(String category) async {
    if (kIsWeb) return;
    final file = await _settings();
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode({'inventory_category': category}));
    await temporary.rename(file.path);
  }
}
