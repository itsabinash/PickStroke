import 'package:material_ui/material_ui.dart';

import 'scale_definition.dart';

/// Standard guitar tuning open MIDI note numbers: 6=Low E .. 1=High e.
const Map<int, int> kStandardOpenMidi = {
  6: 40, // E2
  5: 45, // A2
  4: 50, // D3
  3: 55, // G3
  2: 59, // B3
  1: 64, // E4
};

const List<String> kStringLabelsHighToLow = ['e', 'B', 'G', 'D', 'A', 'E'];
const List<String> kStringLabelsLowToHigh = ['E', 'A', 'D', 'G', 'B', 'e'];

/// C Major pitch classes (semitones mod 12).
const Set<int> kCMajorPitchClasses = {0, 2, 4, 5, 7, 9, 11};

int openStringMidi(int stringNumber) => kStandardOpenMidi[stringNumber] ?? 40;

double midiToFrequency(int midiNote) =>
    440.0 * _pow2((midiNote - 69) / 12.0);

double _pow2(double exp) {
  // Small pure-Dart helper without pulling extra deps into models.
  return _exp(exp * 0.6931471805599453);
}

double _exp(double x) {
  // 18-term Taylor series around scaled exponent for exact MIDI freqs.
  var scale = 0;
  var y = x;
  while (y.abs() > 1.0) {
    y *= 0.5;
    scale++;
  }
  var sum = 1.0;
  var term = 1.0;
  for (var n = 1; n <= 18; n++) {
    term *= y / n;
    sum += term;
  }
  for (var i = 0; i < scale; i++) {
    sum *= sum;
  }
  return sum;
}

/// Returns pitch letter ONLY (no octave digit) using key-aware enharmonic
/// spelling so `F` uses `Bb` and `G` uses `F#` (ready for Phase 2 multi-key).
String midiToNoteLetter(int midiNote, {String keySignature = 'C'}) {
  const flatKeys = {
    'F', 'Bb', 'Eb', 'Ab', 'Db', 'Gb', 'Cb',
    'Dm', 'Gm', 'Cm', 'Fm', 'Bbm', 'Ebm',
  };
  const sharpNames = [
    'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'
  ];
  const flatNames = [
    'C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'
  ];
  final pc = ((midiNote % 12) + 12) % 12;
  return flatKeys.contains(keySignature.trim())
      ? flatNames[pc]
      : sharpNames[pc];
}

enum StringOrder {
  tab('Tab View'),
  neck('Neck View');

  final String label;
  const StringOrder(this.label);

  List<int> get stringNumbers =>
      this == StringOrder.tab ? const [1, 2, 3, 4, 5, 6] : const [6, 5, 4, 3, 2, 1];

  List<String> get stringLabels =>
      this == StringOrder.tab ? kStringLabelsHighToLow : kStringLabelsLowToHigh;
}

enum EtudeSubdivisionFeel {
  eighth('8ths'),
  triplet('Triplets'),
  sixteenth('16ths');

  final String label;
  const EtudeSubdivisionFeel(this.label);

  static EtudeSubdivisionFeel fromJson(String? raw) {
    switch (raw) {
      case 'triplet':
        return EtudeSubdivisionFeel.triplet;
      case 'sixteenth':
        return EtudeSubdivisionFeel.sixteenth;
      default:
        return EtudeSubdivisionFeel.eighth;
    }
  }
}

enum EtudeTechnique {
  none,
  slide,
  hammerOn,
  pullOff,
  vibrato;

  static EtudeTechnique fromJson(String? raw) {
    switch (raw) {
      case 'slide':
        return EtudeTechnique.slide;
      case 'hammerOn':
        return EtudeTechnique.hammerOn;
      case 'pullOff':
        return EtudeTechnique.pullOff;
      case 'vibrato':
        return EtudeTechnique.vibrato;
      default:
        return EtudeTechnique.none;
    }
  }

  String get shortSymbol => switch (this) {
        EtudeTechnique.slide => '/',
        EtudeTechnique.hammerOn => 'h',
        EtudeTechnique.pullOff => 'p',
        EtudeTechnique.vibrato => '~',
        EtudeTechnique.none => '',
      };
}

enum EtudePicking {
  down('↓'),
  up('↑'),
  sweep('sw');

  final String glyph;
  const EtudePicking(this.glyph);

  static EtudePicking fromJson(String? raw) {
    switch (raw) {
      case 'up':
        return EtudePicking.up;
      case 'sweep':
        return EtudePicking.sweep;
      default:
        return EtudePicking.down;
    }
  }
}

enum EtudeLoopMode {
  fullCycle('Full Cycle'),
  movementLoop('Movement Loop');

  final String label;
  const EtudeLoopMode(this.label);
}

/// Color palette for left-hand fingers tuned for deep charcoal dark mode.
class EtudeFingerPalette {
  const EtudeFingerPalette._();

  static const Color openFill = Color(0xFFF1F5F9);
  static const Color openBorder = Color(0xFF94A3B8);
  static const Color indexCyan = Color(0xFF38BDF8);
  static const Color middleAmber = Color(0xFFFFB020);
  static const Color ringViolet = Color(0xFFC084FC);
  static const Color pinkyCoral = Color(0xFFFB7185);

  static Color fillForFinger(int finger) => switch (finger) {
        0 => openFill,
        1 => indexCyan,
        2 => middleAmber,
        3 => ringViolet,
        4 => pinkyCoral,
        _ => openFill,
      };

  static Color textColorForFinger(int finger) =>
      const Color(0xFF0A0C0F); // High contrast on all 5 light/saturated pills

  static String shortLabel(int finger) => switch (finger) {
        0 => 'O',
        _ => '$finger',
      };

  static String nameForFinger(int finger) => switch (finger) {
        0 => 'Open',
        1 => 'Index',
        2 => 'Middle',
        3 => 'Ring',
        4 => 'Pinky',
        _ => '',
      };
}

class EtudeNoteEvent {
  final int string; // 1 = High e .. 6 = Low E
  final int fret; // 0..20
  final int midiNote;
  final double startBeat;
  final double durationBeats;
  final int finger; // 0 = open, 1..4
  final EtudeTechnique technique;
  final EtudePicking picking;
  final bool isShiftAnchor;
  final int? shiftTargetFret;

  const EtudeNoteEvent({
    required this.string,
    required this.fret,
    required this.midiNote,
    required this.startBeat,
    required this.durationBeats,
    required this.finger,
    this.technique = EtudeTechnique.none,
    this.picking = EtudePicking.down,
    this.isShiftAnchor = false,
    this.shiftTargetFret,
  });

  double get endBeat => startBeat + durationBeats;

  factory EtudeNoteEvent.fromJson(Map<String, dynamic> json) {
    return EtudeNoteEvent(
      string: (json['string'] as num).toInt(),
      fret: (json['fret'] as num).toInt(),
      midiNote: (json['midiNote'] as num).toInt(),
      startBeat: (json['startBeat'] as num).toDouble(),
      durationBeats: (json['durationBeats'] as num).toDouble(),
      finger: (json['finger'] as num).toInt(),
      technique: EtudeTechnique.fromJson(json['technique'] as String?),
      picking: EtudePicking.fromJson(json['picking'] as String?),
      isShiftAnchor: json['isShiftAnchor'] as bool? ?? false,
      shiftTargetFret: (json['shiftTargetFret'] as num?)?.toInt(),
    );
  }
}

class EtudeMovement {
  final String id;
  final int index;
  final String name;
  final String shortLabel;
  final int fretZoneStart;
  final int fretZoneEnd;
  final int bars;
  final int startBar;
  final EtudeSubdivisionFeel subdivisionFeel;
  final String pickingStyle;
  final String coachingTip;

  const EtudeMovement({
    required this.id,
    required this.index,
    required this.name,
    required this.shortLabel,
    required this.fretZoneStart,
    required this.fretZoneEnd,
    required this.bars,
    required this.startBar,
    required this.subdivisionFeel,
    required this.pickingStyle,
    required this.coachingTip,
  });

  double get startBeat => startBar * 4.0;
  double get endBeat => (startBar + bars) * 4.0;

  factory EtudeMovement.fromJson(Map<String, dynamic> json) {
    return EtudeMovement(
      id: json['id'] as String,
      index: (json['index'] as num).toInt(),
      name: json['name'] as String,
      shortLabel: json['shortLabel'] as String,
      fretZoneStart: (json['fretZoneStart'] as num).toInt(),
      fretZoneEnd: (json['fretZoneEnd'] as num).toInt(),
      bars: (json['bars'] as num).toInt(),
      startBar: (json['startBar'] as num).toInt(),
      subdivisionFeel:
          EtudeSubdivisionFeel.fromJson(json['subdivisionFeel'] as String?),
      pickingStyle: json['pickingStyle'] as String,
      coachingTip: json['coachingTip'] as String,
    );
  }
}

class Etude {
  final int schemaVersion;
  final String id;
  final String title;
  final String key;
  final String scaleType;
  final String? scaleId;
  final int rootPitchClass;
  final int level;
  final int maxFret;
  final int defaultStartBpm;
  final int defaultTargetBpm;
  final int minBpm;
  final int maxBpm;
  final int beatsPerMeasure;
  final int beatUnit;
  final int loopsPerCycle;
  final int totalBars;
  final List<EtudeMovement> movements;
  final List<EtudeNoteEvent> notes;

  const Etude({
    this.schemaVersion = 1,
    required this.id,
    required this.title,
    required this.key,
    required this.scaleType,
    this.scaleId,
    this.rootPitchClass = 0,
    this.level = 3,
    this.maxFret = 20,
    this.defaultStartBpm = 30,
    this.defaultTargetBpm = 120,
    this.minBpm = 12,
    this.maxBpm = 150,
    this.beatsPerMeasure = 4,
    this.beatUnit = 4,
    this.loopsPerCycle = 2,
    required this.totalBars,
    required this.movements,
    required this.notes,
  });

  double get totalBeats => totalBars * beatsPerMeasure.toDouble();

  /// Degree-aware pitch letter (no octave digits) matching this etude's exact
  /// scale and root key (e.g., `C Marwa` -> `C Db E F# G A B`).
  String spellNote(int midiNote) {
    final sId = scaleId;
    if (sId != null) {
      return ScaleDefinition.byId(sId).spellMidiNote(midiNote, rootPitchClass);
    }
    return midiToNoteLetter(midiNote, keySignature: key);
  }

  int get defaultStartPercent => defaultTargetBpm <= 0
      ? 25
      : ((defaultStartBpm / defaultTargetBpm) * 100.0).round().clamp(10, 125);

  EtudeMovement movementForBeat(double beat) {
    for (final m in movements) {
      if (beat >= m.startBeat && beat < m.endBeat) return m;
    }
    return movements.last;
  }

  factory Etude.fromJson(Map<String, dynamic> json) {
    final movements = (json['movements'] as List<dynamic>)
        .map((e) => EtudeMovement.fromJson(e as Map<String, dynamic>))
        .toList();
    final notes = (json['notes'] as List<dynamic>)
        .map((e) => EtudeNoteEvent.fromJson(e as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => a.startBeat.compareTo(b.startBeat));

    return Etude(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      id: json['id'] as String,
      title: json['title'] as String,
      key: json['key'] as String,
      scaleType: json['scaleType'] as String,
      defaultStartBpm: (json['defaultStartBpm'] as num?)?.toInt() ?? 30,
      defaultTargetBpm: (json['defaultTargetBpm'] as num?)?.toInt() ?? 120,
      minBpm: (json['minBpm'] as num?)?.toInt() ?? 12,
      maxBpm: (json['maxBpm'] as num?)?.toInt() ?? 150,
      beatsPerMeasure: (json['beatsPerMeasure'] as num?)?.toInt() ?? 4,
      beatUnit: (json['beatUnit'] as num?)?.toInt() ?? 4,
      loopsPerCycle: (json['loopsPerCycle'] as num?)?.toInt() ?? 2,
      totalBars: (json['totalBars'] as num).toInt(),
      movements: movements,
      notes: notes,
    );
  }
}

// =============================================================================
// Phase 3 Seam — Real-time Mic Check Feedback (no-op default in Phase 1)
// =============================================================================

enum EtudeFeedbackKind {
  perfect,
  early,
  late,
  miss,
}

class EtudeFeedbackEvent {
  final EtudeFeedbackKind kind;
  final String label;
  final double beat;

  const EtudeFeedbackEvent({
    required this.kind,
    required this.label,
    required this.beat,
  });
}

abstract class EtudeFeedbackSource {
  Stream<EtudeFeedbackEvent> get feedbackStream;
  void dispose() {}
}

class NoOpEtudeFeedbackSource extends EtudeFeedbackSource {
  @override
  Stream<EtudeFeedbackEvent> get feedbackStream => const Stream.empty();
}
