import 'metronome_models.dart';

enum StrumStroke {
  down('D', '↓'),
  up('U', '↑'),
  chuck('x', '✕'),
  rest('-', '·');

  final String code;
  final String symbol;
  const StrumStroke(this.code, this.symbol);

  StrumStroke next() {
    switch (this) {
      case StrumStroke.down:
        return StrumStroke.up;
      case StrumStroke.up:
        return StrumStroke.chuck;
      case StrumStroke.chuck:
        return StrumStroke.rest;
      case StrumStroke.rest:
        return StrumStroke.down;
    }
  }

  static StrumStroke fromCode(String code) {
    switch (code) {
      case 'D':
        return StrumStroke.down;
      case 'U':
        return StrumStroke.up;
      case 'x':
      case 'X':
        return StrumStroke.chuck;
      default:
        return StrumStroke.rest;
    }
  }
}

enum StrumGrid {
  eighth,
  sixteenth,
  sixSlot,
  sevenSlot,
  tenSlot,
}

class StrumPattern {
  final String id;
  final String name;
  final int beatsPerMeasure;
  final int beatUnit;
  final StrumGrid grid;
  final List<String> strokes; // 'D', 'U', 'x', '-'
  final List<String> counts;
  final bool isBuiltIn;
  final List<int> accentIndices; // Optional emphasized beat slots (0-based)

  // Structured rhythmic Taal & example metadata (optional, backward-compatible).
  final String? taalName;
  final String? taalHindi;
  final String? grouping;
  final String? culturalContext;
  final String? bestFor;
  final List<String> exampleSongs;

  const StrumPattern({
    required this.id,
    required this.name,
    required this.beatsPerMeasure,
    required this.beatUnit,
    required this.grid,
    required this.strokes,
    required this.counts,
    this.isBuiltIn = false,
    this.accentIndices = const [],
    this.taalName,
    this.taalHindi,
    this.grouping,
    this.culturalContext,
    this.bestFor,
    this.exampleSongs = const [],
  });

  TimeSignature get timeSignature => TimeSignature(beatsPerMeasure, beatUnit);
  bool get isSixteenth => grid == StrumGrid.sixteenth;
  int get totalSlots => strokes.length;

  /// Number of visualizer slots per metronome beat.
  int get slotsPerBeat {
    if ((grid == StrumGrid.sixSlot && beatsPerMeasure == 6) ||
        (grid == StrumGrid.sevenSlot && beatsPerMeasure == 7) ||
        (grid == StrumGrid.tenSlot && beatsPerMeasure == 10)) {
      return 1;
    }
    if (beatsPerMeasure <= 0) return 2;
    return (strokes.length / beatsPerMeasure).round().clamp(1, 4);
  }

  String get gridLabel {
    switch (grid) {
      case StrumGrid.eighth:
        return '8th';
      case StrumGrid.sixteenth:
        return '16th';
      case StrumGrid.sixSlot:
        return '6-slot';
      case StrumGrid.sevenSlot:
        return '7-slot';
      case StrumGrid.tenSlot:
        return '10-slot';
    }
  }

  static List<String> defaultCounts(TimeSignature sig, StrumGrid grid) {
    if (grid == StrumGrid.sixSlot && sig.beats == 6 && sig.unit == 8) {
      return const ['1', '2', '3', '4', '5', '6'];
    }
    if (grid == StrumGrid.sevenSlot && sig.beats == 7 && sig.unit == 8) {
      return const ['1', '2', '3', '4', '5', '6', '7'];
    }
    if (grid == StrumGrid.tenSlot && sig.beats == 10 && sig.unit == 8) {
      return const ['1', '2', '3', '4', '5', '6', '7', '8', '9', '10'];
    }
    if (grid == StrumGrid.sixteenth) {
      final result = <String>[];
      for (var b = 1; b <= sig.beats; b++) {
        result.addAll(['$b', 'e', '&', 'a']);
      }
      return result;
    }
    final result = <String>[];
    for (var b = 1; b <= sig.beats; b++) {
      result.addAll(['$b', '&']);
    }
    return result;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'beatsPerMeasure': beatsPerMeasure,
        'beatUnit': beatUnit,
        'grid': grid.name,
        'strokes': strokes,
        'counts': counts,
        'isBuiltIn': isBuiltIn,
        'accentIndices': accentIndices,
        'taalName': taalName,
        'taalHindi': taalHindi,
        'grouping': grouping,
        'culturalContext': culturalContext,
        'bestFor': bestFor,
        'exampleSongs': exampleSongs,
      };

  factory StrumPattern.fromJson(Map<String, dynamic> json) {
    return StrumPattern(
      id: json['id'] as String,
      name: json['name'] as String,
      beatsPerMeasure: (json['beatsPerMeasure'] as num).toInt(),
      beatUnit: (json['beatUnit'] as num).toInt(),
      grid: StrumGrid.values.firstWhere(
        (g) => g.name == json['grid'],
        orElse: () => StrumGrid.eighth,
      ),
      strokes:
          (json['strokes'] as List<dynamic>).map((e) => e as String).toList(),
      counts:
          (json['counts'] as List<dynamic>).map((e) => e as String).toList(),
      isBuiltIn: json['isBuiltIn'] as bool? ?? false,
      accentIndices: (json['accentIndices'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
      taalName: json['taalName'] as String?,
      taalHindi: json['taalHindi'] as String?,
      grouping: json['grouping'] as String?,
      culturalContext: json['culturalContext'] as String?,
      bestFor: json['bestFor'] as String?,
      exampleSongs: (json['exampleSongs'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }

  static const List<String> _counts24_8 = ['1', '&', '2', '&'];
  static const List<String> _counts34_8 = ['1', '&', '2', '&', '3', '&'];
  static const List<String> _counts44_8 = [
    '1', '&', '2', '&', '3', '&', '4', '&'
  ];
  static const List<String> _counts44_16 = [
    '1', 'e', '&', 'a',
    '2', 'e', '&', 'a',
    '3', 'e', '&', 'a',
    '4', 'e', '&', 'a',
  ];
  static const List<String> _counts54_8 = [
    '1', '&', '2', '&', '3', '&', '4', '&', '5', '&'
  ];
  static const List<String> _counts68_6 = ['1', '2', '3', '4', '5', '6'];
  static const List<String> _counts78_7 = ['1', '2', '3', '4', '5', '6', '7'];
  static const List<String> _counts108_10 = [
    '1', '2', '3', '4', '5', '6', '7', '8', '9', '10'
  ];

  static String? idByNumericIndex(int numericId) {
    if (numericId < 1 || numericId > builtInPatterns.length) return null;
    return builtInPatterns[numericId - 1].id;
  }

  static String? nameById(String? patternId) {
    if (patternId == null) return null;
    for (final p in builtInPatterns) {
      if (p.id == patternId) return p.name;
    }
    return null;
  }

  static const List<StrumPattern> builtInPatterns = [
    // =========================================================================
    // ORIGINAL 18 BUILT-IN PATTERNS (IDs & positions 1–18 strictly preserved)
    // =========================================================================

    // 1. 4/4 Time Signature — 8th-Note Grid
    StrumPattern(
      id: 'builtin_island_strum',
      name: 'Island Strum',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', '-', 'D', 'U', '-', 'U', 'D', 'U'],
      counts: _counts44_8,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Universal Acoustic / Pop',
      bestFor: 'Mid-tempo acoustic ballads, campfire pop, sing-alongs',
      exampleSongs: ['Riptide', 'Tum Hi Ho', 'Kesariya'],
    ),
    // 2
    StrumPattern(
      id: 'builtin_classic_pop_rock',
      name: 'Classic Pop / Rock',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', 'D', 'U', '-', '-', 'U', 'D', 'U'],
      counts: _counts44_8,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Pop / Rock Acoustic',
      bestFor: 'Anthemic pop-rock choruses and classic guitar strumming',
      exampleSongs: ['Let It Be', 'Tu Tu Hai Wohi', 'Aadat'],
    ),
    // 3
    StrumPattern(
      id: 'builtin_essential_8th',
      name: 'Essential 8th-Note Groove',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', '-', 'D', 'U', 'D', 'U', 'D', 'U'],
      counts: _counts44_8,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Classic Acoustic / Pop',
      bestFor: 'Steady upbeat pop, disco-pop, and folk-rock grooves',
      exampleSongs: ['Take Me Home, Country Roads', 'Counting Stars', 'Subhanallah'],
    ),
    // 4
    StrumPattern(
      id: 'builtin_driving_rock',
      name: 'Driving Rock',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', '-', 'D', '-', 'D', 'U', 'D', 'U'],
      counts: _counts44_8,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Alt-Rock / Acoustic Rock',
      bestFor: 'Energetic rock verses and driving power-chord sections',
      exampleSongs: ['Viva La Vida', 'Zombie', 'Sadda Haq'],
    ),
    // 5
    StrumPattern(
      id: 'builtin_percussive_chuck',
      name: 'Percussive Chuck',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', 'U', 'x', 'U', 'D', 'U', 'x', 'U'],
      counts: _counts44_8,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Modern Pop / Acoustic Percussive',
      bestFor: 'Groovy backbeat songs with palm-muted snare-like chucks',
      exampleSongs: ['Shape of You', 'Tera Hone Laga Hoon', 'Balam Pichkari'],
    ),
    // 6
    StrumPattern(
      id: 'builtin_country_boom_chicka',
      name: 'Country Boom-Chicka',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', '-', 'D', 'U', 'D', '-', 'D', 'U'],
      counts: _counts44_8,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Country / Retro Acoustic',
      bestFor: 'Alternating bass-strum country and retro walking grooves',
      exampleSongs: ['Folsom Prison Blues', 'Jolene', 'Papa Kehte Hain'],
    ),
    // 7
    StrumPattern(
      id: 'builtin_reggae_offbeat',
      name: 'Reggae / Funk Off-Beat',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['-', 'U', '-', 'U', '-', 'U', '-', 'U'],
      counts: _counts44_8,
      isBuiltIn: true,
      accentIndices: [1, 3, 5, 7],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Reggae / Ska / Funk',
      bestFor: 'Crisp off-beat skank on every "&" count',
      exampleSongs: ['Three Little Birds', 'One Love', 'Dil Chahta Hai'],
    ),
    // 8. 4/4 Time Signature — 16th-Note Grid
    StrumPattern(
      id: 'builtin_all_downstrokes_16',
      name: 'All Downstrokes (16th)',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.sixteenth,
      strokes: [
        'D', '-', 'D', '-',
        'D', '-', 'D', '-',
        'D', '-', 'D', '-',
        'D', '-', 'D', '-',
      ],
      counts: _counts44_16,
      isBuiltIn: true,
      accentIndices: [0, 4, 8, 12],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Punk / Driving Rock',
      bestFor: 'Consistent steady downstroke stamina and punk/rock riffs',
      exampleSongs: ['Horse with No Name', 'Blitzkrieg Bop'],
    ),
    // 9
    StrumPattern(
      id: 'builtin_slow_ballad_16',
      name: 'Slow Ballad (16th Feel)',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.sixteenth,
      strokes: [
        'D', '-', '-', '-',
        'D', '-', 'U', '-',
        '-', '-', 'U', '-',
        'D', '-', 'D', 'U',
      ],
      counts: _counts44_16,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Slow Acoustic Ballad',
      bestFor: 'Spacious slow romantic and unplugged ballads',
      exampleSongs: ['All of Me', 'Someone Like You', 'Agar Tum Saath Ho'],
    ),
    // 10 (region-neutral name preserved!)
    StrumPattern(
      id: 'builtin_syncopated_a',
      name: '16th Acoustic Pop Groove',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.sixteenth,
      strokes: [
        'D', '-', '-', '-',
        'D', '-', '-', 'U',
        '-', 'U', 'D', '-',
        'D', '-', 'D', 'U',
      ],
      counts: _counts44_16,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Contemporary Acoustic Pop',
      bestFor: 'Syncopated modern acoustic pop grooves',
      exampleSongs: ['Photograph', 'Yellow', 'Tum Se Hi'],
    ),
    // 11
    StrumPattern(
      id: 'builtin_syncopated_b',
      name: '16th Syncopated Acoustic Strum',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.sixteenth,
      strokes: [
        'D', '-', '-', 'U',
        '-', 'U', 'D', '-',
        '-', 'U', '-', 'D',
        'D', '-', 'D', 'U',
      ],
      counts: _counts44_16,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Contemporary Acoustic Pop',
      bestFor: 'Flowing 16th-note acoustic pop with light push accents',
      exampleSongs: ['Stay With Me', 'Chasing Cars', 'Ranjha'],
    ),
    // 12
    StrumPattern(
      id: 'builtin_syncopated_c',
      name: '16th Driving Folk-Rock Strum',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.sixteenth,
      strokes: [
        'D', '-', '-', 'U',
        'D', 'U', 'D', '-',
        '-', 'U', 'D', 'U',
        'D', '-', 'D', 'U',
      ],
      counts: _counts44_16,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Folk-Rock / Acoustic Anthem',
      bestFor: 'Full-bodied 16th-note acoustic rock strumming',
      exampleSongs: ['Wonderwall', 'Ho Hey', 'Masakali'],
    ),
    // 13. 3/4 Time Signature — 8th-Note Grid
    StrumPattern(
      id: 'builtin_waltz_34',
      name: '3/4 Waltz Strum',
      beatsPerMeasure: 3,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', '-', 'D', 'U', 'D', 'U'],
      counts: _counts34_8,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Dadra Taal',
      taalHindi: 'दादरा ताल',
      grouping: '3 + 3',
      culturalContext: 'Classic Waltz / Acoustic',
      bestFor: 'Smooth 3/4 waltz songs and romantic ballads',
      exampleSongs: ['Piano Man', 'Lag Jaa Gale', 'Ek Pyar Ka Nagma Hai'],
    ),
    // 14. 6/8 Time Signature — 6-Slot Grid (accents on 1 & 4)
    StrumPattern(
      id: 'builtin_rolling_ballad_68',
      name: '6/8 Rolling Ballad',
      beatsPerMeasure: 6,
      beatUnit: 8,
      grid: StrumGrid.sixSlot,
      strokes: ['D', '-', '-', 'D', 'U', 'D'],
      counts: _counts68_6,
      isBuiltIn: true,
      accentIndices: [0, 3],
      taalName: 'Dadra Feel (6/8)',
      taalHindi: 'दादरा ताल',
      grouping: '3 + 3',
      culturalContext: 'Slow Ballad / Acoustic',
      bestFor: 'Swinging 6/8 power ballads and slow rock grooves',
      exampleSongs: ['Perfect', 'Nothing Else Matters', 'Iktara'],
    ),
    // 15. Indian Taal — Keherwa Bhajan / Qawwali Groove (4/4)
    StrumPattern(
      id: 'builtin_keherwa_44',
      name: 'Keherwa Bhajan / Qawwali Groove',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', '-', 'D', 'U', 'x', 'U', 'D', 'U'],
      counts: _counts44_8,
      isBuiltIn: true,
      accentIndices: [0, 4],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Classic Devotional / Qawwali / Folk',
      bestFor: 'Bhajans, qawwalis, and percussive acoustic folk grooves',
      exampleSongs: ['Kun Faya Kun', 'Bhar Do Jholi Meri'],
    ),
    // 16. Indian Taal — Dadra Classical / Ghazal Strum (3/4)
    StrumPattern(
      id: 'builtin_dadra_34',
      name: 'Dadra Classical / Ghazal Strum',
      beatsPerMeasure: 3,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', '-', 'U', 'D', 'U', '-'],
      counts: _counts34_8,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Dadra Taal',
      taalHindi: 'दादरा ताल',
      grouping: '3 + 3',
      culturalContext: 'Ghazal / Semi-Classical',
      bestFor: 'Broken 3/4 waltz and expressive ghazal accompaniment',
      exampleSongs: ['Chupke Chupke Raat Din'],
    ),
    // 17. Indian Taal — Rupak Taal 7/8 Groove (3 + 2 + 2; accents on 1, 4, 6)
    StrumPattern(
      id: 'builtin_rupak_78',
      name: 'Rupak Taal 7/8 Groove',
      beatsPerMeasure: 7,
      beatUnit: 8,
      grid: StrumGrid.sevenSlot,
      strokes: ['D', '-', 'U', 'D', '-', 'D', '-'],
      counts: _counts78_7,
      isBuiltIn: true,
      accentIndices: [0, 3, 5],
      taalName: 'Rupak Taal',
      taalHindi: 'रूपक ताल',
      grouping: '3 + 2 + 2',
      culturalContext: 'Hindustani Classical / Odd Meter',
      bestFor: 'Sparse cycle with crisp lift · accents on 1, 4, 6',
    ),
    // 18. Indian Taal — Jhaptaal 10/8 Groove (2 + 3 + 2 + 3; accents on 1, 3, 6, 8)
    StrumPattern(
      id: 'builtin_jhaptaal_108',
      name: 'Jhaptaal 10/8 Groove',
      beatsPerMeasure: 10,
      beatUnit: 8,
      grid: StrumGrid.tenSlot,
      strokes: ['D', '-', 'D', '-', 'U', 'D', '-', 'D', '-', 'U'],
      counts: _counts108_10,
      isBuiltIn: true,
      accentIndices: [0, 2, 5, 7],
      taalName: 'Jhaptaal',
      taalHindi: 'झपताल',
      grouping: '2 + 3 + 2 + 3',
      culturalContext: 'Hindustani Classical / Compound Odd Meter',
      bestFor: 'Sparse cycle with stately sway · accents on 1, 3, 6, 8',
    ),

    // =========================================================================
    // NEW BUILT-IN PATTERNS (24 unique additions; 4 exact dupes skipped)
    // =========================================================================

    // --- 4/4 8th-Note Grid ---
    StrumPattern(
      id: 'builtin_quarter_pulse',
      name: 'Quarter-Note Pulse',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', '-', 'D', '-', 'D', '-', 'D', '-'],
      counts: _counts44_8,
      isBuiltIn: true,
      accentIndices: [0, 4],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Beginner Acoustic / Universal',
      bestFor: 'Chord-change practice and steady quarter-note timing',
    ),
    StrumPattern(
      id: 'builtin_all_downstrokes_8',
      name: 'Straight 8th Downstrokes',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', 'D', 'D', 'D', 'D', 'D', 'D', 'D'],
      counts: _counts44_8,
      isBuiltIn: true,
      accentIndices: [0, 4],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Rock / Punk Acoustic',
      bestFor: 'Driving even 8th-note momentum and picking endurance',
    ),
    StrumPattern(
      id: 'builtin_halftime_rock',
      name: 'Half-Time Rock Anthem',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', '-', '-', '-', 'D', '-', 'D', 'U'],
      counts: _counts44_8,
      isBuiltIn: true,
      accentIndices: [0, 4],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Slow Rock / Anthem',
      bestFor: 'Wide open half-time grooves and heavy chorus entries',
    ),
    StrumPattern(
      id: 'builtin_pop_punk_8',
      name: 'Pop-Punk Driving 8ths',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', 'D', 'D', 'D', 'D', 'D', 'D', 'U'],
      counts: _counts44_8,
      isBuiltIn: true,
      accentIndices: [0, 4],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Pop-Punk / High-Energy Rock',
      bestFor: 'Fast upbeat choruses with an upbeat turnaround pickup',
    ),
    StrumPattern(
      id: 'builtin_qawwali_fast_keherwa',
      name: 'Fast Qawwali / Sufi Keherwa',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', '-', 'U', 'x', 'D', '-', 'U', 'x'],
      counts: _counts44_8,
      isBuiltIn: true,
      accentIndices: [0, 4],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Sufi / Qawwali Percussive',
      bestFor: 'Uptempo Sufi/qawwali clapping feel with crisp percussive chucks',
      exampleSongs: ['Dama Dam Mast Kalandar'],
    ),

    // --- 4/4 16th-Note Grid ---
    StrumPattern(
      id: 'builtin_funk_scratch_16',
      name: 'Funk 16th Scratch',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.sixteenth,
      strokes: [
        'D', 'U', 'x', 'U',
        'D', 'U', 'x', 'U',
        'D', 'U', 'x', 'U',
        'D', 'U', 'x', 'U',
      ],
      counts: _counts44_16,
      isBuiltIn: true,
      accentIndices: [0, 4, 8, 12],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Disco / Funk Groove',
      bestFor: 'Tight muted 16th-note disco and funk rhythm guitar',
      exampleSongs: ['Bachna Ae Haseeno'],
    ),
    StrumPattern(
      id: 'builtin_modern_pop_16',
      name: 'Modern Pop 16th Groove',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.sixteenth,
      strokes: [
        'D', '-', 'D', 'U',
        '-', 'U', 'D', 'U',
        'D', '-', 'D', 'U',
        '-', 'U', 'D', 'U',
      ],
      counts: _counts44_16,
      isBuiltIn: true,
      accentIndices: [0, 8],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Modern Pop / Acoustic',
      bestFor: 'Double-time island feel for crisp upbeat pop arrangements',
    ),
    StrumPattern(
      id: 'builtin_sparse_ballad_16',
      name: 'Sparse Broken 16th Ballad',
      beatsPerMeasure: 4,
      beatUnit: 4,
      grid: StrumGrid.sixteenth,
      strokes: [
        'D', '-', '-', '-',
        'D', '-', 'U', '-',
        'D', '-', '-', '-',
        'D', '-', 'U', '-',
      ],
      counts: _counts44_16,
      isBuiltIn: true,
      accentIndices: [0, 8],
      taalName: 'Keherwa Taal',
      taalHindi: 'कहरवा ताल',
      grouping: '4 + 4',
      culturalContext: 'Minimalist Acoustic Ballad',
      bestFor: 'Gentle breathing room in verses before lifting into the chorus',
    ),

    // --- 3/4 8th-Note Grid ---
    StrumPattern(
      id: 'builtin_waltz_basic_34',
      name: 'Basic Waltz Bass-Strum',
      beatsPerMeasure: 3,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', '-', 'D', '-', 'D', '-'],
      counts: _counts34_8,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Dadra Taal',
      taalHindi: 'दादरा ताल',
      grouping: '3 + 3',
      culturalContext: 'Beginner Waltz / Folk',
      bestFor: 'Warm, relaxed folk sway on beats 1, 2, 3',
    ),
    StrumPattern(
      id: 'builtin_folk_sway_34',
      name: 'Folk / Country 3/4 Sway',
      beatsPerMeasure: 3,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', '-', 'D', 'U', '-', 'U'],
      counts: _counts34_8,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Dadra Taal',
      taalHindi: 'दादरा ताल',
      grouping: '3 + 3',
      culturalContext: 'Folk / Country Waltz',
      bestFor: 'Warm swaying folk and storytelling ballads',
    ),
    StrumPattern(
      id: 'builtin_driving_34',
      name: 'Driving 3/4 Acoustic',
      beatsPerMeasure: 3,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', 'D', 'U', 'D', 'U', 'D'],
      counts: _counts34_8,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Dadra Taal',
      taalHindi: 'दादरा ताल',
      grouping: '3 + 3',
      culturalContext: 'Energetic Acoustic Waltz',
      bestFor: 'Full-sounding choruses and climactic builds',
    ),

    // --- 6/8 Compound Duple Grid (accents on beats 1 & 4 -> indices 0, 3) ---
    StrumPattern(
      id: 'builtin_sparse_68',
      name: 'Slow 6/8 Sparse Pulse',
      beatsPerMeasure: 6,
      beatUnit: 8,
      grid: StrumGrid.sixSlot,
      strokes: ['D', '-', '-', 'D', '-', '-'],
      counts: _counts68_6,
      isBuiltIn: true,
      accentIndices: [0, 3],
      taalName: 'Dadra Feel (6/8)',
      taalHindi: 'दादरा ताल',
      grouping: '3 + 3',
      culturalContext: 'Minimalist Ballad / Intro',
      bestFor: 'Slow sparse 6/8 intros and sustained chord swells',
      exampleSongs: ['Hallelujah'],
    ),
    StrumPattern(
      id: 'builtin_arpeggio_sweep_68',
      name: '6/8 Arpeggio Sweep',
      beatsPerMeasure: 6,
      beatUnit: 8,
      grid: StrumGrid.sixSlot,
      strokes: ['D', 'D', 'U', 'D', 'D', 'U'],
      counts: _counts68_6,
      isBuiltIn: true,
      accentIndices: [0, 3],
      taalName: 'Dadra Feel (6/8)',
      taalHindi: 'दादरा ताल',
      grouping: '3 + 3',
      culturalContext: 'Acoustic Ballad / Folk',
      bestFor: 'Flowing 6/8 triplet feel without fingerpicking',
    ),
    StrumPattern(
      id: 'builtin_folk_gallop_68',
      name: '6/8 Folk Gallop / Jig',
      beatsPerMeasure: 6,
      beatUnit: 8,
      grid: StrumGrid.sixSlot,
      strokes: ['D', '-', 'U', 'D', '-', 'U'],
      counts: _counts68_6,
      isBuiltIn: true,
      accentIndices: [0, 3],
      taalName: 'Dadra Feel (6/8)',
      taalHindi: 'दादरा ताल',
      grouping: '3 + 3',
      culturalContext: 'Folk / Jig / Acoustic',
      bestFor: 'Light lilting 6/8 gallop and Celtic-inspired folk grooves',
    ),
    StrumPattern(
      id: 'builtin_driving_rock_68',
      name: '6/8 Driving Rock',
      beatsPerMeasure: 6,
      beatUnit: 8,
      grid: StrumGrid.sixSlot,
      strokes: ['D', '-', 'D', 'D', 'U', 'D'],
      counts: _counts68_6,
      isBuiltIn: true,
      accentIndices: [0, 3],
      taalName: 'Dadra Feel (6/8)',
      taalHindi: 'दादरा ताल',
      grouping: '3 + 3',
      culturalContext: 'Rock Ballad / Anthem',
      bestFor: 'Punchy 6/8 rock choruses with forward momentum',
    ),

    // --- 2/4 8th-Note Grid (4 tokens: 1 & 2 &) ---
    StrumPattern(
      id: 'builtin_march_basic_24',
      name: '2/4 Beginner March',
      beatsPerMeasure: 2,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', '-', 'D', '-'],
      counts: _counts24_8,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Dhumali Feel',
      taalHindi: 'धूमाली ताल',
      grouping: '2 + 2',
      culturalContext: 'March / Beginner Rhythm',
      bestFor: 'Simple two-beat march pulse and clean timing drills',
    ),
    StrumPattern(
      id: 'builtin_march_polka_24',
      name: '2/4 March / Polka',
      beatsPerMeasure: 2,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', '-', 'D', 'U'],
      counts: _counts24_8,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Dhumali Feel',
      taalHindi: 'धूमाली ताल',
      grouping: '2 + 2',
      culturalContext: 'Folk / Polka / March',
      bestFor: 'Lively two-step polka and folk dance rhythms',
    ),
    StrumPattern(
      id: 'builtin_country_two_step_24',
      name: '2/4 Country Two-Step',
      beatsPerMeasure: 2,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', 'U', 'D', 'U'],
      counts: _counts24_8,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Dhumali Feel',
      taalHindi: 'धूमाली ताल',
      grouping: '2 + 2',
      culturalContext: 'Country / Bluegrass',
      bestFor: 'Brisk continuous two-step strumming',
    ),
    StrumPattern(
      id: 'builtin_retro_bounce_24',
      name: '2/4 Retro Bounce',
      beatsPerMeasure: 2,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', 'x', 'D', 'U'],
      counts: _counts24_8,
      isBuiltIn: true,
      accentIndices: [0],
      taalName: 'Dhumali Feel',
      taalHindi: 'धूमाली ताल',
      grouping: '2 + 2',
      culturalContext: 'Vintage Swing / Retro Film Pop',
      bestFor: 'Playful bouncy two-beat grooves with a quick chuck',
    ),

    // --- 5/4 8th-Note Grid (10 tokens: 1 & 2 & 3 & 4 & 5 &) ---
    StrumPattern(
      id: 'builtin_jazz_prog_54_32',
      name: '5/4 Jazz / Prog (3+2)',
      beatsPerMeasure: 5,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', '-', 'D', 'U', 'D', '-', 'D', '-', 'D', 'U'],
      counts: _counts54_8,
      isBuiltIn: true,
      accentIndices: [0, 6], // Beats 1 & 4
      grouping: '3 + 2',
      culturalContext: 'Jazz / Progressive Rock',
      bestFor: 'Classic 3+2 five-four swing and odd-meter riffs',
      exampleSongs: ['Take Five'],
    ),
    StrumPattern(
      id: 'builtin_half_jhaptaal_54_23',
      name: '5/4 Prog / Half-Jhaptaal (2+3)',
      beatsPerMeasure: 5,
      beatUnit: 4,
      grid: StrumGrid.eighth,
      strokes: ['D', '-', 'D', 'U', 'D', '-', 'D', 'U', 'D', '-'],
      counts: _counts54_8,
      isBuiltIn: true,
      accentIndices: [0, 4], // Beats 1 & 3
      taalName: 'Half-Jhaptaal Feel',
      taalHindi: 'झपताल',
      grouping: '2 + 3',
      culturalContext: 'Progressive / Classical Odd Meter',
      bestFor: 'Half-cycle of 10-beat Jhaptaal (2+3) and asymmetric prog grooves',
    ),

    // --- 7/8 Odd Meter Grid (7 tokens) ---
    StrumPattern(
      id: 'builtin_asymmetric_78_223',
      name: '7/8 Asymmetric (2+2+3)',
      beatsPerMeasure: 7,
      beatUnit: 8,
      grid: StrumGrid.sevenSlot,
      strokes: ['D', '-', 'D', '-', 'D', 'U', 'D'],
      counts: _counts78_7,
      isBuiltIn: true,
      accentIndices: [0, 2, 4], // Beats 1, 3, 5
      grouping: '2 + 2 + 3',
      culturalContext: 'Balkan / Prog Rock',
      bestFor: 'Driving asymmetric folk and prog groove · accents on 1, 3, 5',
    ),
    StrumPattern(
      id: 'builtin_balkan_driving_78',
      name: '7/8 Balkan Driving (2+2+3)',
      beatsPerMeasure: 7,
      beatUnit: 8,
      grid: StrumGrid.sevenSlot,
      strokes: ['D', 'U', 'D', 'U', 'D', '-', 'U'],
      counts: _counts78_7,
      isBuiltIn: true,
      accentIndices: [0, 2, 4], // Beats 1, 3, 5
      grouping: '2 + 2 + 3',
      culturalContext: 'Balkan / Prog Rock',
      bestFor: 'Up-tempo dance groove with alternate motion · accents on 1, 3, 5',
    ),

    // --- 10/8 Compound Odd Grid (10 tokens, Jhaptaal 2+3+2+3, accents 1,3,6,8) ---
    StrumPattern(
      id: 'builtin_jhaptaal_flowing_108',
      name: '10/8 Jhaptaal Flowing (2+3+2+3)',
      beatsPerMeasure: 10,
      beatUnit: 8,
      grid: StrumGrid.tenSlot,
      strokes: ['D', 'U', 'D', '-', 'U', 'D', 'U', 'D', '-', 'U'],
      counts: _counts108_10,
      isBuiltIn: true,
      accentIndices: [0, 2, 5, 7], // Beats 1, 3, 6, 8
      taalName: 'Jhaptaal',
      taalHindi: 'झपताल',
      grouping: '2 + 3 + 2 + 3',
      culturalContext: 'Hindustani Classical / Compound Odd Meter',
      bestFor: 'Flowing classical cycle with full subdivision lift',
    ),
  ];
}
