import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/daily_routine.dart';
import '../models/etude_models.dart';
import '../models/scale_definition.dart';
import 'etude_generator.dart';
import 'warmup_generator.dart';

/// Builds flexible, evidence-grounded daily guitar session plans with:
/// - Finger-independence warm-up & agility drills
/// - Tiered scale suggestion pools (L1 Foundations, L2 Pentatonics/Blues, L3 Full)
/// - 2-minute work blocks + optional 30-second reset breaks (no work block > 2:30)
/// - Local 14-day rotation history (`daily_session_history_v1`)
/// - Full pin/lock, swap, and shuffle-unlocked freedom
class DailyRoutineBuilder {
  const DailyRoutineBuilder._();

  static const String historyPrefsKey = 'daily_session_history_v1';
  static const String activeSessionPrefsKey = 'active_daily_session_v1';
  static const int breakDurationSeconds = 30;
  static const int maxHistoryEntries = 42; // ~14 days × 3 entries/day

  static const List<int> l1Keys = [0, 7, 2, 9, 4, 5]; // C, G, D, A, E, F
  static const List<String> l1ScaleIds = [
    'major_bilawal',
    'natural_minor_asavari',
  ];
  static const List<String> l2ScaleIds = [
    'major_pentatonic',
    'minor_pentatonic',
    'minor_blues',
    'major_blues',
  ];

  static const List<String> breakErgonomicCues = [
    'Drop your shoulders and shake out both wrists gently.',
    'Soften your jaw and take two slow nasal breaths.',
    'Rest your thumb off the back of the neck for a moment.',
    'Blink and focus across the room to rest your eyes.',
    'Roll your fretting fingertips lightly against your palm.',
    'Check pick grip — keep just enough hold to glide smoothly.',
  ];

  static List<int> workDurationsFor(DailyRoutineDuration duration) {
    switch (duration) {
      case DailyRoutineDuration.min10:
        // 4 work = 510s (8:30) + 3×30s = 600s (10:00)
        return const [120, 135, 135, 120];
      case DailyRoutineDuration.min20:
        // 8 work = 990s (16:30) + 7×30s = 1200s (20:00)
        return const [120, 120, 120, 120, 120, 120, 120, 150];
      case DailyRoutineDuration.min30:
        // 12 work = 1470s (24:30) + 11×30s = 1800s (30:00)
        return const [120, 120, 120, 120, 120, 120, 120, 120, 120, 130, 130, 130];
    }
  }

  /// Tiered suggestion pool (suggestions only — swapping always exposes all 17×12).
  static List<ScaleDefinition> suggestionPoolForTier(int tier) {
    switch (tier.clamp(1, 3)) {
      case 1:
        return l1ScaleIds.map(ScaleDefinition.byId).toList(growable: false);
      case 2:
        return l2ScaleIds.map(ScaleDefinition.byId).toList(growable: false);
      default:
        return List<ScaleDefinition>.unmodifiable(ScaleDefinition.catalog);
    }
  }

  static List<int> keyPoolForTier(int tier) {
    if (tier <= 1) return l1Keys;
    return RootKey.all.map((k) => k.pitchClass).toList(growable: false);
  }

  static int _warmupPercent(int defaultPct, int? savedBestPct) {
    if (savedBestPct == null || savedBestPct <= 0) {
      return defaultPct.clamp(10, 100);
    }
    final target = ((savedBestPct - 10) / 5).round() * 5;
    return target.clamp(20, 100);
  }

  static String todayIso([DateTime? now]) {
    final d = now ?? DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  static int _daysBetweenIso(String olderIso, String todayIsoStr) {
    final a = DateTime.tryParse(olderIso);
    final b = DateTime.tryParse(todayIsoStr);
    if (a == null || b == null) return 999;
    return b.difference(a).inDays;
  }

  static DailyRoutinePlan build({
    required DailyRoutineDuration duration,
    required int rootPitchClass,
    required ScaleDefinition scale,
    required int maxFret,
    int tier = 1,
    bool breaksEnabled = true,
    Etude? curatedCMajorOdyssey,
    Map<String, int> savedBestPercentByMovement = const {},
    List<DailySessionHistoryEntry> history = const [],
    DateTime? now,
    int? seed,
  }) {
    final clampedTier = tier.clamp(1, 3);
    final rng = seed != null ? Random(seed) : null;
    final today = todayIso(now);

    final tierScales = suggestionPoolForTier(clampedTier);
    final tierKeys = keyPoolForTier(clampedTier);

    // Avoid yesterday's primary (key, scaleId) if another choice exists.
    final yesterdayKeys = history
        .where((h) => _daysBetweenIso(h.dateIso, today) == 1)
        .map((h) => '${h.rootPitchClass}:${h.scaleId}')
        .toSet();

    // Recall candidate from 2–5 days ago (spaced repetition).
    DailySessionHistoryEntry? recallCandidate;
    for (final h in history.reversed) {
      final days = _daysBetweenIso(h.dateIso, today);
      if (days >= 2 && days <= 5) {
        recallCandidate = h;
        break;
      }
    }

    // Pick primary (rootKey, scale) respecting user selection unless it matches
    // yesterday on a fresh rotation with a seed.
    var primaryScale = tierScales.any((s) => s.id == scale.id)
        ? scale
        : tierScales.first;
    var primaryRootPc =
        tierKeys.contains(rootPitchClass) ? rootPitchClass : tierKeys.first;

    if (rng != null && tierScales.length > 1) {
      final poolPairs = <({int pc, ScaleDefinition s})>[];
      for (final s in tierScales) {
        for (final pc in tierKeys) {
          if (!yesterdayKeys.contains('$pc:${s.id}')) {
            poolPairs.add((pc: pc, s: s));
          }
        }
      }
      if (poolPairs.isNotEmpty) {
        final pick = poolPairs[rng.nextInt(poolPairs.length)];
        primaryRootPc = pick.pc;
        primaryScale = pick.s;
      }
    } else if (yesterdayKeys.contains('$primaryRootPc:${primaryScale.id}')) {
      // Gently rotate to a different key in the tier pool.
      final altPc = tierKeys.firstWhere(
        (pc) => !yesterdayKeys.contains('$pc:${primaryScale.id}'),
        orElse: () => primaryRootPc,
      );
      primaryRootPc = altPc;
    }

    // Secondary contrast scale for interleaved practice.
    final secondaryScale = tierScales.firstWhere(
      (s) => s.id != primaryScale.id,
      orElse: () => primaryScale,
    );
    final secondaryRootPc = tierKeys[(tierKeys.indexOf(primaryRootPc) + 1) %
        tierKeys.length];

    final recallScale = recallCandidate != null
        ? ScaleDefinition.byId(recallCandidate.scaleId)
        : secondaryScale;
    final recallRootPc = recallCandidate?.rootPitchClass ?? secondaryRootPc;

    int bestForEtude(Etude e) {
      var best = 0;
      for (final m in e.movements) {
        final v = savedBestPercentByMovement[m.id] ?? 0;
        if (v > best) best = v;
      }
      return best;
    }

    DailyRoutineBlock makeWarmupBlock({
      required String drillId,
      required int durationSec,
      required DailyRoutineBlockKind kind,
      required String whyCue,
    }) {
      final def = WarmupGenerator.byId(drillId);
      final etude = WarmupGenerator.generate(drillId: def.id, maxFret: maxFret);
      return DailyRoutineBlock(
        index: 0,
        label: '${def.shortLabel} (${def.patternLabel})',
        durationSeconds: durationSec,
        level: 1,
        kind: kind,
        etude: etude,
        startSpeedPercent: _warmupPercent(
          def.defaultStartPercent,
          bestForEtude(etude),
        ),
        autoRamp: true,
        whyCue: whyCue,
        defaultShowNoteNames: false,
        warmupDrillId: def.id,
      );
    }

    DailyRoutineBlock makeScaleBlock({
      required int pc,
      required ScaleDefinition s,
      required int level,
      required int durationSec,
      required DailyRoutineBlockKind kind,
      required String labelSuffix,
      required String whyCue,
      bool autoRamp = true,
    }) {
      final rk = RootKey.byPitchClass(pc);
      final etude = EtudeGenerator.generate(
        rootPitchClass: pc,
        scale: s,
        level: level,
        maxFret: maxFret,
        curatedCMajorOdyssey: curatedCMajorOdyssey,
      );
      final shortScale = s.shortName(ScaleLabelMode.both);
      return DailyRoutineBlock(
        index: 0,
        label: '${rk.label} $shortScale · $labelSuffix',
        durationSeconds: durationSec,
        level: level,
        kind: kind,
        etude: etude,
        startSpeedPercent: _warmupPercent(
          etude.defaultStartPercent,
          bestForEtude(etude),
        ),
        autoRamp: autoRamp,
        whyCue: whyCue,
        defaultShowNoteNames: true,
        scaleId: s.id,
        rootPitchClass: pc,
      );
    }

    final durs = workDurationsFor(duration);
    final workBlocks = <DailyRoutineBlock>[];
    final warmupDrills = WarmupGenerator.catalog;
    final openDrill = warmupDrills[0];
    final crawlDrill = warmupDrills[1];
    final spiderDrill = warmupDrills[2];
    final revDrill = warmupDrills[3];
    final skipDrill = warmupDrills[4];
    final stretchDrill = warmupDrills[5];

    if (duration == DailyRoutineDuration.min10) {
      // 4 work blocks: Warm-up → Primary → Interleaved → Recall
      workBlocks.add(makeWarmupBlock(
        drillId: (rng != null && rng.nextBool()) ? openDrill.id : crawlDrill.id,
        durationSec: durs[0],
        kind: DailyRoutineBlockKind.warmUp,
        whyCue: 'Wake up both hands gently before scale shifting.',
      ));
      workBlocks.add(makeScaleBlock(
        pc: primaryRootPc,
        s: primaryScale,
        level: clampedTier == 3 ? 2 : 1,
        durationSec: durs[1],
        kind: DailyRoutineBlockKind.scale,
        labelSuffix: 'Focus',
        whyCue: 'Clean tone & steady pulse on your primary scale.',
      ));
      workBlocks.add(makeScaleBlock(
        pc: secondaryRootPc,
        s: secondaryScale,
        level: 1,
        durationSec: durs[2],
        kind: DailyRoutineBlockKind.interleaved,
        labelSuffix: 'Contrast',
        whyCue: 'Switching shapes forces active fretboard recall.',
      ));
      workBlocks.add(makeScaleBlock(
        pc: recallRootPc,
        s: recallScale,
        level: 1,
        durationSec: durs[3],
        kind: DailyRoutineBlockKind.recall,
        labelSuffix: 'Recall',
        whyCue: 'Short, calm pass to lock in muscle memory.',
        autoRamp: false,
      ));
    } else if (duration == DailyRoutineDuration.min20) {
      // 8 work blocks
      workBlocks.add(makeWarmupBlock(
        drillId: openDrill.id,
        durationSec: durs[0],
        kind: DailyRoutineBlockKind.warmUp,
        whyCue: 'Sync alternate picking ↓ ↑ with zero left-hand tension.',
      ));
      workBlocks.add(makeWarmupBlock(
        drillId: crawlDrill.id,
        durationSec: durs[1],
        kind: DailyRoutineBlockKind.warmUp,
        whyCue: 'Build even fingertip timing from Fret 5 upward.',
      ));
      workBlocks.add(makeScaleBlock(
        pc: primaryRootPc,
        s: primaryScale,
        level: 1,
        durationSec: durs[2],
        kind: DailyRoutineBlockKind.scale,
        labelSuffix: 'L1',
        whyCue: 'Anchor home boxes cleanly before stepping faster.',
      ));
      workBlocks.add(makeScaleBlock(
        pc: primaryRootPc,
        s: primaryScale,
        level: clampedTier >= 2 ? 2 : 1,
        durationSec: durs[3],
        kind: DailyRoutineBlockKind.scale,
        labelSuffix: 'Flow',
        whyCue: 'Connect positions with smooth shift preparation.',
      ));
      workBlocks.add(makeWarmupBlock(
        drillId: spiderDrill.id,
        durationSec: durs[4],
        kind: DailyRoutineBlockKind.agility,
        whyCue: 'Independent finger lifts prevent collapsed knuckles.',
      ));
      workBlocks.add(makeScaleBlock(
        pc: secondaryRootPc,
        s: secondaryScale,
        level: 1,
        durationSec: durs[5],
        kind: DailyRoutineBlockKind.interleaved,
        labelSuffix: 'Contrast',
        whyCue: 'Brief switch boosts long-term retention over rote loops.',
      ));
      workBlocks.add(makeScaleBlock(
        pc: primaryRootPc,
        s: primaryScale,
        level: clampedTier == 3 ? 3 : 2,
        durationSec: durs[6],
        kind: DailyRoutineBlockKind.scale,
        labelSuffix: clampedTier == 3 ? 'Full' : 'Push',
        whyCue: 'Explore the wider neck zone at a controlled pace.',
      ));
      workBlocks.add(makeScaleBlock(
        pc: recallRootPc,
        s: recallScale,
        level: 1,
        durationSec: durs[7],
        kind: DailyRoutineBlockKind.recall,
        labelSuffix: 'Recall',
        whyCue: 'End relaxed — consolidate clean articulation.',
        autoRamp: false,
      ));
    } else {
      // 12 work blocks (30 min)
      workBlocks.add(makeWarmupBlock(
        drillId: openDrill.id,
        durationSec: durs[0],
        kind: DailyRoutineBlockKind.warmUp,
        whyCue: 'Center right-hand timing before fretting.',
      ));
      workBlocks.add(makeWarmupBlock(
        drillId: crawlDrill.id,
        durationSec: durs[1],
        kind: DailyRoutineBlockKind.warmUp,
        whyCue: 'Even fretting pressure across all 6 strings.',
      ));
      workBlocks.add(makeScaleBlock(
        pc: primaryRootPc,
        s: primaryScale,
        level: 1,
        durationSec: durs[2],
        kind: DailyRoutineBlockKind.scale,
        labelSuffix: 'L1',
        whyCue: 'Establish clean posture and box landmarks.',
      ));
      workBlocks.add(makeScaleBlock(
        pc: primaryRootPc,
        s: primaryScale,
        level: 2,
        durationSec: durs[3],
        kind: DailyRoutineBlockKind.scale,
        labelSuffix: 'L2 Flow',
        whyCue: 'Triplet momentum and smooth position shifts.',
      ));
      workBlocks.add(makeWarmupBlock(
        drillId: spiderDrill.id,
        durationSec: durs[4],
        kind: DailyRoutineBlockKind.agility,
        whyCue: 'Crisp alternating finger independence.',
      ));
      workBlocks.add(makeScaleBlock(
        pc: secondaryRootPc,
        s: secondaryScale,
        level: 1,
        durationSec: durs[5],
        kind: DailyRoutineBlockKind.interleaved,
        labelSuffix: 'Contrast',
        whyCue: 'Switch tonal color to keep ears and fingers engaged.',
      ));
      workBlocks.add(makeWarmupBlock(
        drillId: revDrill.id,
        durationSec: durs[6],
        kind: DailyRoutineBlockKind.agility,
        whyCue: 'Strengthen pinky-led descending control.',
      ));
      workBlocks.add(makeScaleBlock(
        pc: primaryRootPc,
        s: primaryScale,
        level: clampedTier == 3 ? 3 : 2,
        durationSec: durs[7],
        kind: DailyRoutineBlockKind.scale,
        labelSuffix: clampedTier == 3 ? 'L3 Full' : 'Flow',
        whyCue: 'Full-neck fluency with light fretting pressure.',
      ));
      workBlocks.add(makeWarmupBlock(
        drillId: skipDrill.id,
        durationSec: durs[8],
        kind: DailyRoutineBlockKind.agility,
        whyCue: 'Accurate pick jumps across non-adjacent strings.',
      ));
      workBlocks.add(makeScaleBlock(
        pc: recallRootPc,
        s: recallScale,
        level: 1,
        durationSec: durs[9],
        kind: DailyRoutineBlockKind.recall,
        labelSuffix: 'Spaced Recall',
        whyCue: 'Revisit a recent scale to reinforce memory.',
      ));
      workBlocks.add(makeWarmupBlock(
        drillId: stretchDrill.id,
        durationSec: durs[10],
        kind: DailyRoutineBlockKind.agility,
        whyCue: 'Gentle wide span from Fret 5 — stop if tense.',
        // Keep auto-ramp calm
      ));
      workBlocks.add(makeScaleBlock(
        pc: primaryRootPc,
        s: primaryScale,
        level: clampedTier == 3 ? 3 : 2,
        durationSec: durs[11],
        kind: DailyRoutineBlockKind.recall,
        labelSuffix: 'Calm Finish',
        whyCue: 'Close cleanly with zero rushing and relaxed breath.',
        autoRamp: false,
      ));
    }

    final assembled = _assembleWithBreaks(workBlocks, breaksEnabled);
    return DailyRoutinePlan(
      duration: duration,
      tier: clampedTier,
      breaksEnabled: breaksEnabled,
      rootKey: RootKey.byPitchClass(primaryRootPc),
      scale: primaryScale,
      maxFret: maxFret,
      blocks: assembled,
    );
  }

  /// Inserts 30s break dividers strictly between work blocks (never trailing).
  static List<DailyRoutineBlock> _assembleWithBreaks(
    List<DailyRoutineBlock> workBlocks,
    bool breaksEnabled,
  ) {
    final out = <DailyRoutineBlock>[];
    for (var i = 0; i < workBlocks.length; i++) {
      out.add(workBlocks[i].copyWith(index: out.length));
      if (breaksEnabled && i < workBlocks.length - 1) {
        out.add(
          DailyRoutineBlock(
            index: out.length,
            label: '30s Reset',
            durationSeconds: breakDurationSeconds,
            level: 1,
            kind: DailyRoutineBlockKind.breakRest,
            etude: null,
            startSpeedPercent: 25,
            autoRamp: false,
            whyCue: breakErgonomicCues[i % breakErgonomicCues.length],
            defaultShowNoteNames: false,
          ),
        );
      }
    }
    return out;
  }

  /// Toggles 30s breaks ON/OFF without losing pinned or swapped work blocks.
  static DailyRoutinePlan withBreaksEnabled(
    DailyRoutinePlan plan,
    bool breaksEnabled,
  ) {
    final work = plan.workBlocks;
    return plan.copyWith(
      breaksEnabled: breaksEnabled,
      blocks: _assembleWithBreaks(work, breaksEnabled),
    );
  }

  /// Replaces a single block at [blockIndex] cleanly while keeping its slot duration.
  static DailyRoutinePlan replaceBlock(
    DailyRoutinePlan plan,
    int blockIndex,
    DailyRoutineBlock replacement,
  ) {
    if (blockIndex < 0 || blockIndex >= plan.blocks.length) return plan;
    final list = List<DailyRoutineBlock>.from(plan.blocks);
    final old = list[blockIndex];
    list[blockIndex] = replacement.copyWith(
      index: blockIndex,
      durationSeconds: old.durationSeconds,
      isPinned: old.isPinned,
    );
    return plan.copyWith(blocks: list);
  }

  /// Toggles pin/lock on a work block.
  static DailyRoutinePlan togglePin(DailyRoutinePlan plan, int blockIndex) {
    if (blockIndex < 0 || blockIndex >= plan.blocks.length) return plan;
    final b = plan.blocks[blockIndex];
    if (b.isBreak) return plan;
    final list = List<DailyRoutineBlock>.from(plan.blocks);
    list[blockIndex] = b.copyWith(isPinned: !b.isPinned);
    return plan.copyWith(blocks: list);
  }

  /// Shuffles/re-rolls ONLY unlocked work blocks, keeping pinned blocks untouched.
  static DailyRoutinePlan shuffleUnlocked(
    DailyRoutinePlan plan, {
    Etude? curatedCMajorOdyssey,
    int? seed,
  }) {
    final rng = seed != null ? Random(seed) : Random();
    final tierScales = suggestionPoolForTier(plan.tier);
    final tierKeys = keyPoolForTier(plan.tier);
    final work = List<DailyRoutineBlock>.from(plan.workBlocks);

    for (var i = 0; i < work.length; i++) {
      final b = work[i];
      if (b.isPinned) continue;
      if (b.kind.isDrill) {
        final drills = WarmupGenerator.catalog;
        final pick = drills[rng.nextInt(drills.length)];
        final etude = WarmupGenerator.generate(
          drillId: pick.id,
          maxFret: plan.maxFret,
        );
        work[i] = b.copyWith(
          label: '${pick.shortLabel} (${pick.patternLabel})',
          etude: etude,
          startSpeedPercent: pick.defaultStartPercent,
          whyCue: pick.focusCue,
          defaultShowNoteNames: false,
          warmupDrillId: pick.id,
          clearScaleId: true,
          clearRootPitchClass: true,
        );
      } else {
        final s = tierScales[rng.nextInt(tierScales.length)];
        final pc = tierKeys[rng.nextInt(tierKeys.length)];
        final rk = RootKey.byPitchClass(pc);
        final etude = EtudeGenerator.generate(
          rootPitchClass: pc,
          scale: s,
          level: b.level,
          maxFret: plan.maxFret,
          curatedCMajorOdyssey: curatedCMajorOdyssey,
        );
        work[i] = b.copyWith(
          label: '${rk.label} ${s.shortName(ScaleLabelMode.both)} · ${b.kind.shortTag}',
          etude: etude,
          startSpeedPercent: etude.defaultStartPercent,
          defaultShowNoteNames: true,
          scaleId: s.id,
          rootPitchClass: pc,
          clearWarmupDrillId: true,
        );
      }
    }

    return plan.copyWith(
      blocks: _assembleWithBreaks(work, plan.breaksEnabled),
    );
  }

  /// Helper to construct a replacement work block for any warm-up drill.
  static DailyRoutineBlock buildDrillBlock({
    required String drillId,
    required int maxFret,
    required int durationSeconds,
    DailyRoutineBlockKind kind = DailyRoutineBlockKind.warmUp,
    bool isPinned = false,
  }) {
    final def = WarmupGenerator.byId(drillId);
    final etude = WarmupGenerator.generate(drillId: def.id, maxFret: maxFret);
    return DailyRoutineBlock(
      index: 0,
      label: '${def.shortLabel} (${def.patternLabel})',
      durationSeconds: durationSeconds,
      level: 1,
      kind: kind,
      etude: etude,
      startSpeedPercent: def.defaultStartPercent,
      autoRamp: true,
      isPinned: isPinned,
      whyCue: def.focusCue,
      defaultShowNoteNames: false,
      warmupDrillId: def.id,
    );
  }

  /// Helper to construct a replacement work block for any of the 17 scales × 12 keys × L1/L2/L3.
  static DailyRoutineBlock buildScaleBlock({
    required int rootPitchClass,
    required ScaleDefinition scale,
    required int level,
    required int maxFret,
    required int durationSeconds,
    DailyRoutineBlockKind kind = DailyRoutineBlockKind.scale,
    bool isPinned = false,
    Etude? curatedCMajorOdyssey,
  }) {
    final rk = RootKey.byPitchClass(rootPitchClass);
    final clampedLevel = level.clamp(1, 3);
    final etude = EtudeGenerator.generate(
      rootPitchClass: rootPitchClass,
      scale: scale,
      level: clampedLevel,
      maxFret: maxFret,
      curatedCMajorOdyssey: curatedCMajorOdyssey,
    );
    return DailyRoutineBlock(
      index: 0,
      label: '${rk.label} ${scale.shortName(ScaleLabelMode.both)} · L$clampedLevel',
      durationSeconds: durationSeconds,
      level: clampedLevel,
      kind: kind,
      etude: etude,
      startSpeedPercent: etude.defaultStartPercent,
      autoRamp: true,
      isPinned: isPinned,
      whyCue: scale.mood,
      defaultShowNoteNames: true,
      scaleId: scale.id,
      rootPitchClass: rootPitchClass,
    );
  }

  /// Rehydrates a `DailyRoutinePlan` deterministically from persisted JSON.
  static DailyRoutinePlan? planFromJson(
    Map<String, dynamic> json, {
    Etude? curatedCMajorOdyssey,
  }) {
    try {
      final durName = json['duration'] as String?;
      final duration = DailyRoutineDuration.values.firstWhere(
        (d) => d.name == durName,
        orElse: () => DailyRoutineDuration.min10,
      );
      final tier = ((json['tier'] as num?)?.toInt() ?? 1).clamp(1, 3);
      final breaksEnabled = json['breaksEnabled'] as bool? ?? true;
      final rootPc = (json['rootPitchClass'] as num?)?.toInt() ?? 0;
      final scaleId = json['scaleId'] as String? ?? 'major_bilawal';
      final maxFret = ((json['maxFret'] as num?)?.toInt() ?? 20).clamp(12, 24);
      final rawBlocks = (json['blocks'] as List<dynamic>? ?? []);
      final blocks = <DailyRoutineBlock>[];
      for (var i = 0; i < rawBlocks.length; i++) {
        final m = rawBlocks[i] as Map<String, dynamic>;
        final kind = DailyRoutineBlockKind.fromName(m['kind'] as String?);
        final dur = (m['durationSeconds'] as num?)?.toInt() ?? 120;
        final lvl = ((m['level'] as num?)?.toInt() ?? 1).clamp(1, 3);
        final warmupId = m['warmupDrillId'] as String?;
        final bScaleId = m['scaleId'] as String?;
        final bRootPc = (m['rootPitchClass'] as num?)?.toInt();

        Etude? etude;
        if (!kind.isBreak) {
          if (warmupId != null) {
            etude = WarmupGenerator.generate(drillId: warmupId, maxFret: maxFret);
          } else {
            etude = EtudeGenerator.generate(
              rootPitchClass: bRootPc ?? rootPc,
              scale: ScaleDefinition.byId(bScaleId ?? scaleId),
              level: lvl,
              maxFret: maxFret,
              curatedCMajorOdyssey: curatedCMajorOdyssey,
            );
          }
        }
        blocks.add(
          DailyRoutineBlock(
            index: i,
            label: m['label'] as String? ?? kind.shortTag,
            durationSeconds: dur,
            level: lvl,
            kind: kind,
            etude: etude,
            startSpeedPercent: ((m['startSpeedPercent'] as num?)?.toInt() ?? 25)
                .clamp(10, 125),
            autoRamp: m['autoRamp'] as bool? ?? true,
            isPinned: m['isPinned'] as bool? ?? false,
            whyCue: m['whyCue'] as String? ?? '',
            defaultShowNoteNames:
                m['defaultShowNoteNames'] as bool? ?? !kind.isDrill,
            warmupDrillId: warmupId,
            scaleId: bScaleId,
            rootPitchClass: bRootPc,
          ),
        );
      }
      if (blocks.isEmpty) return null;
      return DailyRoutinePlan(
        duration: duration,
        tier: tier,
        breaksEnabled: breaksEnabled,
        rootKey: RootKey.byPitchClass(rootPc),
        scale: ScaleDefinition.byId(scaleId),
        maxFret: maxFret,
        blocks: blocks,
      );
    } catch (_) {
      return null;
    }
  }

  // ===========================================================================
  // Local Persistence Helpers (history + active resumable session)
  // ===========================================================================

  static Future<List<DailySessionHistoryEntry>> loadHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(historyPrefsKey);
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => DailySessionHistoryEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> recordHistoryEntry(DailySessionHistoryEntry entry) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = await loadHistory();
      final updated = [...existing, entry];
      final trimmed = updated.length > maxHistoryEntries
          ? updated.sublist(updated.length - maxHistoryEntries)
          : updated;
      await prefs.setString(
        historyPrefsKey,
        jsonEncode(trimmed.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  static Future<void> saveActiveSession({
    required DailyRoutinePlan plan,
    required int blockIndex,
    required int blockElapsedSeconds,
    required int speedPercent,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        activeSessionPrefsKey,
        jsonEncode({
          'plan': plan.toJson(),
          'blockIndex': blockIndex,
          'blockElapsedSeconds': blockElapsedSeconds,
          'speedPercent': speedPercent,
          'savedAtMillis': DateTime.now().millisecondsSinceEpoch,
        }),
      );
    } catch (_) {}
  }

  static Future<ActiveDailySessionSnapshot?> loadActiveSession({
    Etude? curatedCMajorOdyssey,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(activeSessionPrefsKey);
      if (raw == null || raw.isEmpty) return null;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final plan = planFromJson(
        map['plan'] as Map<String, dynamic>,
        curatedCMajorOdyssey: curatedCMajorOdyssey,
      );
      if (plan == null) return null;
      return ActiveDailySessionSnapshot(
        plan: plan,
        blockIndex: ((map['blockIndex'] as num?)?.toInt() ?? 0)
            .clamp(0, plan.blocks.length - 1),
        blockElapsedSeconds:
            ((map['blockElapsedSeconds'] as num?)?.toInt() ?? 0).clamp(0, 3600),
        speedPercent:
            ((map['speedPercent'] as num?)?.toInt() ?? 25).clamp(10, 125),
        savedAtMillis: (map['savedAtMillis'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearActiveSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(activeSessionPrefsKey);
    } catch (_) {}
  }
}
