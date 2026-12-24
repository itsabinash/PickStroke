enum ScaleCategory {
  essentials('Essentials'),
  modes('Western Modes'),
  hindustaniThaats('Hindustani Thaats');

  final String label;
  const ScaleCategory(this.label);
}

enum ScaleLabelMode {
  both('Both'),
  western('Western'),
  thaat('Thaat');

  final String label;
  const ScaleLabelMode(this.label);
}

/// 12 chromatic root keys with guitar-friendly display labels.
class RootKey {
  final int pitchClass; // 0 = C .. 11 = B
  final String label;
  final String letter; // Base diatonic letter ('C'..'B')
  final int letterAccidental; // -1 flat, 0 natural, +1 sharp

  const RootKey({
    required this.pitchClass,
    required this.label,
    required this.letter,
    required this.letterAccidental,
  });

  /// Displayed first on the compact key selector row.
  static const List<RootKey> all = [
    RootKey(pitchClass: 0, label: 'C', letter: 'C', letterAccidental: 0),
    RootKey(pitchClass: 7, label: 'G', letter: 'G', letterAccidental: 0),
    RootKey(pitchClass: 2, label: 'D', letter: 'D', letterAccidental: 0),
    RootKey(pitchClass: 9, label: 'A', letter: 'A', letterAccidental: 0),
    RootKey(pitchClass: 4, label: 'E', letter: 'E', letterAccidental: 0),
    RootKey(pitchClass: 5, label: 'F', letter: 'F', letterAccidental: 0),
    RootKey(pitchClass: 10, label: 'Bb', letter: 'B', letterAccidental: -1),
    RootKey(pitchClass: 3, label: 'Eb', letter: 'E', letterAccidental: -1),
    RootKey(pitchClass: 8, label: 'Ab', letter: 'A', letterAccidental: -1),
    RootKey(pitchClass: 1, label: 'Db', letter: 'D', letterAccidental: -1),
    RootKey(pitchClass: 6, label: 'F#', letter: 'F', letterAccidental: 1),
    RootKey(pitchClass: 11, label: 'B', letter: 'B', letterAccidental: 0),
  ];

  static RootKey byPitchClass(int pc) {
    final norm = ((pc % 12) + 12) % 12;
    return all.firstWhere(
      (k) => k.pitchClass == norm,
      orElse: () => all.first,
    );
  }
}

class ScaleDefinition {
  final String id;
  final String westernName;
  final String? thaatName;
  final String? thaatDevanagari;
  final ScaleCategory category;
  final List<int> intervals; // Unique sorted semitone offsets from root 0
  final String? sargamFormula;
  final String mood;
  final String? familyNote;

  const ScaleDefinition({
    required this.id,
    required this.westernName,
    this.thaatName,
    this.thaatDevanagari,
    required this.category,
    required this.intervals,
    this.sargamFormula,
    required this.mood,
    this.familyNote,
  });

  bool get isThaat => thaatName != null;
  int get noteCount => intervals.length;

  /// Absolute pitch classes for the given chromatic [rootPitchClass].
  Set<int> pitchClassesForRoot(int rootPitchClass) {
    final r = ((rootPitchClass % 12) + 12) % 12;
    return intervals.map((i) => (r + i) % 12).toSet();
  }

  String displayName(ScaleLabelMode mode) {
    switch (mode) {
      case ScaleLabelMode.western:
        return westernName;
      case ScaleLabelMode.thaat:
        if (thaatName != null) {
          return thaatDevanagari != null
              ? '$thaatName ($thaatDevanagari)'
              : thaatName!;
        }
        return westernName;
      case ScaleLabelMode.both:
        if (thaatName != null) {
          return '$westernName · $thaatName';
        }
        return westernName;
    }
  }

  /// Concise single-line label for top pills and narrow chips.
  String shortName(ScaleLabelMode mode) {
    switch (mode) {
      case ScaleLabelMode.thaat:
        return thaatName ?? westernName;
      case ScaleLabelMode.western:
      case ScaleLabelMode.both:
        return westernName.split(' (').first;
    }
  }

  /// Degree-aware pitch speller (zero octave digits).
  ///
  /// Assigns 7-note scales cleanly to the 7 consecutive diatonic letters
  /// (`C D E F G A B`) whenever the resulting accidental stays in `b / natural / #`,
  /// so mixed scales like `C Marwa` (`C Db E F# G A B`), `C Purvi`
  /// (`C Db E F# G Ab B`), `C Todi` (`C Db Eb F# G Ab B`), and `C Bhairav`
  /// (`C Db E F G Ab B`) spell without awkward letter collisions.
  String spellMidiNote(int midiNote, int rootPitchClass) {
    const letters = ['C', 'D', 'E', 'F', 'G', 'A', 'B'];
    const letterPcs = [0, 2, 4, 5, 7, 9, 11];
    const flatNames = [
      'C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'
    ];
    const sharpNames = [
      'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'
    ];

    final rootPc = ((rootPitchClass % 12) + 12) % 12;
    final notePc = ((midiNote % 12) + 12) % 12;
    final interval = ((notePc - rootPc) + 12) % 12;
    final rootKey = RootKey.byPitchClass(rootPc);

    final degIndex = intervals.indexOf(interval);
    if (intervals.length == 7 && degIndex >= 0) {
      final rootLetterIdx = letters.indexOf(rootKey.letter);
      final targetLetterIdx = (rootLetterIdx + degIndex) % 7;
      final basePc = letterPcs[targetLetterIdx];
      var diff = notePc - basePc;
      if (diff > 6) diff -= 12;
      if (diff < -6) diff += 12;
      if (diff == 0) return letters[targetLetterIdx];
      if (diff == 1) return '${letters[targetLetterIdx]}#';
      if (diff == -1) return '${letters[targetLetterIdx]}b';
    }

    // Fallback for pentatonic, blues, or double-accidental edge cases
    final preferFlats =
        rootKey.letterAccidental < 0 || rootPc == 5 || intervals.contains(1);
    return preferFlats ? flatNames[notePc] : sharpNames[notePc];
  }

  /// Complete catalog of 17 unique semitone formulas (including all 10 Hindustani Thaats).
  static const List<ScaleDefinition> catalog = [
    // --- Essentials (plus core Thaats) ---
    ScaleDefinition(
      id: 'major_bilawal',
      westernName: 'Major (Ionian)',
      thaatName: 'Bilawal',
      thaatDevanagari: 'बिलावल',
      category: ScaleCategory.essentials,
      intervals: [0, 2, 4, 5, 7, 9, 11],
      sargamFormula: 'S R G M P D N',
      mood: 'Bright, resolved, foundational',
    ),
    ScaleDefinition(
      id: 'natural_minor_asavari',
      westernName: 'Natural Minor (Aeolian)',
      thaatName: 'Asavari',
      thaatDevanagari: 'आसावरी',
      category: ScaleCategory.essentials,
      intervals: [0, 2, 3, 5, 7, 8, 10],
      sargamFormula: 'S R g M P d n',
      mood: 'Melancholic, reflective, warm',
    ),
    ScaleDefinition(
      id: 'major_pentatonic',
      westernName: 'Major Pentatonic',
      category: ScaleCategory.essentials,
      intervals: [0, 2, 4, 7, 9],
      sargamFormula: 'S R G P D',
      mood: 'Open, singing, effortless phrasing',
      familyNote:
          'Shares pitch set with Bhupali / Deshkar family (equal-tempered scale, not a full raga).',
    ),
    ScaleDefinition(
      id: 'minor_pentatonic',
      westernName: 'Minor Pentatonic',
      category: ScaleCategory.essentials,
      intervals: [0, 3, 5, 7, 10],
      sargamFormula: 'S g M P n',
      mood: 'Punchy, vocal, expressive bends',
      familyNote:
          'Dhani / Malkauns-adjacent feel (equal-tempered scale, not a full raga).',
    ),
    ScaleDefinition(
      id: 'minor_blues',
      westernName: 'Minor Blues',
      category: ScaleCategory.essentials,
      intervals: [0, 3, 5, 6, 7, 10],
      mood: 'Gritty, soulful, tension on b5',
    ),
    ScaleDefinition(
      id: 'major_blues',
      westernName: 'Major Blues',
      category: ScaleCategory.essentials,
      intervals: [0, 2, 3, 4, 7, 9],
      mood: 'Playful, country-blues sparkle',
    ),
    ScaleDefinition(
      id: 'harmonic_minor',
      westernName: 'Harmonic Minor',
      category: ScaleCategory.essentials,
      intervals: [0, 2, 3, 5, 7, 8, 11],
      mood: 'Dramatic, classical leading tone',
    ),
    ScaleDefinition(
      id: 'melodic_minor',
      westernName: 'Melodic Minor (Asc)',
      category: ScaleCategory.essentials,
      intervals: [0, 2, 3, 5, 7, 9, 11],
      mood: 'Sleek jazz-minor color',
    ),

    // --- Western Modes (overlapping Thaats tagged cleanly) ---
    ScaleDefinition(
      id: 'lydian_kalyan',
      westernName: 'Lydian',
      thaatName: 'Kalyan',
      thaatDevanagari: 'कल्याण',
      category: ScaleCategory.modes,
      intervals: [0, 2, 4, 6, 7, 9, 11],
      sargamFormula: "S R G M' P D N",
      mood: 'Luminous, floating, raised 4th',
    ),
    ScaleDefinition(
      id: 'mixolydian_khamaj',
      westernName: 'Mixolydian',
      thaatName: 'Khamaj',
      thaatDevanagari: 'खमाज',
      category: ScaleCategory.modes,
      intervals: [0, 2, 4, 5, 7, 9, 10],
      sargamFormula: 'S R G M P D n',
      mood: 'Groovy, warm, dominant flat 7',
    ),
    ScaleDefinition(
      id: 'dorian_kafi',
      westernName: 'Dorian',
      thaatName: 'Kafi',
      thaatDevanagari: 'काफी',
      category: ScaleCategory.modes,
      intervals: [0, 2, 3, 5, 7, 9, 10],
      sargamFormula: 'S R g M P D n',
      mood: 'Smooth minor with bright 6th',
    ),
    ScaleDefinition(
      id: 'phrygian_bhairavi',
      westernName: 'Phrygian',
      thaatName: 'Bhairavi',
      thaatDevanagari: 'भैरवी',
      category: ScaleCategory.modes,
      intervals: [0, 1, 3, 5, 7, 8, 10],
      sargamFormula: 'S r g M P d n',
      mood: 'Deep, evocative, flat-2 pull',
    ),
    ScaleDefinition(
      id: 'locrian',
      westernName: 'Locrian',
      category: ScaleCategory.modes,
      intervals: [0, 1, 3, 5, 6, 8, 10],
      mood: 'Dark, unstable, diminished color',
    ),

    // --- Remaining Hindustani Parent Thaats (all 10 Thaats covered!) ---
    ScaleDefinition(
      id: 'bhairav_double_harmonic',
      westernName: 'Double Harmonic Major',
      thaatName: 'Bhairav',
      thaatDevanagari: 'भैरव',
      category: ScaleCategory.hindustaniThaats,
      intervals: [0, 1, 4, 5, 7, 8, 11],
      sargamFormula: 'S r G M P d N',
      mood: 'Majestic dawn tension, wide 3-semitone leaps',
    ),
    ScaleDefinition(
      id: 'marwa_thaat',
      westernName: 'Marwa',
      thaatName: 'Marwa',
      thaatDevanagari: 'मारवा',
      category: ScaleCategory.hindustaniThaats,
      intervals: [0, 1, 4, 6, 7, 9, 11],
      sargamFormula: "S r G M' P D N",
      mood: 'Dusk serenity, restless komal Re & tivra Ma',
    ),
    ScaleDefinition(
      id: 'purvi_thaat',
      westernName: 'Purvi',
      thaatName: 'Purvi',
      thaatDevanagari: 'पूर्वी',
      category: ScaleCategory.hindustaniThaats,
      intervals: [0, 1, 4, 6, 7, 8, 11],
      sargamFormula: "S r G M' P d N",
      mood: 'Twilight depth, poignant komal Dha',
    ),
    ScaleDefinition(
      id: 'todi_thaat',
      westernName: 'Todi',
      thaatName: 'Todi',
      thaatDevanagari: 'तोड़ी',
      category: ScaleCategory.hindustaniThaats,
      intervals: [0, 1, 3, 6, 7, 8, 11],
      sargamFormula: "S r g M' P d N",
      mood: 'Intense, meditative, dramatic intervals',
    ),
  ];

  /// Convenience list of all 10 Hindustani parent Thaats.
  static List<ScaleDefinition> get allThaats =>
      catalog.where((s) => s.isThaat).toList(growable: false);

  static ScaleDefinition byId(String id) {
    return catalog.firstWhere(
      (s) => s.id == id,
      orElse: () => catalog.first,
    );
  }
}
