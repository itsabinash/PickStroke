import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pickstroke/models/daily_routine.dart';
import 'package:pickstroke/models/etude_models.dart';
import 'package:pickstroke/models/scale_definition.dart';
import 'package:pickstroke/providers/etude_provider.dart';
import 'package:pickstroke/screens/etude_practice_screen.dart';
import 'package:pickstroke/services/daily_routine_builder.dart';
import 'package:pickstroke/services/etude_engine.dart';
import 'package:pickstroke/services/etude_generator.dart';
import 'package:pickstroke/theme/fretpulse_theme.dart';
import 'package:pickstroke/widgets/scales_hub_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoOpBackend implements EtudeAudioBackend {
  @override
  Future<void> init() async {}
  @override
  Future<void> playClick({required bool isAccent}) async {}
  @override
  Future<void> stopClicks() async {}
  @override
  Future<void> dispose() async {}
}

Etude _loadCuratedOdyssey() {
  final raw = File('assets/data/etudes/c_major_odyssey.json').readAsStringSync();
  return Etude.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}

void main() {
  test('ScaleDefinition catalog has 17 unique formulas including all 10 Hindustani Thaats', () {
    expect(ScaleDefinition.catalog.length, 17);
    final formulas = ScaleDefinition.catalog
        .map((s) => s.intervals.join(','))
        .toSet();
    expect(formulas.length, 17, reason: 'No duplicate semitone formulas allowed');

    final thaats = ScaleDefinition.allThaats;
    expect(thaats.length, 10, reason: 'All 10 Hindustani Thaats must be present');
    for (final t in thaats) {
      expect(t.thaatDevanagari, isNotNull);
      expect(t.thaatDevanagari!.isNotEmpty, isTrue);
    }
  });

  test('Degree-aware note speller handles mixed Thaats & major keys cleanly (no octave digits)', () {
    List<String> spellScale(String scaleId, int rootPc) {
      final scale = ScaleDefinition.byId(scaleId);
      return scale.intervals
          .map((i) => scale.spellMidiNote(60 + rootPc + i, rootPc))
          .toList();
    }

    expect(spellScale('major_bilawal', 0), ['C', 'D', 'E', 'F', 'G', 'A', 'B']);
    expect(spellScale('major_bilawal', 7), ['G', 'A', 'B', 'C', 'D', 'E', 'F#']);
    expect(spellScale('major_bilawal', 5), ['F', 'G', 'A', 'Bb', 'C', 'D', 'E']);
    expect(spellScale('marwa_thaat', 0), ['C', 'Db', 'E', 'F#', 'G', 'A', 'B']);
    expect(spellScale('purvi_thaat', 0), ['C', 'Db', 'E', 'F#', 'G', 'Ab', 'B']);
    expect(spellScale('todi_thaat', 0), ['C', 'Db', 'Eb', 'F#', 'G', 'Ab', 'B']);
    expect(
      spellScale('bhairav_double_harmonic', 0),
      ['C', 'Db', 'E', 'F', 'G', 'Ab', 'B'],
    );
    // Zero octave digits anywhere
    for (final s in ScaleDefinition.catalog) {
      for (final i in s.intervals) {
        expect(RegExp(r'\d').hasMatch(s.spellMidiNote(60 + i, 0)), isFalse);
      }
    }
  });

  test('612-etude matrix: 17 scales x 12 keys x 3 levels valid, deterministic & zero-overlap', () {
    final curated = _loadCuratedOdyssey();
    var count = 0;

    for (final scale in ScaleDefinition.catalog) {
      for (final key in RootKey.all) {
        final pcs = scale.pitchClassesForRoot(key.pitchClass);
        for (final level in [1, 2, 3]) {
          final etude = EtudeGenerator.generate(
            rootPitchClass: key.pitchClass,
            scale: scale,
            level: level,
            maxFret: 20,
            curatedCMajorOdyssey: curated,
          );
          count++;

          final expectedBars = level == 1 ? 16 : (level == 2 ? 24 : 32);
          final expectedMvts = level == 1 ? 2 : (level == 2 ? 3 : 4);
          expect(etude.totalBars, expectedBars);
          expect(etude.movements.length, expectedMvts);

          // Flagship check: C Major L3 @ maxFret 20 returns curated JSON directly
          if (key.pitchClass == 0 && scale.id == 'major_bilawal' && level == 3) {
            expect(identical(etude, curated), isTrue);
          }

          final byString = <int, List<EtudeNoteEvent>>{};
          for (final n in etude.notes) {
            expect(n.string, inInclusiveRange(1, 6));
            expect(n.fret, inInclusiveRange(0, 20));
            expect(n.midiNote, openStringMidi(n.string) + n.fret);
            expect(pcs.contains(n.midiNote % 12), isTrue);
            expect(n.fret == 0 ? n.finger == 0 : (n.finger >= 1 && n.finger <= 4), isTrue);
            byString.putIfAbsent(n.string, () => []).add(n);
          }
          for (final list in byString.values) {
            list.sort((a, b) => a.startBeat.compareTo(b.startBeat));
            for (var i = 0; i < list.length - 1; i++) {
              expect(
                list[i].endBeat,
                lessThanOrEqualTo(list[i + 1].startBeat + 1e-3),
              );
            }
          }
        }
      }
    }
    expect(count, 612);

    // Determinism & maxFret safety across 15 / 20 / 22 / 24
    final gMajor = ScaleDefinition.byId('major_bilawal');
    for (final maxF in EtudeGenerator.supportedMaxFrets) {
      final a = EtudeGenerator.generate(
        rootPitchClass: 7,
        scale: gMajor,
        level: 3,
        maxFret: maxF,
      );
      final b = EtudeGenerator.generate(
        rootPitchClass: 7,
        scale: gMajor,
        level: 3,
        maxFret: maxF,
      );
      expect(a.id, b.id);
      expect(a.notes.length, b.notes.length);
      expect(a.notes.every((n) => n.fret <= maxF), isTrue);
    }
  });

  test('DailyRoutineBuilder builds 10/20/30-min plans with warm-up below personal best & clean block transitions', () async {
    SharedPreferences.setMockInitialValues({});
    final scale = ScaleDefinition.byId('dorian_kafi');
    final plan10 = DailyRoutineBuilder.build(
      duration: DailyRoutineDuration.min10,
      rootPitchClass: 9, // A
      scale: scale,
      maxFret: 20,
      savedBestPercentByMovement: {'mvt_1_foundation': 70},
    );
    expect(plan10.workBlockCount, 4);
    expect(plan10.breakCount, 3);
    expect(plan10.totalSeconds, 600);
    expect(plan10.blocks.first.startSpeedPercent, 35); // chromatic crawl warm-up
    expect(plan10.workBlocks[1].startSpeedPercent, 60); // scale block: best 70 - 10

    final plan20 = DailyRoutineBuilder.build(
      duration: DailyRoutineDuration.min20,
      rootPitchClass: 9,
      scale: scale,
      maxFret: 20,
    );
    expect(plan20.workBlockCount, 8);
    expect(plan20.breakCount, 7);
    expect(plan20.totalSeconds, 1200);

    final plan30 = DailyRoutineBuilder.build(
      duration: DailyRoutineDuration.min30,
      rootPitchClass: 9,
      scale: scale,
      maxFret: 20,
    );
    expect(plan30.workBlockCount, 12);
    expect(plan30.breakCount, 11);
    expect(plan30.totalSeconds, 1800);

    // Block transition happens cleanly at barline, never mid-bar
    final p = EtudeProvider(audioBackend: _NoOpBackend(), routinePlan: plan10);
    await p.init();
    expect(p.routineBlockIndex, 0);
    final dur0 = p.currentRoutineBlock!.durationSeconds.toDouble();
    p.tickRoutineClock(dur0); // timer hits 0:00
    expect(p.routineBlockIndex, 0); // waits for barline!
    p.advanceToBeat(4.0, fireClicks: true); // crosses barline -> enters break!
    expect(p.routineBlockIndex, 1);
    expect(p.isInBreak, isTrue);

    // Skip break -> Block 2 work
    p.skipBreak(autoStartNext: false);
    expect(p.isInBreak, isFalse);
    expect(p.routineBlockIndex, 2);
    // Advance to final block and skip -> Session Complete
    while (!p.routineComplete) {
      p.skipToNextRoutineBlock();
    }
    expect(p.routineComplete, isTrue);
    p.dispose();
  });

  testWidgets('ScalesHubView & grouped Scale/Thaat picker render overflow-free at 360x640 & 412x915 (1.3x)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    for (final sz in [const Size(360, 640), const Size(412, 915)]) {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = sz;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: sz, textScaler: const TextScaler.linear(1.3)),
          child: MaterialApp(
            theme: buildFretPulseTheme(),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: ScalesHubView(onStartOdyssey: (_) {}),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('DAILY SESSION BUILDER'), findsOneWidget);
      expect(find.text('10 min'), findsOneWidget);
      expect(find.text('20 min'), findsOneWidget);
      expect(find.text('30 min'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Open Scale/Thaat picker sheet
      await tester.tap(find.textContaining('Major (Ionian)'));
      await tester.pumpAndSettle();
      expect(find.text('Scales & Hindustani Thaats (17)'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      nav.pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Synchronous generated launch (A Dorian L2 @ 15%) & Daily Routine mode render cleanly at 640x360 & 915x412 (1.3x)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final plan = DailyRoutineBuilder.build(
      duration: DailyRoutineDuration.min10,
      rootPitchClass: 9,
      scale: ScaleDefinition.byId('dorian_kafi'),
      maxFret: 20,
    );

    for (final sz in [const Size(640, 360), const Size(915, 412)]) {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = sz;
      addTearDown(() => tester.view.resetPhysicalSize());

      final p = EtudeProvider(
        audioBackend: _NoOpBackend(),
        routinePlan: plan,
      );
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: sz, textScaler: const TextScaler.linear(1.3)),
          child: MaterialApp(
            theme: buildFretPulseTheme(),
            home: EtudePracticeScreen(provider: p),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Block 1/4'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      p.dispose();
    }
  });
}
