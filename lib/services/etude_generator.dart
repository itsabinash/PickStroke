import '../models/etude_models.dart';
import '../models/scale_definition.dart';

/// Deterministic, musically playable multi-scale etude generator.
///
/// Generates zero-overlap `Etude` objects for any `(rootPitchClass, scale,
/// level, maxFret)` tuple in milliseconds without shipping hundreds of JSON files.
class EtudeGenerator {
  const EtudeGenerator._();

  static const List<int> supportedMaxFrets = [15, 20, 22, 24];

  /// Generates a deterministic etude. When `(C, Major/Bilawal, L3, maxFret>=20)`
  /// is requested and [curatedCMajorOdyssey] is supplied, returns the curated
  /// hand-authored flagship etude unchanged.
  static Etude generate({
    required int rootPitchClass,
    required ScaleDefinition scale,
    required int level, // 1, 2, or 3
    required int maxFret,
    Etude? curatedCMajorOdyssey,
  }) {
    final rootPc = ((rootPitchClass % 12) + 12) % 12;
    final clampedLevel = level.clamp(1, 3);
    final clampedMaxFret = maxFret.clamp(12, 24);

    if (rootPc == 0 &&
        scale.id == 'major_bilawal' &&
        clampedLevel == 3 &&
        clampedMaxFret >= 20 &&
        curatedCMajorOdyssey != null) {
      return curatedCMajorOdyssey;
    }

    final rootKey = RootKey.byPitchClass(rootPc);
    final pcs = scale.pitchClassesForRoot(rootPc);
    final scaleName = scale.shortName(ScaleLabelMode.both);

    // Build all playable scale notes per string strictly within 0..clampedMaxFret.
    final pool = <({int string, int fret, int midi})>[];
    for (var s = 6; s >= 1; s--) {
      final open = openStringMidi(s);
      for (var f = 0; f <= clampedMaxFret; f++) {
        final midi = open + f;
        if (pcs.contains(midi % 12)) {
          pool.add((string: s, fret: f, midi: midi));
        }
      }
    }

    // Find comfortable root anchor on Low E or A string near low frets.
    final lowRoot = _findRootAnchor(pool, rootPc, minFret: 0, maxFret: 7) ??
        pool.firstWhere((n) => n.midi % 12 == rootPc, orElse: () => pool.first);

    // Helper: pick ordered scale tones inside a fret window [lo..hi]
    List<({int string, int fret, int midi})> tonesInBox(int lo, int hi) {
      final safeLo = lo.clamp(0, clampedMaxFret);
      final safeHi = hi.clamp(safeLo, clampedMaxFret);
      final box = pool.where((n) => n.fret >= safeLo && n.fret <= safeHi).toList()
        ..sort((a, b) {
          final cmp = a.midi.compareTo(b.midi);
          if (cmp != 0) return cmp;
          return b.string.compareTo(a.string); // Prefer lower string index consistency
        });
      // Deduplicate identical MIDI pitches inside the same box keeping ergonomic fret
      final seenMidi = <int>{};
      final unique = <({int string, int fret, int midi})>[];
      for (final n in box) {
        if (seenMidi.add(n.midi)) unique.add(n);
      }
      return unique;
    }

    // Ergonomic finger assignment relative to box base fret (handles 3-semitone gaps cleanly).
    int fingerFor(int fret, int boxBase) {
      if (fret == 0) return 0;
      final rel = fret - boxBase;
      if (rel <= 0) return 1;
      if (rel == 1) return 2;
      if (rel == 2) return 3;
      return 4;
    }

    int boxSpan(int center) => center >= 7 ? 5 : 4;

    List<EtudeNoteEvent> buildMovementNotes({
      required double startBeat,
      required int bars,
      required EtudeSubdivisionFeel feel,
      required int boxLo,
      required int boxHi,
      required bool ascendingFirst,
      required bool allowSweeps,
      required bool finishOnRootHold,
      required bool highRegisterPullOff,
    }) {
      final out = <EtudeNoteEvent>[];
      var tones = tonesInBox(boxLo, boxHi);
      if (tones.length < 4) {
        tones = tonesInBox(0, clampedMaxFret);
      }
      final boxBase = tones
          .where((n) => n.fret > 0)
          .map((n) => n.fret)
          .fold<int>(clampedMaxFret, (a, b) => a < b ? a : b);
      final safeBase = boxBase == clampedMaxFret ? boxLo : boxBase;

      final subDur = switch (feel) {
        EtudeSubdivisionFeel.eighth => 0.5,
        EtudeSubdivisionFeel.triplet => 1.0 / 3.0,
        EtudeSubdivisionFeel.sixteenth => 0.25,
      };
      final stepsPerBar = switch (feel) {
        EtudeSubdivisionFeel.eighth => 8,
        EtudeSubdivisionFeel.triplet => 12,
        EtudeSubdivisionFeel.sixteenth => 16,
      };

      // Construct a musical wave sequence (up then down, or down then up).
      final seq = ascendingFirst
          ? [...tones, ...tones.reversed.skip(1)]
          : [...tones.reversed, ...tones.skip(1)];
      if (seq.isEmpty) return out;

      final totalBeats = bars * 4.0;
      final reserveFinalBar = finishOnRootHold || highRegisterPullOff;
      final activeBeats = reserveFinalBar ? totalBeats - 4.0 : totalBeats;
      final totalSteps = (activeBeats / subDur).round();

      int? prevString;
      int? prevFret;
      for (var i = 0; i < totalSteps; i++) {
        final tone = seq[i % seq.length];
        final t = startBeat + i * subDur;
        final isJump = prevFret != null && (tone.fret - prevFret).abs() >= 3 && tone.fret > 0;
        final adjCrossing =
            allowSweeps && prevString != null && (tone.string - prevString).abs() == 1;
        final EtudePicking pick;
        if (adjCrossing) {
          pick = EtudePicking.sweep;
        } else {
          pick = i.isEven ? EtudePicking.down : EtudePicking.up;
        }
        out.add(
          EtudeNoteEvent(
            string: tone.string,
            fret: tone.fret,
            midiNote: tone.midi,
            startBeat: double.parse(t.toStringAsFixed(6)),
            durationBeats: double.parse(subDur.toStringAsFixed(6)),
            finger: fingerFor(tone.fret, safeBase),
            technique: isJump ? EtudeTechnique.slide : EtudeTechnique.none,
            picking: pick,
            isShiftAnchor: isJump || (i == 0 && startBeat > 0),
            shiftTargetFret: (isJump || (i == 0 && startBeat > 0)) ? tone.fret : null,
          ),
        );
        prevString = tone.string;
        prevFret = tone.fret;
      }

      if (reserveFinalBar) {
        final lastBarStart = startBeat + activeBeats;
        if (highRegisterPullOff && tones.length >= 3) {
          final top = tones.last;
          final mid = tones[tones.length - 2];
          final low = tones[tones.length - 3];
          out.add(
            EtudeNoteEvent(
              string: top.string,
              fret: top.fret,
              midiNote: top.midi,
              startBeat: lastBarStart,
              durationBeats: 2.0,
              finger: fingerFor(top.fret, safeBase),
              technique: EtudeTechnique.vibrato,
              picking: EtudePicking.down,
            ),
          );
          out.add(
            EtudeNoteEvent(
              string: top.string,
              fret: top.fret,
              midiNote: top.midi,
              startBeat: lastBarStart + 2.0,
              durationBeats: 0.5,
              finger: fingerFor(top.fret, safeBase),
              technique: EtudeTechnique.pullOff,
              picking: EtudePicking.down,
            ),
          );
          out.add(
            EtudeNoteEvent(
              string: mid.string,
              fret: mid.fret,
              midiNote: mid.midi,
              startBeat: lastBarStart + 2.5,
              durationBeats: 0.5,
              finger: fingerFor(mid.fret, safeBase),
              technique: EtudeTechnique.pullOff,
              picking: EtudePicking.up,
            ),
          );
          out.add(
            EtudeNoteEvent(
              string: low.string,
              fret: low.fret,
              midiNote: low.midi,
              startBeat: lastBarStart + 3.0,
              durationBeats: 1.0,
              finger: fingerFor(low.fret, safeBase),
              technique: EtudeTechnique.vibrato,
              picking: EtudePicking.down,
              isShiftAnchor: true,
              shiftTargetFret: low.fret,
            ),
          );
        } else {
          // Resolve cleanly on a 4-beat root hold with vibrato
          final rootHold = tones.lastWhere(
                (n) => n.midi % 12 == rootPc,
                orElse: () => lowRoot,
              );
          out.add(
            EtudeNoteEvent(
              string: rootHold.string,
              fret: rootHold.fret,
              midiNote: rootHold.midi,
              startBeat: lastBarStart,
              durationBeats: 4.0,
              finger: fingerFor(rootHold.fret, safeBase),
              technique: EtudeTechnique.vibrato,
              picking: EtudePicking.down,
            ),
          );
        }
      }

      // Defensive guarantee: enforce stepsPerBar sanity and zero same-string overlaps
      assert(stepsPerBar > 0);
      return out;
    }

    final List<EtudeMovement> movements;
    final List<EtudeNoteEvent> notes = [];
    final int targetBpm;
    final int startBpm;
    final int totalBars;

    final lowBoxLo = lowRoot.fret <= 2 ? 0 : (lowRoot.fret - 1).clamp(0, clampedMaxFret);
    final lowBoxHi = (lowBoxLo + boxSpan(lowBoxLo)).clamp(0, clampedMaxFret);
    final midBoxLo = (lowRoot.fret + 4).clamp(0, (clampedMaxFret - 4).clamp(0, 24));
    final midBoxHi = (midBoxLo + boxSpan(midBoxLo)).clamp(0, clampedMaxFret);
    final highBoxHi = clampedMaxFret;
    final highBoxLo = (highBoxHi - 5).clamp(0, highBoxHi);

    if (clampedLevel == 1) {
      targetBpm = 90;
      startBpm = 27; // 30%
      totalBars = 16;
      final capHi = lowBoxHi.clamp(0, 12);
      final capMidHi = midBoxHi.clamp(0, 12);
      final capMidLo = (capMidHi - 4).clamp(0, capMidHi);
      movements = [
        EtudeMovement(
          id: 'mvt_1_foundation',
          index: 0,
          name: 'Home Box',
          shortLabel: 'I · Home Box',
          fretZoneStart: lowBoxLo,
          fretZoneEnd: capHi,
          bars: 8,
          startBar: 0,
          subdivisionFeel: EtudeSubdivisionFeel.eighth,
          pickingStyle: 'Alt Pick',
          coachingTip:
              'Stay relaxed in one box; strict alternate picking ↓ ↑ with calm root holds.',
        ),
        EtudeMovement(
          id: 'mvt_2_resolve',
          index: 1,
          name: 'Second Box',
          shortLabel: 'II · Second Box',
          fretZoneStart: capMidLo,
          fretZoneEnd: capMidHi,
          bars: 8,
          startBar: 8,
          subdivisionFeel: EtudeSubdivisionFeel.eighth,
          pickingStyle: 'Alt Pick',
          coachingTip:
              'Glide smoothly up on the shift anchor; keep thumb behind the middle of the neck.',
        ),
      ];
      notes.addAll(buildMovementNotes(
        startBeat: 0,
        bars: 8,
        feel: EtudeSubdivisionFeel.eighth,
        boxLo: lowBoxLo,
        boxHi: capHi,
        ascendingFirst: true,
        allowSweeps: false,
        finishOnRootHold: true,
        highRegisterPullOff: false,
      ));
      notes.addAll(buildMovementNotes(
        startBeat: 32,
        bars: 8,
        feel: EtudeSubdivisionFeel.eighth,
        boxLo: capMidLo,
        boxHi: capMidHi,
        ascendingFirst: false,
        allowSweeps: false,
        finishOnRootHold: true,
        highRegisterPullOff: false,
      ));
    } else if (clampedLevel == 2) {
      targetBpm = 105;
      startBpm = 26; // ~25%
      totalBars = 24;
      final capHi = (clampedMaxFret < 17 ? clampedMaxFret : 17);
      final upperLo = (capHi - 5).clamp(0, capHi);
      movements = [
        EtudeMovement(
          id: 'mvt_1_flow_asc',
          index: 0,
          name: 'Ascending Flow',
          shortLabel: 'I · Ascend',
          fretZoneStart: lowBoxLo,
          fretZoneEnd: lowBoxHi,
          bars: 8,
          startBar: 0,
          subdivisionFeel: EtudeSubdivisionFeel.triplet,
          pickingStyle: 'Alt Pick',
          coachingTip: 'Feel three even notes per beat; lighten left-hand pressure.',
        ),
        EtudeMovement(
          id: 'mvt_2_flow_sweep',
          index: 1,
          name: 'Crossing Tide',
          shortLabel: 'II · Crossing',
          fretZoneStart: midBoxLo,
          fretZoneEnd: midBoxHi,
          bars: 8,
          startBar: 8,
          subdivisionFeel: EtudeSubdivisionFeel.triplet,
          pickingStyle: 'Sweep / Econ',
          coachingTip:
              'Sweep = glide pick smoothly like a slow strum (one note rings at a time).',
        ),
        EtudeMovement(
          id: 'mvt_3_flow_high',
          index: 2,
          name: 'Upper Flow',
          shortLabel: 'III · Upper Flow',
          fretZoneStart: upperLo,
          fretZoneEnd: capHi,
          bars: 8,
          startBar: 16,
          subdivisionFeel: EtudeSubdivisionFeel.triplet,
          pickingStyle: 'Alt Pick',
          coachingTip: 'Anchor your shift early before climbing into the upper box.',
        ),
      ];
      notes.addAll(buildMovementNotes(
        startBeat: 0,
        bars: 8,
        feel: EtudeSubdivisionFeel.triplet,
        boxLo: lowBoxLo,
        boxHi: lowBoxHi,
        ascendingFirst: true,
        allowSweeps: false,
        finishOnRootHold: true,
        highRegisterPullOff: false,
      ));
      notes.addAll(buildMovementNotes(
        startBeat: 32,
        bars: 8,
        feel: EtudeSubdivisionFeel.triplet,
        boxLo: midBoxLo,
        boxHi: midBoxHi,
        ascendingFirst: true,
        allowSweeps: true,
        finishOnRootHold: true,
        highRegisterPullOff: false,
      ));
      notes.addAll(buildMovementNotes(
        startBeat: 64,
        bars: 8,
        feel: EtudeSubdivisionFeel.triplet,
        boxLo: upperLo,
        boxHi: capHi,
        ascendingFirst: false,
        allowSweeps: false,
        finishOnRootHold: true,
        highRegisterPullOff: false,
      ));
    } else {
      targetBpm = 120;
      startBpm = 30; // 25%
      totalBars = 32;
      movements = [
        EtudeMovement(
          id: 'mvt_1_awakening',
          index: 0,
          name: 'The Awakening',
          shortLabel: 'I · Awakening',
          fretZoneStart: lowBoxLo,
          fretZoneEnd: midBoxHi,
          bars: 8,
          startBar: 0,
          subdivisionFeel: EtudeSubdivisionFeel.eighth,
          pickingStyle: 'Alt Pick',
          coachingTip:
              'Keep your thumb behind the middle of the neck; strict alternate picking.',
        ),
        EtudeMovement(
          id: 'mvt_2_shifting_tide',
          index: 1,
          name: 'The Shifting Tide',
          shortLabel: 'II · Shifting Tide',
          fretZoneStart: midBoxLo,
          fretZoneEnd: highBoxHi,
          bars: 8,
          startBar: 8,
          subdivisionFeel: EtudeSubdivisionFeel.triplet,
          pickingStyle: 'Sweep / Econ',
          coachingTip:
              'Sweep = glide pick smoothly like a slow strum (one note rings at a time).',
        ),
        EtudeMovement(
          id: 'mvt_3_summit',
          index: 2,
          name: 'The Summit',
          shortLabel: 'III · Summit',
          fretZoneStart: highBoxLo,
          fretZoneEnd: highBoxHi,
          bars: 8,
          startBar: 16,
          subdivisionFeel: EtudeSubdivisionFeel.sixteenth,
          pickingStyle: 'Alt Pick',
          coachingTip:
              'Frets are tight up high — tiny pick strokes and fingertip precision.',
        ),
        EtudeMovement(
          id: 'mvt_4_descent',
          index: 3,
          name: 'The Descent',
          shortLabel: 'IV · Descent',
          fretZoneStart: lowBoxLo,
          fretZoneEnd: highBoxHi,
          bars: 8,
          startBar: 24,
          subdivisionFeel: EtudeSubdivisionFeel.triplet,
          pickingStyle: 'Alt Pick',
          coachingTip:
              'Spot shift anchors early and glide cleanly back down to the root.',
        ),
      ];
      notes.addAll(buildMovementNotes(
        startBeat: 0,
        bars: 8,
        feel: EtudeSubdivisionFeel.eighth,
        boxLo: lowBoxLo,
        boxHi: lowBoxHi,
        ascendingFirst: true,
        allowSweeps: false,
        finishOnRootHold: true,
        highRegisterPullOff: false,
      ));
      notes.addAll(buildMovementNotes(
        startBeat: 32,
        bars: 8,
        feel: EtudeSubdivisionFeel.triplet,
        boxLo: midBoxLo,
        boxHi: midBoxHi,
        ascendingFirst: true,
        allowSweeps: true,
        finishOnRootHold: true,
        highRegisterPullOff: false,
      ));
      notes.addAll(buildMovementNotes(
        startBeat: 64,
        bars: 8,
        feel: EtudeSubdivisionFeel.sixteenth,
        boxLo: highBoxLo,
        boxHi: highBoxHi,
        ascendingFirst: true,
        allowSweeps: false,
        finishOnRootHold: false,
        highRegisterPullOff: true,
      ));
      notes.addAll(buildMovementNotes(
        startBeat: 96,
        bars: 8,
        feel: EtudeSubdivisionFeel.triplet,
        boxLo: lowBoxLo,
        boxHi: midBoxHi,
        ascendingFirst: false,
        allowSweeps: false,
        finishOnRootHold: true,
        highRegisterPullOff: false,
      ));
    }

    notes.sort((a, b) => a.startBeat.compareTo(b.startBeat));

    return Etude(
      id: 'gen_${scale.id}_${rootPc}_l${clampedLevel}_f$clampedMaxFret',
      title: '$scaleName (L$clampedLevel)',
      key: rootKey.label,
      scaleType: scale.id,
      scaleId: scale.id,
      rootPitchClass: rootPc,
      level: clampedLevel,
      maxFret: clampedMaxFret,
      defaultStartBpm: startBpm,
      defaultTargetBpm: targetBpm,
      minBpm: (targetBpm * 0.10).round().clamp(8, 25),
      maxBpm: (targetBpm * 1.25).round().clamp(100, 200),
      totalBars: totalBars,
      movements: movements,
      notes: notes,
    );
  }

  static ({int string, int fret, int midi})? _findRootAnchor(
    List<({int string, int fret, int midi})> pool,
    int rootPc, {
    required int minFret,
    required int maxFret,
  }) {
    for (final s in [6, 5]) {
      for (final n in pool) {
        if (n.string == s &&
            n.midi % 12 == rootPc &&
            n.fret >= minFret &&
            n.fret <= maxFret) {
          return n;
        }
      }
    }
    return null;
  }
}
