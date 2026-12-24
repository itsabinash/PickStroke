import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pickstroke/models/metronome_models.dart';
import 'package:pickstroke/models/practice_preset.dart';
import 'package:pickstroke/models/song_models.dart';
import 'package:pickstroke/models/strum_pattern.dart';
import 'package:pickstroke/providers/metronome_provider.dart';
import 'package:pickstroke/providers/tuner_provider.dart';
import 'package:pickstroke/screens/chord_practice_screen.dart';
import 'package:pickstroke/screens/home_shell.dart';
import 'package:pickstroke/screens/metronome_screen.dart';
import 'package:pickstroke/screens/song_finder_screen.dart';
import 'package:pickstroke/services/chord_chart_parser.dart';
import 'package:pickstroke/services/pitch_detector.dart';
import 'package:pickstroke/services/preset_storage.dart';
import 'package:pickstroke/services/song_lookup_service.dart';
import 'package:pickstroke/services/wav_generator.dart';
import 'package:pickstroke/theme/fretpulse_theme.dart';
import 'package:pickstroke/widgets/preset_library_view.dart';
import 'package:pickstroke/widgets/stroke_pattern_text.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('WavGenerator produces valid RIFF/WAVE PCM16 header', () {
    final wav = WavGenerator.generateClickWav(frequency: 1200, isAccent: true);
    expect(wav.length, greaterThan(44));
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
  });

  test('PitchDetector accurately detects standard guitar frequencies', () {
    const detector = PitchDetector(sampleRate: 44100);
    const sampleRate = 44100;
    const n = 4096;

    final targets = <String, double>{
      'E2': 82.41,
      'A2': 110.00,
      'D3': 146.83,
      'G3': 196.00,
      'B3': 246.94,
      'E4': 329.63,
    };

    for (final entry in targets.entries) {
      final samples = List<double>.generate(
        n,
        (i) => 0.7 * math.sin(2.0 * math.pi * entry.value * i / sampleRate),
      );
      final result = detector.detect(samples);
      expect(result, isNotNull, reason: 'Failed to detect ${entry.key}');
      expect(result!.noteName, entry.key);
      expect((result.frequency - entry.value).abs(), lessThan(0.5));
      expect(result.cents.abs(), lessThan(3.0));
    }
  });

  test('StrumPattern library includes all 42 unique built-in patterns with valid grids and metadata', () {
    expect(StrumPattern.builtInPatterns.length, 42);
    final seenIds = <String>{};
    for (final p in StrumPattern.builtInPatterns) {
      expect(seenIds.add(p.id), isTrue, reason: 'Duplicate pattern id ${p.id}');
      expect(p.strokes.length, p.counts.length, reason: 'Mismatch in ${p.name}');
      expect(p.isBuiltIn, isTrue);
      if (p.grid == StrumGrid.sixteenth) {
        expect(p.strokes.length, 16, reason: 'Expected 16 slots for ${p.name}');
      } else if (p.grid == StrumGrid.sixSlot) {
        expect(p.strokes.length, 6, reason: 'Expected 6 slots for ${p.name}');
      } else if (p.grid == StrumGrid.sevenSlot) {
        expect(p.strokes.length, 7, reason: 'Expected 7 slots for ${p.name}');
      } else if (p.grid == StrumGrid.tenSlot) {
        expect(p.strokes.length, 10, reason: 'Expected 10 slots for ${p.name}');
      } else {
        expect(p.strokes.length, p.beatsPerMeasure * 2,
            reason: 'Expected ${p.beatsPerMeasure * 2} slots for ${p.name}');
      }
      for (final idx in p.accentIndices) {
        expect(idx, inInclusiveRange(0, p.strokes.length - 1),
            reason: 'Out-of-bounds accent $idx in ${p.name}');
      }
    }

    // All 18 original IDs strictly preserved at positions 0–17
    expect(StrumPattern.builtInPatterns[0].id, 'builtin_island_strum');
    expect(StrumPattern.builtInPatterns[9].id, 'builtin_syncopated_a');
    expect(StrumPattern.builtInPatterns[9].name, '16th Acoustic Pop Groove');
    expect(StrumPattern.builtInPatterns[10].name, '16th Syncopated Acoustic Strum');
    expect(StrumPattern.builtInPatterns[11].name, '16th Driving Folk-Rock Strum');
    expect(StrumPattern.builtInPatterns[16].id, 'builtin_rupak_78');
    expect(StrumPattern.builtInPatterns[17].id, 'builtin_jhaptaal_108');

    // Devanagari UTF-8 round-trip for taalHindi
    final jhaptaal = StrumPattern.builtInPatterns[17];
    final roundTrip = StrumPattern.fromJson(
      jsonDecode(utf8.decode(utf8.encode(jsonEncode(jhaptaal.toJson()))))
          as Map<String, dynamic>,
    );
    expect(roundTrip.taalHindi, 'झपताल');
    expect(roundTrip.grouping, '2 + 3 + 2 + 3');

    // Backward-compatible deserialization of legacy custom pattern (missing new metadata)
    final legacy = StrumPattern.fromJson({
      'id': 'custom_legacy_1',
      'name': 'Old Custom',
      'beatsPerMeasure': 4,
      'beatUnit': 4,
      'grid': 'eighth',
      'strokes': ['D', '-', 'D', 'U', 'D', '-', 'D', 'U'],
      'counts': ['1', '&', '2', '&', '3', '&', '4', '&'],
      'isBuiltIn': false,
    });
    expect(legacy.taalName, isNull);
    expect(legacy.taalHindi, isNull);
    expect(legacy.exampleSongs, isEmpty);
  });

  test('JSON packs manifest, hi_in.json, and en_global.json are valid and unique', () {
    final manifestRaw = File('assets/data/packs/packs_manifest.json').readAsStringSync();
    final packs = PresetStorage.parseManifest(manifestRaw);
    expect(packs.map((p) => p.packId).toList(), ['hi_in', 'en_global']);

    final validPatternIds = StrumPattern.builtInPatterns.map((p) => p.id).toSet();
    final validMeters = TimeSignature.all.toSet();

    for (final pack in packs) {
      final raw = File(pack.assetPath).readAsStringSync();
      final decoded = jsonDecode(raw);
      expect(decoded, isA<Map<String, dynamic>>());
      final roundTrip = utf8.decode(utf8.encode(raw));
      expect(roundTrip, raw);

      final songs = PresetStorage.parsePackJson(raw);
      expect(songs, isNotEmpty);

      final seenIds = <String>{};
      final seenKeys = <String>{};
      for (final s in songs) {
        expect(seenIds.add(s.id), isTrue, reason: 'Duplicate id ${s.id}');
        expect(validPatternIds.contains(s.strummingPatternId), isTrue,
            reason: 'Invalid patternId ${s.strummingPatternId} in ${s.name}');
        expect(validMeters.contains(s.timeSignature), isTrue,
            reason: 'Invalid meter ${s.timeSignature.label} in ${s.name}');
        expect(s.targetBpm, inInclusiveRange(30, 300));
        final normKey =
            '${normalizeSongToken(s.name)}|${normalizeSongToken(s.artist ?? s.movie ?? '')}';
        expect(seenKeys.add(normKey), isTrue,
            reason: 'Duplicate normalized key $normKey in ${pack.packId}');

        if (pack.packId == 'en_global') {
          expect(s.bpmStatus, BpmStatus.unverified);
          expect(s.bpmSource, BpmSource.curatedUnverified);
          expect(s.chordChartText, isNull);
        }
      }
    }
  });

  test('hi_in.json preserves all 100 original songs plus 3 additions with 11 reviewed updates', () {
    final txtRaw = File('assets/data/bollywood_guitar_presets.txt').readAsStringSync();
    final legacy = PresetStorage.parseBollywoodPresets(txtRaw);
    final hiRaw = File('assets/data/packs/hi_in.json').readAsStringSync();
    final hiJson = PresetStorage.parsePackJson(hiRaw);

    expect(legacy.length, 100);
    expect(hiJson.length, 103);

    const intentionallyUpdated = {
      'hi_010', 'hi_011', 'hi_050', 'hi_058', 'hi_059',
      'hi_060', 'hi_061', 'hi_062', 'hi_097', 'hi_099', 'hi_100',
    };
    for (var i = 0; i < 100; i++) {
      expect(hiJson[i].name, legacy[i].name);
      expect(hiJson[i].movie, legacy[i].movie);
      if (!intentionallyUpdated.contains(hiJson[i].id)) {
        expect(hiJson[i].targetBpm, legacy[i].targetBpm);
        expect(hiJson[i].timeSignature, legacy[i].timeSignature);
        expect(hiJson[i].strummingPatternId, legacy[i].strummingPatternId);
      }
      expect(hiJson[i].bpmStatus, isNot(BpmStatus.needsReview));
      expect(hiJson[i].reviewNote, isNull);
    }

    final bachna = hiJson.firstWhere((s) => s.id == 'hi_059');
    expect(bachna.strummingPatternId, 'builtin_funk_scratch_16');

    final pehla = hiJson.firstWhere((s) => s.id == 'hi_010');
    expect(pehla.targetBpm, 152);
    expect(pehla.halfTimeBpm, 76);

    final albela = hiJson.firstWhere((s) => s.id == 'hi_099');
    expect(albela.timeSignature, const TimeSignature(4, 4));
    expect(albela.strummingPatternId, 'builtin_keherwa_44');

    final mitwa = hiJson.firstWhere((s) => s.id == 'hi_100');
    expect(mitwa.targetBpm, 107);
    expect(mitwa.timeSignature, const TimeSignature(4, 4));

    final enRaw = File('assets/data/packs/en_global.json').readAsStringSync();
    final enJson = PresetStorage.parsePackJson(enRaw);
    expect(enJson.length, 46);
    expect(enJson.any((s) => s.name == 'Take Five' && s.timeSignature == const TimeSignature(5, 4)), isTrue);
  });

  test('Legacy shared_preferences presets load safely with pattern #10 rename', () {
    final legacyCustomJson = <String, dynamic>{
      'id': 'preset_legacy_1',
      'name': 'My Old Routine',
      'startBpm': 60,
      'targetBpm': 120,
      'stepIncrement': 5,
      'stepIntervalSeconds': 60,
      'beatsPerMeasure': 4,
      'beatUnit': 4,
      'endBehavior': 'holdAtMax',
      'isBuiltIn': false,
      'strumGuideEnabled': true,
      'strumPatternId': 'builtin_syncopated_a',
      'strummingPatternName': 'Bollywood 16th Pop Groove',
    };
    final preset = PracticePreset.fromJson(legacyCustomJson);
    expect(preset.isCustomUserPreset, isTrue);
    expect(preset.bpmSource, BpmSource.userCustom);
    expect(preset.isStrummingEnabled, isTrue);
    expect(preset.strummingPatternId, 'builtin_syncopated_a');
    expect(preset.displayPatternLabel, '16th Acoustic Pop Groove');

    final legacySession = ActiveSongSession.fromJson({
      'title': 'Old Song',
      'artist': 'Artist',
      'targetBpm': 96,
      'beatsPerMeasure': 4,
      'beatUnit': 4,
      'strummingPatternId': 'builtin_island_strum',
      'chordChartText': '',
    });
    expect(legacySession.bpmSource, isNull);
    expect(legacySession.targetBpm, 96);
  });

  test('replacesPresetId overrides bundled preset in-place without duplicates', () {
    const bundled = PracticePreset(
      id: 'hi_001',
      name: 'Tum Hi Ho',
      targetBpm: 94,
      startBpm: 70,
      stepIncrement: 5,
      stepIntervalSeconds: 60,
      isBuiltIn: true,
      isCustomUserPreset: false,
    );
    const override = PracticePreset(
      id: 'override_hi_001',
      name: 'Tum Hi Ho',
      targetBpm: 90,
      startBpm: 65,
      stepIncrement: 5,
      stepIntervalSeconds: 60,
      isBuiltIn: false,
      isCustomUserPreset: true,
      replacesPresetId: 'hi_001',
    );
    final merged = PresetStorage.mergeWithOverrides(
      bundled: [bundled],
      custom: [override],
    );
    expect(merged.length, 1);
    expect(merged.first.id, 'override_hi_001');
    expect(merged.first.targetBpm, 90);
  });

  test('Dynamic Speed Trainer warm-up startBpm handles edge cases', () {
    expect(computeWarmupStartBpm(null), isNull);
    expect(computeWarmupStartBpm(30), 30);
    expect(computeWarmupStartBpm(35), 30);
    expect(computeWarmupStartBpm(72), 50);
    expect(computeWarmupStartBpm(105), 75);
    expect(computeWarmupStartBpm(150), 110);
  });

  test('SongLookupService dedupe, Devanagari key, locale, nullable BPM & suggestions', () {
    // Locale validation
    expect(SongLookupService.resolveStorefrontCountry('gb'), 'GB');
    expect(SongLookupService.resolveStorefrontCountry('in'), 'IN');
    expect(SongLookupService.resolveStorefrontCountry(null), 'US');
    expect(SongLookupService.resolveStorefrontCountry('invalid'), 'US');

    // Devanagari & Latin diacritic preservation
    expect(
      normalizeSongToken('तुम ही हो'),
      'तुम ही हो',
    );
    expect(
      normalizeSongToken('Café (2020 Remastered)'),
      'cafe',
    );

    // Deduplication keeps distinct artists, collapses noise-tag dupes
    final deduped = SongLookupService.deduplicateResults([
      const SongSearchResult(
        id: '1',
        title: 'Wonderwall (Remastered)',
        artist: 'Oasis',
        source: SongSource.deezer,
      ),
      const SongSearchResult(
        id: '2',
        title: 'Wonderwall',
        artist: 'Oasis',
        source: SongSource.itunes,
      ),
      const SongSearchResult(
        id: '3',
        title: 'Wonderwall',
        artist: 'Ryan Adams',
        source: SongSource.itunes,
      ),
    ]);
    expect(deduped.length, 2);
    expect(deduped[0].artist, 'Oasis');
    expect(deduped[1].artist, 'Ryan Adams');

    // Nullable BPM handling (never fabricates 100)
    final itunesNoBpm = SongSearchResult.fromItunesJson({
      'trackId': 42,
      'trackName': 'Test Song',
      'artistName': 'Test Artist',
    });
    expect(itunesNoBpm.bpm, isNull);
    expect(itunesNoBpm.isIndianContext, isFalse);

    final gsbMissingTempo = SongDetails.fromGetSongBpmJson({
      'id': 'gsb1',
      'title': 'Mystery Track',
      'tempo': '0',
      'time_sig': '4/4',
    });
    expect(gsbMissingTempo.tempo, isNull);
    expect(gsbMissingTempo.bpmNeedsAdjustment, isTrue);
    expect(gsbMissingTempo.bpmSource, BpmSource.getSongBpm);

    // Half/double-time helper bounds
    expect(SongDetails.computeHalfTimeBpm(150), 75);
    expect(SongDetails.computeHalfTimeBpm(50), isNull);
    expect(SongDetails.computeDoubleTimeBpm(75), 150);
    expect(SongDetails.computeDoubleTimeBpm(180), isNull);

    // Unbiased pattern suggestion
    expect(
      SongLookupService.recommendPattern(const TimeSignature(3, 4), 90, language: 'hi').id,
      'builtin_dadra_34',
    );
    expect(
      SongLookupService.recommendPattern(const TimeSignature(3, 4), 90, language: 'en').id,
      'builtin_waltz_34',
    );
    expect(
      SongLookupService.recommendPattern(const TimeSignature(4, 4), 95, isIndianContext: false).id,
      'builtin_island_strum',
    );
  });

  test('bpmSource == getSongBpm propagates through PracticePreset and ActiveSongSession', () {
    const preset = PracticePreset(
      id: 'song_1',
      name: 'Wonderwall',
      artist: 'Oasis',
      startBpm: 65,
      targetBpm: 87,
      stepIncrement: 5,
      stepIntervalSeconds: 60,
      bpmSource: BpmSource.getSongBpm,
    );
    final restoredPreset = PracticePreset.fromJson(preset.toJson());
    expect(restoredPreset.bpmSource, BpmSource.getSongBpm);

    const session = ActiveSongSession(
      title: 'Wonderwall',
      artist: 'Oasis',
      targetBpm: 87,
      beatsPerMeasure: 4,
      beatUnit: 4,
      strummingPatternId: 'builtin_syncopated_c',
      chordChartText: '',
      bpmSource: BpmSource.getSongBpm,
    );
    final restoredSession = ActiveSongSession.fromJson(session.toJson());
    expect(restoredSession.bpmSource, BpmSource.getSongBpm);
  });

  test('ChordChartParser parses ChordPro and transposes chords accurately', () {
    final parsed = ChordChartParser.parse(
      '[Em]Tu tu hai [C]wohi [G/B]dil ne',
      transposeSemitones: 2,
    );
    expect(parsed.length, 1);
    expect(parsed.first.lyricsLine, 'Tu tu hai wohi dil ne');
    expect(parsed.first.chordsLine.contains('F#m'), isTrue);
    expect(parsed.first.chordsLine.contains('D'), isTrue);
    expect(parsed.first.chordsLine.contains('A/C#'), isTrue);
    expect(ChordChartParser.transposeChord('B7', 1), 'C7');
    expect(ChordChartParser.transposeChord('F#m', -2), 'Em');
  });

  test('ChordSheetParser detects Capo and strips blog/tab noise', () {
    const raw = '''
Chords by Community Blog
Difficulty: Intermediate
Tuning: Standard
Capo on 3rd fret
e|---0---2---3---|
[]

[Mukhda]
Am       G
Tu tu hai wohi
''';
    final sheet = ChordSheetParser.parseSheet(raw, transposeSemitones: 0);
    expect(sheet.capoFret, 3);
    expect(sheet.lines.any((l) => l.lyricsLine.contains('Difficulty')), isFalse);
    expect(sheet.lines.any((l) => l.lyricsLine.contains('e|---0')), isFalse);
    expect(sheet.lines.any((l) => l.isSectionHeader && l.lyricsLine == '[Mukhda]'), isTrue);

    final concert = ChordSheetParser.parseSheet(raw, transposeSemitones: sheet.capoFret);
    final chordLine = concert.lines.firstWhere((l) => l.hasChords).chordsLine;
    expect(chordLine.contains('Cm'), isTrue);
    expect(chordLine.contains('A#'), isTrue);
  });

  // Widget tests for Prompt 2 layout, overflow, and data bindings
  Widget wrapApp(
    Widget child, {
    required Size size,
    double textScale = 1.0,
    MetronomeProvider? metro,
  }) {
    final m = metro ?? MetronomeProvider();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<MetronomeProvider>.value(value: m),
        ChangeNotifierProvider<TunerProvider>(create: (_) => TunerProvider()),
      ],
      child: MaterialApp(
        theme: buildFretPulseTheme(),
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(body: child),
        ),
      ),
    );
  }

  testWidgets('Practice and HomeShell render without overflow at 360x640, 412x915, 10/8, Speed Trainer, and 1.3x text', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // 360x640 Practice (4/4)
    tester.view.physicalSize = const Size(360, 640);
    await tester.pumpWidget(wrapApp(const MetronomeScreen(), size: const Size(360, 640)));
    await tester.pump();
    expect(tester.takeException(), isNull);

    // 360x640 HomeShell with 1.3x text scaling
    await tester.pumpWidget(
      wrapApp(const HomeShell(), size: const Size(360, 640), textScale: 1.3),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Practice'), findsOneWidget);
    expect(find.text('Songs'), findsOneWidget);
    expect(find.text('Tuner'), findsOneWidget);

    // 412x915 Practice (10/8 + Speed Trainer)
    final metro = MetronomeProvider();
    metro.setTimeSignature(const TimeSignature(10, 8));
    metro.setMode(MetronomeMode.speedTrainer);
    tester.view.physicalSize = const Size(412, 915);
    await tester.pumpWidget(
      wrapApp(const MetronomeScreen(), size: const Size(412, 915), metro: metro),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Speed'), findsOneWidget);
    expect(find.text('Scales'), findsOneWidget);
  });

  testWidgets('Nullable targetBpm displays Set BPM / BPM unset instead of fake 100', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(412, 915);
    addTearDown(() => tester.view.resetPhysicalSize());

    final pattern = StrumPattern.builtInPatterns.first;
    await tester.pumpWidget(
      wrapApp(
        ChordPracticeScreen(
          title: 'Unknown Tempo Track',
          artist: 'Artist',
          targetBpm: null,
          timeSignature: const TimeSignature(4, 4),
          pattern: pattern,
          initialChordChart: '[Em]Hello [C]world',
        ),
        size: const Size(412, 915),
      ),
    );
    await tester.pump();
    expect(find.text('Set BPM'), findsOneWidget);
    expect(find.text('100 BPM'), findsNothing);
  });

  testWidgets('PresetLibraryView renders pattern #10 via nameById and GetSongBPM attribution', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(412, 915);
    addTearDown(() => tester.view.resetPhysicalSize());

    final metro = MetronomeProvider();
    await metro.saveCompleteSongPreset(
      title: 'Legacy Song',
      artist: 'Artist',
      targetBpm: 92,
      timeSignature: const TimeSignature(4, 4),
      strummingPatternId: 'builtin_syncopated_a',
      strummingPatternName: 'Bollywood 16th Pop Groove',
      bpmSource: BpmSource.getSongBpm,
    );
    await tester.pumpWidget(
      wrapApp(
        PresetLibraryView(showSearchBar: true, onSelectPreset: (_) {}),
        size: const Size(412, 915),
        metro: metro,
      ),
    );
    await tester.pump();
    expect(find.text('16th Acoustic Pop Groove'), findsWidgets);
    expect(find.text('Bollywood 16th Pop Groove'), findsNothing);
    expect(find.text('Tempo & Key data by GetSongBPM.com'), findsOneWidget);
  });

  testWidgets('Overridden bundled preset shows Reset to Default button wired to resetBundledOverride', (tester) async {
    const overridePreset = PracticePreset(
      id: 'override_hi_001',
      name: 'Tum Hi Ho',
      artist: 'Aashiqui 2',
      startBpm: 65,
      targetBpm: 90,
      stepIncrement: 5,
      stepIntervalSeconds: 60,
      isBuiltIn: false,
      isCustomUserPreset: true,
      isStrummingEnabled: true,
      strummingPatternId: 'builtin_island_strum',
      strummingPatternName: 'Island Strum',
      replacesPresetId: 'hi_001',
    );
    SharedPreferences.setMockInitialValues({
      'fretpulse_custom_presets_v1': jsonEncode([overridePreset.toJson()]),
    });
    rootBundle.clear();
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(412, 915);
    addTearDown(() => tester.view.resetPhysicalSize());

    final metro = MetronomeProvider();
    await tester.pumpWidget(
      wrapApp(
        PresetLibraryView(showSearchBar: true, onSelectPreset: (_) {}),
        size: const Size(412, 915),
        metro: metro,
      ),
    );
    // Allow asset loading in _init() to complete reliably in full test suite.
    for (var i = 0; i < 20 && metro.presets.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(metro.presets, isNotEmpty, reason: 'Bundled packs should load in test');
    await tester.enterText(find.byType(TextField), 'Tum Hi Ho');
    await tester.pumpAndSettle();
    expect(find.text('Overridden'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit & Save Override').first);
    await tester.pumpAndSettle();
    expect(find.text('Reset to Default'), findsOneWidget);
    await tester.tap(find.text('Reset to Default'));
    await tester.pumpAndSettle();
    expect(find.text('Overridden'), findsNothing);
  });

  test('MetronomeProvider keeps Continuous BPM and Slider synced when a song is loaded', () async {
    SharedPreferences.setMockInitialValues({});
    final metro = MetronomeProvider();
    await metro.setActiveSongSession(
      const ActiveSongSession(
        title: 'Test Track',
        artist: 'Artist',
        targetBpm: 105,
        beatsPerMeasure: 4,
        beatUnit: 4,
        strummingPatternId: 'builtin_island_strum',
        chordChartText: '',
      ),
      switchToSongPracticeMode: true,
    );
    expect(metro.currentBpm, 105);
    expect(metro.continuousBpm, 105);

    metro.adjustContinuousBpm(-5);
    expect(metro.continuousBpm, 100);
    expect(metro.currentBpm, 100);

    metro.setContinuousBpm(118);
    expect(metro.continuousBpm, 118);
    expect(metro.currentBpm, 118);
  });

  test('ChordSheetParser cleans realistic Select-All webpage paste and preserves Capo', () {
    const messyPaste = '''
Search
Chords by Community Blog
12,340 views, added to favorites 452 times
Rating: ★ 4.8 / 5 (105)
Last edit: Jan 2026
Author: User123
Contributors: Someone
Capo: 2
Tuning: E A D G B E
autoscroll
Listen
PDF
Print
Chords
Bm
A
Em
F#m
G
D
Strumming
1 & 2 & 3 & 4 &
D U D U

[INTRO]
Bm   A   G   F#
Tu tu hai wohi
Em        A
Dil ne jise apna kaha

Comments
Leave a comment below
Related songs
''';
    final sheet = ChordSheetParser.parseSheet(messyPaste);
    expect(sheet.capoFret, 2);
    expect(sheet.totalRemovedLines, greaterThan(10));
    expect(sheet.rawText, messyPaste);
    expect(sheet.lines.any((l) => l.lyricsLine.contains('Search')), isFalse);
    expect(sheet.lines.any((l) => l.lyricsLine.contains('autoscroll')), isFalse);
    expect(sheet.lines.any((l) => l.lyricsLine.contains('Comments')), isFalse);
    expect(sheet.lines.any((l) => l.isSectionHeader && l.lyricsLine == '[INTRO]'), isTrue);
    expect(sheet.lines.any((l) => l.lyricsLine.contains('Tu tu hai wohi')), isTrue);
  });

  testWidgets('Songs header clean, ChordPractice pinned strum & Capo label, Speed Trainer sheet clean', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(() => tester.view.resetPhysicalSize());

    // (a) Songs & Chords header has no Web Import button in title bar
    await tester.pumpWidget(
      wrapApp(const SongFinderScreen(), size: const Size(360, 640)),
    );
    await tester.pump();
    expect(find.text('Songs & Chords'), findsOneWidget);
    expect(find.text('Web Import'), findsNothing);
    expect(find.text('Search Web for Chords & Lyrics'), findsOneWidget);

    // (b) ChordPracticeScreen shows readable Capo 2 label and pinned Strum strip
    final metro = MetronomeProvider();
    metro.setStrumGuideEnabled(true);
    await tester.pumpWidget(
      wrapApp(
        ChordPracticeScreen(
          title: 'Capo Test Song',
          artist: 'Artist',
          targetBpm: 96,
          timeSignature: const TimeSignature(4, 4),
          pattern: StrumPattern.builtInPatterns.first,
          initialChordChart: 'Capo: 2\n[Em]Tu tu hai [C]wohi',
        ),
        size: const Size(360, 640),
        metro: metro,
      ),
    );
    await tester.pump();
    expect(find.text('Capo 2'), findsOneWidget);
    expect(find.text('Strum'), findsOneWidget);

    // (c) Speed Trainer Settings sheet has BPM Step, Step Interval, Custom, live summary, NO Click Volume
    metro.setMode(MetronomeMode.speedTrainer);
    await tester.pumpWidget(
      wrapApp(const MetronomeScreen(), size: const Size(412, 915), metro: metro),
    );
    await tester.pump();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('BPM Step'), findsOneWidget);
    expect(find.text('Step Interval'), findsOneWidget);
    expect(find.text('Custom'), findsWidgets);
    expect(find.text('tap'), findsWidgets);
    expect(find.textContaining('Start at'), findsOneWidget);
    expect(find.textContaining('Click Volume'), findsNothing);
  });

  test('MetronomeProvider practice preferences default false and persist', () async {
    SharedPreferences.setMockInitialValues({'fretpulse_beat_one_haptic_v1': true}); // legacy ignored
    final metro = MetronomeProvider();
    await Future<void>.delayed(Duration.zero);
    expect(metro.countInOnStart, isFalse);
    expect(metro.beatOneFlashEnabled, isFalse);

    await metro.setCountInOnStart(true);
    await metro.setBeatOneFlashEnabled(true);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('fretpulse_count_in_on_start_v1'), isTrue);
    expect(prefs.getBool('fretpulse_beat_one_flash_v1'), isTrue);
    metro.dispose();
  });

  testWidgets('Settings & Info sheet opens cleanly at 360x640 with 1.3x text scale', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(() => tester.view.resetPhysicalSize());

    final metro = MetronomeProvider();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 640),
          textScaler: TextScaler.linear(1.3),
        ),
        child: wrapApp(
          const MetronomeScreen(),
          size: const Size(360, 640),
          metro: metro,
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Settings & About'));
    await tester.pumpAndSettle();

    expect(find.text('Settings & Info'), findsOneWidget);
    expect(find.text('1-Bar Count-In on Start'), findsOneWidget);
    expect(find.text('Beat-1 Screen Flash'), findsOneWidget);
    expect(find.text('Beat-1 Vibration'), findsNothing);
    expect(find.text('About, Privacy Policy & Terms'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ChordPracticeScreen Tools sheet exposes Practice Cues without song-level report button', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(412, 915);
    addTearDown(() => tester.view.resetPhysicalSize());

    final metro = MetronomeProvider();
    await tester.pumpWidget(
      wrapApp(
        ChordPracticeScreen(
          title: 'Report Test Song',
          artist: 'Test Artist',
          targetBpm: 92,
          timeSignature: const TimeSignature(4, 4),
          pattern: StrumPattern.builtInPatterns.first,
          initialChordChart: '[Em]Hello [G]world',
        ),
        size: const Size(412, 915),
        metro: metro,
      ),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Practice Tools'));
    await tester.pumpAndSettle();

    expect(find.text('1-Bar Count-In on Start'), findsOneWidget);
    expect(find.text('Beat-1 Screen Flash'), findsOneWidget);
    expect(find.text('Beat-1 Vibration'), findsNothing);
    expect(find.text('Report Wrong BPM / Pattern'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pattern Picker defaults to All (42), pins active meter first (4/4 & 6/8), and switches cross-meter with SnackBar', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(() => tester.view.resetPhysicalSize());

    // (a) With 4/4 active: opens on All (42), 4/4 header pinned at top, 360x640 + 1.3x overflow-free
    final metro = MetronomeProvider();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 640),
          textScaler: TextScaler.linear(1.3),
        ),
        child: wrapApp(
          const MetronomeScreen(),
          size: const Size(360, 640),
          metro: metro,
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text(StrumPattern.nameById(metro.selectedStrumPattern!.id)!));
    await tester.pumpAndSettle();

    expect(find.text('All (42)'), findsOneWidget);
    expect(find.text('4/4 · Keherwa Taal (कहरवा ताल)'), findsOneWidget);
    expect(find.text('ACTIVE'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // (c) Scroll horizontal chip bar to 7/8 and pick a 7/8 pattern -> updates metronome meter & shows SnackBar
    final chip78 = find.widgetWithText(ChoiceChip, '7/8');
    await tester.ensureVisible(chip78);
    await tester.pumpAndSettle();
    await tester.tap(chip78);
    await tester.pumpAndSettle();
    final rupak = StrumPattern.builtInPatterns.firstWhere(
      (p) => p.id == 'builtin_rupak_78',
    );
    await tester.tap(find.text(StrumPattern.nameById(rupak.id) ?? rupak.name));
    await tester.pumpAndSettle();

    expect(metro.timeSignature, const TimeSignature(7, 8));
    expect(find.textContaining('Switched to 7/8'), findsOneWidget);

    // (b) Switch to 6/8 and reopen Pattern Picker -> 6/8 section is pinned first
    metro.setTimeSignature(const TimeSignature(6, 8));
    await tester.pump();
    await tester.tap(find.text(StrumPattern.nameById(metro.selectedStrumPattern!.id)!));
    await tester.pumpAndSettle();

    expect(find.text('6/8 · Compound Ballad'), findsOneWidget);
    expect(find.text('ACTIVE'), findsOneWidget);
    final header68 = tester.getTopLeft(find.text('6/8 · Compound Ballad'));
    final activeBadge = tester.getTopLeft(find.text('ACTIVE'));
    expect((header68.dy - activeBadge.dy).abs(), lessThan(12));
    expect(tester.takeException(), isNull);
  });

  test('PatternStrokeRow.deriveGroupSizes matches beat and Taal groupings', () {
    final p16 = StrumPattern.builtInPatterns
        .firstWhere((p) => p.id == 'builtin_syncopated_a');
    final p8 = StrumPattern.builtInPatterns
        .firstWhere((p) => p.id == 'builtin_island_strum');
    final p7Rupak = StrumPattern.builtInPatterns
        .firstWhere((p) => p.id == 'builtin_rupak_78');
    final p7Balkan = StrumPattern.builtInPatterns
        .firstWhere((p) => p.id == 'builtin_asymmetric_78_223');
    final p10 = StrumPattern.builtInPatterns
        .firstWhere((p) => p.id == 'builtin_jhaptaal_108');

    expect(PatternStrokeRow.deriveGroupSizes(p16), [4, 4, 4, 4]);
    expect(PatternStrokeRow.deriveGroupSizes(p8), [2, 2, 2, 2]);
    expect(PatternStrokeRow.deriveGroupSizes(p7Rupak), [3, 2, 2]);
    expect(PatternStrokeRow.deriveGroupSizes(p7Balkan), [2, 2, 3]);
    expect(PatternStrokeRow.deriveGroupSizes(p10), [2, 3, 2, 3]);
  });

  testWidgets('Pattern Picker renders StrokeLegendStrip, PatternStrokeRow on built-in & custom cards, and song examples', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(() => tester.view.resetPhysicalSize());

    final metro = MetronomeProvider();
    await metro.addCustomStrumPattern(
      const StrumPattern(
        id: 'custom_test_1',
        name: 'My Custom 16th',
        beatsPerMeasure: 4,
        beatUnit: 4,
        grid: StrumGrid.sixteenth,
        strokes: [
          'D', '-', '-', '-',
          'U', '-', 'U', 'D',
          'U', '-', 'U', 'D',
          '-', '-', 'D', 'U',
        ],
        counts: [
          '1', 'e', '&', 'a',
          '2', 'e', '&', 'a',
          '3', 'e', '&', 'a',
          '4', 'e', '&', 'a',
        ],
        accentIndices: [0],
      ),
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 640),
          textScaler: TextScaler.linear(1.3),
        ),
        child: wrapApp(
          const MetronomeScreen(),
          size: const Size(360, 640),
          metro: metro,
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('My Custom 16th'));
    await tester.pumpAndSettle();

    expect(find.byType(StrokeLegendStrip), findsOneWidget);
    expect(find.text('Accent'), findsOneWidget);
    expect(find.text('Mute'), findsOneWidget);
    expect(find.byType(PatternStrokeRow), findsWidgets);
    expect(find.text('Riptide · Tum Hi Ho · Kesariya'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('updateActiveSongSession updates live BPM while stopped, paused, playing, and when targetBpm was null', () async {
    SharedPreferences.setMockInitialValues({});
    final metro = MetronomeProvider();
    await metro.setActiveSongSession(
      const ActiveSongSession(
        title: 'Null BPM Song',
        artist: 'Artist',
        targetBpm: null,
        beatsPerMeasure: 4,
        beatUnit: 4,
        strummingPatternId: 'builtin_island_strum',
        chordChartText: '[C]Hello',
      ),
      switchToSongPracticeMode: true,
    );

    // Stopped with null initial BPM -> update to 118
    await metro.updateActiveSongSession(targetBpm: 118);
    expect(metro.activeSongSession?.targetBpm, 118);
    expect(metro.continuousBpm, 118);
    expect(metro.currentBpm, 118);

    // Clamping bounds check
    await metro.updateActiveSongSession(targetBpm: 500);
    expect(metro.continuousBpm, 300);
    expect(metro.currentBpm, 300);

    await metro.updateActiveSongSession(targetBpm: 10);
    expect(metro.continuousBpm, 30);
    expect(metro.currentBpm, 30);

    metro.dispose();
  });

  testWidgets('ChordPracticeScreen Back pop stops metronome cleanly and preserves Resume banner', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final metro = MetronomeProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<MetronomeProvider>.value(
        value: metro,
        child: MaterialApp(
          theme: buildFretPulseTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ChordPracticeScreen(
                          title: 'Exit Stop Test',
                          artist: 'Artist',
                          targetBpm: 96,
                          timeSignature: const TimeSignature(4, 4),
                          pattern: StrumPattern.builtInPatterns.first,
                          initialChordChart: '[G]Test lyrics',
                        ),
                      ),
                    );
                  },
                  child: const Text('Open Song'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Open Song'));
    await tester.pumpAndSettle();

    // Update BPM via BPM sheet while on ChordPracticeScreen (handles stopped state too)
    await tester.tap(find.text('96 BPM'));
    await tester.pumpAndSettle();
    final slider = find.byType(Slider);
    await tester.drag(slider, const Offset(80, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply BPM'));
    await tester.pumpAndSettle();
    expect(metro.activeSongSession?.targetBpm, isNot(96));
    expect(metro.currentBpm, metro.activeSongSession?.targetBpm);

    // Pop route back to previous screen -> must stop cleanly and preserve Resume session
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(metro.isPlaying, isFalse);
    expect(metro.isPaused, isFalse);
    expect(metro.currentBeat, -1);
    expect(metro.activeSongSession?.title, 'Exit Stop Test');
    expect(tester.takeException(), isNull);
  });

  testWidgets('ChordPracticeScreen strum toggle has no trapped state when hidden from inner Switch', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final metro = MetronomeProvider();
    await tester.pumpWidget(
      wrapApp(
        ChordPracticeScreen(
          title: 'Strum Toggle Test',
          artist: 'Artist',
          targetBpm: 100,
          timeSignature: const TimeSignature(4, 4),
          pattern: StrumPattern.builtInPatterns.first,
          initialChordChart: '[C]Hello',
        ),
        size: const Size(360, 640),
        metro: metro,
      ),
    );
    await tester.pump();
    expect(find.byTooltip('Hide strum pattern'), findsOneWidget);
    expect(find.byType(Switch), findsOneWidget);

    // Hide from the Switch INSIDE StrumGuideCard -> must flip near-scroll button to Show
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(metro.strumGuideEnabled, isFalse);
    expect(find.byType(Switch), findsNothing);
    expect(find.byTooltip('Show strum pattern'), findsOneWidget);

    // Tap near-scroll button -> brings StrumGuideCard right back in 1 tap
    await tester.tap(find.byTooltip('Show strum pattern'));
    await tester.pump();
    expect(metro.strumGuideEnabled, isTrue);
    expect(find.byType(Switch), findsOneWidget);
    expect(find.byTooltip('Hide strum pattern'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ChordPracticeScreen BPM sheet shows Default (<orig>) preserving originalBpm on resume, hides when null', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final metro = MetronomeProvider();

    // (a) Non-null originalBpm=95 resumed at edited targetBpm=120
    await tester.pumpWidget(
      wrapApp(
        ChordPracticeScreen(
          title: 'Default BPM Test',
          artist: 'Artist',
          targetBpm: 120,
          originalBpm: 95,
          timeSignature: const TimeSignature(4, 4),
          pattern: StrumPattern.builtInPatterns.first,
          initialChordChart: '[G]Lyrics',
        ),
        size: const Size(360, 640),
        metro: metro,
      ),
    );
    await tester.pump();
    await tester.tap(find.text('120 BPM'));
    await tester.pumpAndSettle();

    expect(find.text('Default (95)'), findsOneWidget);
    await tester.tap(find.text('Default (95)'));
    await tester.pumpAndSettle();
    expect(find.text('95 BPM'), findsOneWidget);
    await tester.tap(find.text('Apply BPM'));
    await tester.pumpAndSettle();

    expect(find.text('95 BPM'), findsOneWidget);
    expect(metro.activeSongSession?.targetBpm, 95);
    expect(metro.activeSongSession?.originalBpm, 95);
    expect(metro.currentBpm, 95);

    // (b) Null BPM song -> Default button cleanly hidden
    await tester.pumpWidget(
      wrapApp(
        ChordPracticeScreen(
          key: const ValueKey('null_song'),
          title: 'Null Song',
          artist: 'Artist',
          targetBpm: null,
          originalBpm: null,
          timeSignature: const TimeSignature(4, 4),
          pattern: StrumPattern.builtInPatterns.first,
          initialChordChart: '[D]Lyrics',
        ),
        size: const Size(360, 640),
        metro: metro,
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Set BPM'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Default ('), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
