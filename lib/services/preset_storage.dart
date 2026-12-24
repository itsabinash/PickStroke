import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/metronome_models.dart';
import '../models/practice_preset.dart';
import '../models/strum_pattern.dart';

class PresetPackInfo {
  final String packId;
  final String title;
  final String language;
  final int version;
  final int schemaVersion;
  final String assetPath;
  final List<String> regionTags;
  final bool isBundled;

  const PresetPackInfo({
    required this.packId,
    required this.title,
    required this.language,
    required this.version,
    required this.schemaVersion,
    required this.assetPath,
    required this.regionTags,
    required this.isBundled,
  });

  factory PresetPackInfo.fromJson(Map<String, dynamic> json) {
    return PresetPackInfo(
      packId: json['packId'] as String,
      title: json['title'] as String,
      language: json['language'] as String,
      version: (json['version'] as num?)?.toInt() ?? 1,
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      assetPath: json['assetPath'] as String,
      regionTags: (json['regionTags'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      isBundled: json['isBundled'] as bool? ?? true,
    );
  }
}

class PresetStorage {
  static const String _key = 'fretpulse_custom_presets_v1';
  static const String manifestAssetPath =
      'assets/data/packs/packs_manifest.json';

  static List<PresetPackInfo> parseManifest(String rawJson) {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final packs = decoded['packs'] as List<dynamic>? ?? const [];
    return packs
        .whereType<Map<String, dynamic>>()
        .map(PresetPackInfo.fromJson)
        .toList();
  }

  /// Parses a versioned JSON preset pack (`hi_in.json`, `en_global.json`).
  static List<PracticePreset> parsePackJson(String rawJson) {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final packId = decoded['packId'] as String? ?? 'unknown';
    final language = decoded['language'] as String?;
    final songs = decoded['songs'] as List<dynamic>? ?? const [];

    final result = <PracticePreset>[];
    for (final entry in songs) {
      if (entry is! Map<String, dynamic>) continue;

      final id = entry['id'] as String?;
      final title = entry['title'] as String?;
      final targetBpm = (entry['targetBpm'] as num?)?.round();
      final tsStr = (entry['timeSignature'] as String?) ?? '4/4';
      final tsParts = tsStr.split('/');

      if (id == null || title == null || targetBpm == null || tsParts.length != 2) {
        continue;
      }
      final beats = int.tryParse(tsParts[0].trim());
      final unit = int.tryParse(tsParts[1].trim());
      if (beats == null || unit == null) continue;

      // Support canonical string patternId (preferred) and legacy numeric fallback.
      String? resolvedPatternId;
      final rawPid = entry['patternId'];
      if (rawPid is String && rawPid.isNotEmpty) {
        resolvedPatternId = rawPid;
      } else if (rawPid is num) {
        resolvedPatternId = StrumPattern.idByNumericIndex(rawPid.toInt());
      }

      final startBpm = computeWarmupStartBpm(targetBpm) ?? 30;
      final resolvedPatternName = StrumPattern.nameById(resolvedPatternId);

      result.add(
        PracticePreset(
          id: id,
          name: title,
          movie: entry['source'] as String?,
          artist: entry['artist'] as String?,
          packId: packId,
          language: language,
          startBpm: startBpm,
          targetBpm: targetBpm.clamp(30, 300),
          halfTimeBpm: (entry['halfTimeBpm'] as num?)?.round(),
          stepIncrement: 5,
          stepIntervalSeconds: 60,
          beatsPerMeasure: beats,
          beatUnit: unit,
          endBehavior: EndBehavior.holdAtMax,
          isBuiltIn: true,
          isCustomUserPreset: false,
          isStrummingEnabled: resolvedPatternId != null,
          strummingPatternId: resolvedPatternId,
          strummingPatternName: resolvedPatternName,
          bpmSource: BpmSource.fromName(entry['bpmSource'] as String?) ??
              BpmSource.curatedUnverified,
          bpmStatus: BpmStatus.fromName(entry['bpmStatus'] as String?),
          reviewNote: entry['reviewNote'] as String?,
          sectionHint: entry['sectionHint'] as String?,
          difficulty: entry['difficulty'] as String?,
          regionTags: (entry['regionTags'] as List<dynamic>?)
                  ?.map((e) => e.toString())
                  .toList() ??
              const [],
        ),
      );
    }

    return result;
  }

  /// Merges bundled songs with user custom presets and in-place `replacesPresetId` overrides.
  /// Bundled songs replaced by a local override appear once (no duplicate cards).
  static List<PracticePreset> mergeWithOverrides({
    required List<PracticePreset> bundled,
    required List<PracticePreset> custom,
  }) {
    final overrideByBundledId = <String, PracticePreset>{};
    final standaloneCustom = <PracticePreset>[];

    for (final p in custom) {
      if (p.replacesPresetId != null && p.replacesPresetId!.isNotEmpty) {
        overrideByBundledId[p.replacesPresetId!] = p;
      } else {
        standaloneCustom.add(p);
      }
    }

    final mergedBundled = bundled
        .map((song) => overrideByBundledId[song.id] ?? song)
        .toList();

    return [...mergedBundled, ...standaloneCustom];
  }

  /// Legacy pipe-delimited parser retained only for backwards test verification.
  static List<PracticePreset> parseBollywoodPresets(String rawText) {
    final result = <PracticePreset>[];
    final lines = const LineSplitter().convert(rawText);

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;

      final parts = line.split('|').map((p) => p.trim()).toList();
      if (parts.length < 7) continue;

      final numericId = parts[0];
      final title = parts[1];
      final movie = parts[2];
      final targetBpm = int.tryParse(parts[3]);
      final timeSigParts = parts[4].split('/');
      final patternNumericId = int.tryParse(parts[5]);

      if (targetBpm == null || timeSigParts.length != 2) continue;
      final beats = int.tryParse(timeSigParts[0]);
      final unit = int.tryParse(timeSigParts[1]);
      if (beats == null || unit == null) continue;

      final mappedPatternId = patternNumericId != null
          ? StrumPattern.idByNumericIndex(patternNumericId)
          : null;

      result.add(
        PracticePreset(
          id: 'hi_${numericId.padLeft(3, '0')}',
          name: title,
          movie: movie,
          packId: 'hi_in',
          language: 'hi',
          startBpm: computeWarmupStartBpm(targetBpm) ?? 30,
          targetBpm: targetBpm,
          stepIncrement: 5,
          stepIntervalSeconds: 60,
          beatsPerMeasure: beats,
          beatUnit: unit,
          endBehavior: EndBehavior.holdAtMax,
          isBuiltIn: true,
          isCustomUserPreset: false,
          isStrummingEnabled: mappedPatternId != null,
          strummingPatternId: mappedPatternId,
          strummingPatternName: StrumPattern.nameById(mappedPatternId),
          bpmSource: BpmSource.curatedUnverified,
          bpmStatus: BpmStatus.unverified,
        ),
      );
    }

    return result;
  }

  Future<List<PracticePreset>> loadBundledPacks() async {
    try {
      final manifestRaw = await rootBundle.loadString(manifestAssetPath);
      final packs = parseManifest(manifestRaw).where((p) => p.isBundled);

      final allBundled = <PracticePreset>[];
      for (final pack in packs) {
        try {
          final packRaw = await rootBundle.loadString(pack.assetPath);
          allBundled.addAll(parsePackJson(packRaw));
        } catch (_) {
          // Skip unreadable pack cleanly without crashing startup.
        }
      }
      return allBundled;
    } catch (_) {
      return const [];
    }
  }

  Future<List<PracticePreset>> loadCustomPresetsOnly() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);

    final customPresets = <PracticePreset>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            final preset = PracticePreset.fromJson(item);
            if (preset.isCustomUserPreset) {
              customPresets.add(preset);
            }
          }
        }
      } catch (_) {
        // Ignore corrupted data and fall back cleanly.
      }
    }
    return customPresets;
  }

  Future<List<PracticePreset>> loadPresets() async {
    final bundled = await loadBundledPacks();
    final custom = await loadCustomPresetsOnly();
    return mergeWithOverrides(bundled: bundled, custom: custom);
  }

  Future<void> saveCustomPresets(List<PracticePreset> allPresets) async {
    final prefs = await SharedPreferences.getInstance();
    final customOnly = allPresets.where((p) => p.isCustomUserPreset).toList();
    final encoded = jsonEncode(customOnly.map((p) => p.toJson()).toList());
    await prefs.setString(_key, encoded);
  }
}
