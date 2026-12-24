class GuitarString {
  final int stringNumber; // 6 (thickest) to 1 (thinnest)
  final String noteName; // e.g., E2, A2, D3, G3, B3, E4
  final String shortLabel; // e.g., E, A, D, G, B, e
  final double frequency;

  const GuitarString({
    required this.stringNumber,
    required this.noteName,
    required this.shortLabel,
    required this.frequency,
  });
}

enum GuitarTuningPreset {
  standard,
  dropD,
}

class GuitarTuning {
  final GuitarTuningPreset preset;
  final String name;
  final List<GuitarString> strings;

  const GuitarTuning({
    required this.preset,
    required this.name,
    required this.strings,
  });

  static const GuitarTuning standard = GuitarTuning(
    preset: GuitarTuningPreset.standard,
    name: 'Standard',
    strings: [
      GuitarString(stringNumber: 6, noteName: 'E2', shortLabel: 'E', frequency: 82.41),
      GuitarString(stringNumber: 5, noteName: 'A2', shortLabel: 'A', frequency: 110.00),
      GuitarString(stringNumber: 4, noteName: 'D3', shortLabel: 'D', frequency: 146.83),
      GuitarString(stringNumber: 3, noteName: 'G3', shortLabel: 'G', frequency: 196.00),
      GuitarString(stringNumber: 2, noteName: 'B3', shortLabel: 'B', frequency: 246.94),
      GuitarString(stringNumber: 1, noteName: 'E4', shortLabel: 'e', frequency: 329.63),
    ],
  );

  static const GuitarTuning dropD = GuitarTuning(
    preset: GuitarTuningPreset.dropD,
    name: 'Drop D',
    strings: [
      GuitarString(stringNumber: 6, noteName: 'D2', shortLabel: 'D', frequency: 73.42),
      GuitarString(stringNumber: 5, noteName: 'A2', shortLabel: 'A', frequency: 110.00),
      GuitarString(stringNumber: 4, noteName: 'D3', shortLabel: 'D', frequency: 146.83),
      GuitarString(stringNumber: 3, noteName: 'G3', shortLabel: 'G', frequency: 196.00),
      GuitarString(stringNumber: 2, noteName: 'B3', shortLabel: 'B', frequency: 246.94),
      GuitarString(stringNumber: 1, noteName: 'E4', shortLabel: 'e', frequency: 329.63),
    ],
  );

  static GuitarTuning byPreset(GuitarTuningPreset preset) =>
      preset == GuitarTuningPreset.dropD ? dropD : standard;
}

class PitchResult {
  final double frequency;
  final String noteName; // e.g., E2, C#3
  final String pitchClass; // e.g., E, C#
  final int octave;
  final double cents; // -50.0 to +50.0
  final double confidence; // 0.0 to 1.0

  const PitchResult({
    required this.frequency,
    required this.noteName,
    required this.pitchClass,
    required this.octave,
    required this.cents,
    required this.confidence,
  });

  bool get isInTune => cents.abs() <= 3.0;
}
