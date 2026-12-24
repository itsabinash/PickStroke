import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/strum_pattern.dart';

class StrumPatternStorage {
  static const String _key = 'fretpulse_custom_strum_patterns_v1';

  Future<List<StrumPattern>> loadPatterns() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);

    final custom = <StrumPattern>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            final p = StrumPattern.fromJson(item);
            if (!p.isBuiltIn) {
              custom.add(p);
            }
          }
        }
      } catch (_) {
        // Ignore corrupted data and fall back to built-in patterns.
      }
    }

    return [...StrumPattern.builtInPatterns, ...custom];
  }

  Future<void> saveCustomPatterns(List<StrumPattern> allPatterns) async {
    final prefs = await SharedPreferences.getInstance();
    final customOnly = allPatterns.where((p) => !p.isBuiltIn).toList();
    final encoded = jsonEncode(customOnly.map((p) => p.toJson()).toList());
    await prefs.setString(_key, encoded);
  }
}
