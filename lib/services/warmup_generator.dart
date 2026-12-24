import '../models/etude_models.dart';

/// Metadata for each deterministic finger-independence warm-up / agility drill.
class WarmupDrillDefinition {
  final String id;
  final String title;
  final String shortLabel;
  final String patternLabel;
  final String focusCue;
  final int defaultTargetBpm;
  final int defaultStartPercent;

  const WarmupDrillDefinition({
    required this.id,
    required this.title,
    required this.shortLabel,
    required this.patternLabel,
    required this.focusCue,
    required this.defaultTargetBpm,
    required this.defaultStartPercent,
  });
}

/// Deterministic generator for 6 guitar finger-independence warm-up & agility
/// drills that plug directly into `EtudePracticeScreen`'s existing highway.
class WarmupGenerator {
  const WarmupGenerator._();

  static const List<WarmupDrillDefinition> catalog = [
    WarmupDrillDefinition(
      id: 'warmup_open_sync',
      title: 'Open-String Alternate Sync',
      shortLabel: 'Open Sync',
      patternLabel: '0–0–0–0',
      focusCue: 'Relax fretting hand; lock alternate picking ↓ ↑ across strings.',
      defaultTargetBpm: 90,
      defaultStartPercent: 40,
    ),
    WarmupDrillDefinition(
      id: 'warmup_chromatic_crawl',
      title: 'Classic Chromatic Crawl',
      shortLabel: 'Chromatic',
      patternLabel: '1–2–3–4',
      focusCue: 'Keep unused fingers hovering close to the fretboard; even tone.',
      defaultTargetBpm: 90,
      defaultStartPercent: 35,
    ),
    WarmupDrillDefinition(
      id: 'warmup_spider_perm',
      title: 'Spider Permutation',
      shortLabel: 'Spider',
      patternLabel: '1–3–2–4',
      focusCue: 'Independent finger lifts; move one fingertip at a time.',
      defaultTargetBpm: 85,
      defaultStartPercent: 35,
    ),
    WarmupDrillDefinition(
      id: 'warmup_reverse_crawl',
      title: 'Reverse Chromatic Crawl',
      shortLabel: 'Rev Crawl',
      patternLabel: '4–3–2–1',
      focusCue: 'Lead cleanly with pinky (4); keep wrist straight and relaxed.',
      defaultTargetBpm: 85,
      defaultStartPercent: 35,
    ),
    WarmupDrillDefinition(
      id: 'warmup_string_skip',
      title: 'String-Skipping Independence',
      shortLabel: 'String Skip',
      patternLabel: '1–2–4–3',
      focusCue: 'Stay calm on wide pick jumps; anchor right-hand pivot lightly.',
      defaultTargetBpm: 85,
      defaultStartPercent: 35,
    ),
    WarmupDrillDefinition(
      id: 'warmup_stretch_walk',
      title: 'Wide Finger Stretch',
      shortLabel: 'Stretch Walk',
      patternLabel: '1–2–4 (+1)',
      focusCue: 'Thumb behind neck center; stop immediately if any tension appears.',
      defaultTargetBpm: 80,
      defaultStartPercent: 35,
    ),
  ];

  static WarmupDrillDefinition byId(String id) {
    return catalog.firstWhere(
      (d) => d.id == id,
      orElse: () => catalog.first,
    );
  }

  /// Generates a playable, zero-overlap `Etude` for [drillId] strictly within
  /// `0..maxFret`. Chromatic and spider drills start at Fret 5 (clamped safely)
  /// so hand stretches stay ergonomic on every guitar size.
  static Etude generate({
    required String drillId,
    required int maxFret,
  }) {
    final def = byId(drillId);
    final clampedMax = maxFret.clamp(12, 24);
    final baseFret = 5.clamp(1, clampedMax - 4); // Fret 5 ergonomic start
    const totalBars = 8; // 32 beats (cycles cleanly inside a 2-min block)
    const stepDur = 0.5; // 8th notes -> 64 total steps

    final List<({int string, int fret, int finger})> pattern;
    switch (def.id) {
      case 'warmup_open_sync':
        pattern = _buildOpenSyncPattern();
      case 'warmup_chromatic_crawl':
        pattern = _buildFourFingerPattern(baseFret, const [0, 1, 2, 3], const [1, 2, 3, 4], clampedMax);
      case 'warmup_spider_perm':
        pattern = _buildFourFingerPattern(baseFret, const [0, 2, 1, 3], const [1, 3, 2, 4], clampedMax);
      case 'warmup_reverse_crawl':
        pattern = _buildFourFingerPattern(baseFret, const [3, 2, 1, 0], const [4, 3, 2, 1], clampedMax);
      case 'warmup_string_skip':
        pattern = _buildStringSkipPattern(baseFret, clampedMax);
      case 'warmup_stretch_walk':
        pattern = _buildStretchPattern(baseFret, clampedMax);
      default:
        pattern = _buildFourFingerPattern(baseFret, const [0, 1, 2, 3], const [1, 2, 3, 4], clampedMax);
    }

    final notes = <EtudeNoteEvent>[];
    final totalSteps = (totalBars * 4.0 / stepDur).round();
    for (var i = 0; i < totalSteps; i++) {
      final p = pattern[i % pattern.length];
      final safeFret = p.fret.clamp(0, clampedMax);
      final safeFinger = safeFret == 0 ? 0 : p.finger.clamp(1, 4);
      notes.add(
        EtudeNoteEvent(
          string: p.string,
          fret: safeFret,
          midiNote: openStringMidi(p.string) + safeFret,
          startBeat: double.parse((i * stepDur).toStringAsFixed(6)),
          durationBeats: stepDur,
          finger: safeFinger,
          picking: i.isEven ? EtudePicking.down : EtudePicking.up,
        ),
      );
    }

    final movement = EtudeMovement(
      id: '${def.id}_mvt_1',
      index: 0,
      name: def.title,
      shortLabel: def.shortLabel,
      fretZoneStart: def.id == 'warmup_open_sync' ? 0 : baseFret,
      fretZoneEnd: def.id == 'warmup_open_sync'
          ? 0
          : (baseFret + (def.id == 'warmup_stretch_walk' ? 4 : 3))
              .clamp(0, clampedMax),
      bars: totalBars,
      startBar: 0,
      subdivisionFeel: EtudeSubdivisionFeel.eighth,
      pickingStyle: 'Alt Pick',
      coachingTip: def.focusCue,
    );

    return Etude(
      id: 'drill_${def.id}_f$clampedMax',
      title: '${def.title} (${def.patternLabel})',
      key: def.id == 'warmup_open_sync' ? 'Open' : 'Fret $baseFret',
      scaleType: 'warmup',
      scaleId: null,
      rootPitchClass: 0,
      level: 1,
      maxFret: clampedMax,
      defaultStartBpm: (def.defaultTargetBpm * def.defaultStartPercent / 100.0)
          .round()
          .clamp(12, 120),
      defaultTargetBpm: def.defaultTargetBpm,
      minBpm: 12,
      maxBpm: (def.defaultTargetBpm * 1.25).round().clamp(90, 180),
      loopsPerCycle: 1,
      totalBars: totalBars,
      movements: [movement],
      notes: notes,
    );
  }

  static List<({int string, int fret, int finger})> _buildOpenSyncPattern() {
    final out = <({int string, int fret, int finger})>[];
    for (final s in [6, 5, 4, 3, 2, 1, 2, 3, 4, 5]) {
      for (var i = 0; i < 4; i++) {
        out.add((string: s, fret: 0, finger: 0));
      }
    }
    return out;
  }

  static List<({int string, int fret, int finger})> _buildFourFingerPattern(
    int baseFret,
    List<int> offsets,
    List<int> fingers,
    int maxFret,
  ) {
    final out = <({int string, int fret, int finger})>[];
    const strings = [6, 5, 4, 3, 2, 1, 2, 3, 4, 5];
    for (final s in strings) {
      for (var i = 0; i < offsets.length; i++) {
        out.add((
          string: s,
          fret: (baseFret + offsets[i]).clamp(0, maxFret),
          finger: fingers[i],
        ));
      }
    }
    return out;
  }

  static List<({int string, int fret, int finger})> _buildStringSkipPattern(
    int baseFret,
    int maxFret,
  ) {
    final out = <({int string, int fret, int finger})>[];
    const pairs = [
      (6, 4),
      (5, 3),
      (4, 2),
      (3, 1),
      (2, 4),
      (3, 5),
    ];
    const offsets = [0, 1, 3, 2];
    const fingers = [1, 2, 4, 3];
    for (final pair in pairs) {
      for (var i = 0; i < 4; i++) {
        final s = i.isEven ? pair.$1 : pair.$2;
        out.add((
          string: s,
          fret: (baseFret + offsets[i]).clamp(0, maxFret),
          finger: fingers[i],
        ));
      }
    }
    return out;
  }

  static List<({int string, int fret, int finger})> _buildStretchPattern(
    int baseFret,
    int maxFret,
  ) {
    final out = <({int string, int fret, int finger})>[];
    const strings = [6, 5, 4, 3, 2, 1, 2, 3, 4, 5];
    const offsets = [0, 2, 4, 2]; // Wide 5-fret span (1–2–4 feel)
    const fingers = [1, 2, 4, 2];
    for (final s in strings) {
      for (var i = 0; i < offsets.length; i++) {
        out.add((
          string: s,
          fret: (baseFret + offsets[i]).clamp(0, maxFret),
          finger: fingers[i],
        ));
      }
    }
    return out;
  }
}
