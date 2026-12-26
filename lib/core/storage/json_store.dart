import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class JsonStore {
  JsonStore(this._prefs);

  final SharedPreferences _prefs;

  Map<String, dynamic>? readMap(String key) {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      _prefs.remove(key);
    }
    return null;
  }

  List<Map<String, dynamic>> readMapList(String key) {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map<String, dynamic>)
            item
          else if (item is Map)
            Map<String, dynamic>.from(item),
      ];
    } catch (_) {
      _prefs.remove(key);
      return const [];
    }
  }

  Future<void> writeMap(String key, Map<String, Object?> value) {
    return _prefs.setString(key, jsonEncode(value));
  }

  Future<void> writeMapList(String key, List<Map<String, Object?>> value) {
    return _prefs.setString(key, jsonEncode(value));
  }
}
