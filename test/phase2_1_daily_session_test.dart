import 'package:flutter_test/flutter_test.dart';
import 'package:pickstroke/models/daily_routine.dart';
import 'package:pickstroke/models/etude_models.dart';
import 'package:pickstroke/models/scale_definition.dart';
import 'package:pickstroke/providers/etude_provider.dart';
import 'package:pickstroke/screens/etude_practice_screen.dart';
import 'package:pickstroke/services/daily_routine_builder.dart';
import 'package:pickstroke/services/etude_engine.dart';
import 'package:pickstroke/services/etude_generator.dart';
import 'package:pickstroke/services/warmup_generator.dart';
import 'package:pickstroke/theme/fretpulse_theme.dart';
import 'package:pickstroke/widgets/daily_session_sheets.dart';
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

void main() {
  test('WarmupGenerator produces 6 valid, deterministic, zero-overlap drills across maxFret', () {
    expect(WarmupGenerator.catalog.length, 6);
    for (final drill in WarmupGenerator.catalog) {
      for (final maxF in EtudeGenerator.supportedMaxFrets) {
        final a = WarmupGenerator.generate(drillId: drill.id, maxFret: maxF);
        final b = WarmupGenerator.generate(drillId: drill.id, maxFret: maxF);
        expect(a.id, b.id);
        expect(a.notes.length, b.notes.length);
        expect(a.notes.isNotEmpty, isTrue);

        if (drill.id == 'warmup_chromatic_crawl' ||
            drill.id == 'warmup_spider_perm') {
          expect(a.notes.first.fret, 5);
        }

        final byString = <int, List<EtudeNoteEvent>>{};
        for (final n in a.notes) {
          expect(n.string, inInclusiveRange(1, 6));
          expect(n.fret, inInclusiveRange(0, maxF));
          expect(n.finger, inInclusiveRange(0, 4));
          expect(n.midiNote, openStringMidi(n.string) + n.fret);
          byString.putIfAbsent(n.string, () => []).add(n);
        }
        for (final list in byString.values) {
          list.sort((x, y) => x.startBeat.compareTo(y.startBeat));
          for (var i = 0; i < list.length - 1; i++) {
            expect(
              list[i].endBeat,
              lessThanOrEqualTo(list[i + 1].startBeat + 1e-3),
            );
          }
        }
      }
    }
  });

  test('DailyRoutineBuilder enforces exact 2m/30s totals, Breaks toggle, and tiered pools', () {
    expect(DailyRoutineBuilder.suggestionPoolForTier(1).length, 2);
    expect(DailyRoutineBuilder.suggestionPoolForTier(2).length, 4);
    expect(DailyRoutineBuilder.suggestionPoolForTier(3).length, 17);

    final cMajor = ScaleDefinition.byId('major_bilawal');
    final cases = [
      (DailyRoutineDuration.min10, 4, 3, 600, 510),
      (DailyRoutineDuration.min20, 8, 7, 1200, 990),
      (DailyRoutineDuration.min30, 12, 11, 1800, 1470),
    ];

    for (final (dur, workCount, breakCount, withBreaksSec, noBreaksSec) in cases) {
      final plan = DailyRoutineBuilder.build(
        duration: dur,
        rootPitchClass: 0,
        scale: cMajor,
        maxFret: 20,
        tier: 1,
        breaksEnabled: true,
      );
      expect(plan.workBlockCount, workCount);
      expect(plan.breakCount, breakCount);
      expect(plan.totalSeconds, withBreaksSec);
      expect(plan.blocks.last.isBreak, isFalse, reason: 'No trailing break');
      for (final b in plan.workBlocks) {
        expect(b.durationSeconds, lessThanOrEqualTo(150),
            reason: 'No work block > 2:30');
      }

      final noBreaks = DailyRoutineBuilder.withBreaksEnabled(plan, false);
      expect(noBreaks.breakCount, 0);
      expect(noBreaks.workBlockCount, workCount);
      expect(noBreaks.totalSeconds, noBreaksSec);
    }
  });

  test('Pin, Swap, and Shuffle-unlocked preserve pinned blocks accurately', () {
    final cMajor = ScaleDefinition.byId('major_bilawal');
    var plan = DailyRoutineBuilder.build(
      duration: DailyRoutineDuration.min10,
      rootPitchClass: 0,
      scale: cMajor,
      maxFret: 20,
      tier: 3,
      breaksEnabled: true,
    );

    final swapIdx = 2; // 2nd work block (index 2 after 1st break)
    final custom = DailyRoutineBuilder.buildScaleBlock(
      rootPitchClass: 7,
      scale: ScaleDefinition.byId('bhairav_double_harmonic'),
      level: 2,
      maxFret: 20,
      durationSeconds: plan.blocks[swapIdx].durationSeconds,
    );
    plan = DailyRoutineBuilder.replaceBlock(plan, swapIdx, custom);
    plan = DailyRoutineBuilder.togglePin(plan, swapIdx);
    expect(plan.blocks[swapIdx].isPinned, isTrue);

    final shuffled = DailyRoutineBuilder.shuffleUnlocked(plan, seed: 42);
    expect(shuffled.blocks[swapIdx].isPinned, isTrue);
    expect(shuffled.blocks[swapIdx].scaleId, 'bhairav_double_harmonic');
    expect(shuffled.blocks[swapIdx].rootPitchClass, 7);
    expect(shuffled.breakCount, 3);
  });

  test('History rotation avoids yesterday primary and active session persists/restores/clears', () async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime(2026, 12, 23);
    final history = [
      const DailySessionHistoryEntry(
        dateIso: '2026-12-22', // yesterday
        rootPitchClass: 0,
        scaleId: 'major_bilawal',
        label: 'C Major',
      ),
      const DailySessionHistoryEntry(
        dateIso: '2026-12-20', // 3 days ago -> recall candidate
        rootPitchClass: 7,
        scaleId: 'natural_minor_asavari',
        label: 'G Minor',
      ),
    ];

    final plan = DailyRoutineBuilder.build(
      duration: DailyRoutineDuration.min10,
      rootPitchClass: 0,
      scale: ScaleDefinition.byId('major_bilawal'),
      maxFret: 20,
      tier: 1,
      history: history,
      now: now,
    );
    // Avoids yesterday's C Major as primary key+scale
    expect('${plan.rootKey.pitchClass}:${plan.scale.id}', isNot('0:major_bilawal'));
    // Recalls 3-day-old G Minor in final block
    expect(plan.workBlocks.last.rootPitchClass, 7);
    expect(plan.workBlocks.last.scaleId, 'natural_minor_asavari');

    await DailyRoutineBuilder.saveActiveSession(
      plan: plan,
      blockIndex: 2,
      blockElapsedSeconds: 45,
      speedPercent: 30,
    );
    final loaded = await DailyRoutineBuilder.loadActiveSession();
    expect(loaded, isNotNull);
    expect(loaded!.blockIndex, 2);
    expect(loaded.blockElapsedSeconds, 45);
    expect(loaded.speedPercent, 30);

    await DailyRoutineBuilder.clearActiveSession();
    expect(await DailyRoutineBuilder.loadActiveSession(), isNull);
  });

  test('Provider enforces warm-up showNoteNames=false, mid-session controls, and break pause/+15s/skip', () async {
    SharedPreferences.setMockInitialValues({});
    final plan = DailyRoutineBuilder.build(
      duration: DailyRoutineDuration.min10,
      rootPitchClass: 0,
      scale: ScaleDefinition.byId('major_bilawal'),
      maxFret: 20,
      tier: 1,
      breaksEnabled: true,
    );
    final p = EtudeProvider(
      audioBackend: _NoOpBackend(),
      routinePlan: plan,
      initialShowNoteNames: true,
    );
    await p.init();

    // Block 0 is a warm-up -> defaults showNoteNames = false
    expect(p.currentRoutineBlock!.kind.isDrill, isTrue);
    expect(p.showNoteNames, isFalse);

    // +1 min extends current block
    final beforeDur = p.currentRoutineBlock!.durationSeconds;
    p.extendCurrentBlockBy(60);
    expect(p.currentRoutineBlock!.durationSeconds, beforeDur + 60);

    // Skip into 30s break
    p.skipToNextRoutineBlock();
    expect(p.isInBreak, isTrue);
    expect(p.breakRemainingSeconds, 30);
    p.extendBreakBy(15);
    expect(p.breakRemainingSeconds, 45);
    p.toggleBreakPause();
    expect(p.isBreakPaused, isTrue);

    // Skip break -> Block 2 (scale block -> restores global showNoteNames = true)
    p.skipBreak(autoStartNext: false);
    expect(p.isInBreak, isFalse);
    expect(p.showNoteNames, isTrue);

    // Prev block jumps back to Block 0 (skips break divider)
    p.prevRoutineBlock();
    expect(p.routineBlockIndex, 0);

    await p.endRoutineEarly();
    expect(await DailyRoutineBuilder.loadActiveSession(), isNull);
    p.dispose();
  });

  testWidgets('Preview Sheet & Break Overlay render overflow-free across 360x640, 412x915, 640x360, 915x412 (1.3x)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final cMajor = ScaleDefinition.byId('major_bilawal');

    // Preview Sheet portrait overflow check
    for (final sz in [const Size(360, 640), const Size(412, 915)]) {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = sz;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: sz, textScaler: const TextScaler.linear(1.3)),
          child: MaterialApp(
            theme: buildFretPulseTheme(),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showDailySessionPreviewSheet(
                      ctx,
                      duration: DailyRoutineDuration.min10,
                      initialRootPitchClass: 0,
                      initialScale: cMajor,
                      initialTier: 1,
                      maxFret: 20,
                      history: const [],
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Daily Session Builder'), findsOneWidget);
      expect(find.text('10:00'), findsOneWidget);
      expect(find.text('Breaks: 30s'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      nav.pop();
      await tester.pumpAndSettle();
    }

    // Break Overlay landscape overflow check
    final plan = DailyRoutineBuilder.build(
      duration: DailyRoutineDuration.min10,
      rootPitchClass: 0,
      scale: cMajor,
      maxFret: 20,
      breaksEnabled: true,
    );
    for (final sz in [const Size(640, 360), const Size(915, 412)]) {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = sz;
      addTearDown(() => tester.view.resetPhysicalSize());

      final p = EtudeProvider(
        audioBackend: _NoOpBackend(),
        routinePlan: plan,
        initialRoutineBlockIndex: 1, // break block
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
      expect(find.text('30s Reset Break'), findsOneWidget);
      expect(find.text('Skip Break'), findsOneWidget);
      expect(find.text('+15s'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      p.dispose();
    }
  });
}
