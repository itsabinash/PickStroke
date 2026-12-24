import 'metronome_models.dart';
import 'strum_pattern.dart';

class PracticePreset {
  final String id;
  final String name;
  final String? movie; // Album / movie source metadata
  final String? artist;
  final String? packId;
  final String? language; // "en" | "hi" | null
  final int startBpm;
  final int targetBpm;
  final int? halfTimeBpm;
  final int stepIncrement;
  final int stepIntervalSeconds;
  final int beatsPerMeasure;
  final int beatUnit;
  final EndBehavior endBehavior;
  final bool isBuiltIn;
  final bool isCustomUserPreset;
  final bool isStrummingEnabled;
  final String? strummingPatternId;
  final String? strummingPatternName;
  final String? songKey;
  final String? chordChartText;
  final int transposeOffset;
  final BpmSource bpmSource;
  final BpmStatus bpmStatus;
  final String? reviewNote;
  final String? sourceTrackId;
  final String? replacesPresetId;
  final String? sectionHint;
  final String? difficulty;
  final List<String> regionTags;

  const PracticePreset({
    required this.id,
    required this.name,
    this.movie,
    this.artist,
    this.packId,
    this.language,
    required this.startBpm,
    required this.targetBpm,
    this.halfTimeBpm,
    required this.stepIncrement,
    required this.stepIntervalSeconds,
    this.beatsPerMeasure = 4,
    this.beatUnit = 4,
    this.endBehavior = EndBehavior.holdAtMax,
    this.isBuiltIn = false,
    this.isCustomUserPreset = true,
    this.isStrummingEnabled = false,
    this.strummingPatternId,
    this.strummingPatternName,
    this.songKey,
    this.chordChartText,
    this.transposeOffset = 0,
    this.bpmSource = BpmSource.userCustom,
    this.bpmStatus = BpmStatus.unverified,
    this.reviewNote,
    this.sourceTrackId,
    this.replacesPresetId,
    this.sectionHint,
    this.difficulty,
    this.regionTags = const [],
  });

  SpeedTrainerConfig toSpeedTrainerConfig() {
    return SpeedTrainerConfig(
      startBpm: startBpm,
      targetBpm: targetBpm,
      stepIncrement: stepIncrement,
      stepIntervalSeconds: stepIntervalSeconds,
      endBehavior: endBehavior,
    );
  }

  TimeSignature get timeSignature => TimeSignature(beatsPerMeasure, beatUnit);

  String get bpmRangeLabel => '$startBpm → $targetBpm BPM';

  String get summary =>
      '$startBpm–$targetBpm BPM  •  +$stepIncrement BPM / ${stepIntervalSeconds}s  •  $beatsPerMeasure/$beatUnit';

  /// Subtitle combining artist and movie/album if present.
  String? get subtitleLabel {
    final parts = <String>[
      if (artist != null && artist!.trim().isNotEmpty) artist!.trim(),
      if (movie != null && movie!.trim().isNotEmpty) movie!.trim(),
    ];
    if (parts.isEmpty) return null;
    return parts.join(' • ');
  }

  /// Always prefers live StrumPattern name by canonical ID so renamed patterns stay current.
  String get displayPatternLabel {
    if (!isStrummingEnabled) return 'Metronome Only';
    final liveName = StrumPattern.nameById(strummingPatternId);
    if (liveName != null && liveName.isNotEmpty) return liveName;
    if (strummingPatternName != null && strummingPatternName!.trim().isNotEmpty) {
      return strummingPatternName!;
    }
    return 'Metronome Only';
  }

  PracticePreset copyWith({
    String? id,
    String? name,
    String? movie,
    String? artist,
    String? packId,
    String? language,
    int? startBpm,
    int? targetBpm,
    int? halfTimeBpm,
    int? stepIncrement,
    int? stepIntervalSeconds,
    int? beatsPerMeasure,
    int? beatUnit,
    EndBehavior? endBehavior,
    bool? isBuiltIn,
    bool? isCustomUserPreset,
    bool? isStrummingEnabled,
    String? strummingPatternId,
    String? strummingPatternName,
    String? songKey,
    String? chordChartText,
    int? transposeOffset,
    BpmSource? bpmSource,
    BpmStatus? bpmStatus,
    String? reviewNote,
    String? sourceTrackId,
    String? replacesPresetId,
    String? sectionHint,
    String? difficulty,
    List<String>? regionTags,
  }) {
    return PracticePreset(
      id: id ?? this.id,
      name: name ?? this.name,
      movie: movie ?? this.movie,
      artist: artist ?? this.artist,
      packId: packId ?? this.packId,
      language: language ?? this.language,
      startBpm: startBpm ?? this.startBpm,
      targetBpm: targetBpm ?? this.targetBpm,
      halfTimeBpm: halfTimeBpm ?? this.halfTimeBpm,
      stepIncrement: stepIncrement ?? this.stepIncrement,
      stepIntervalSeconds: stepIntervalSeconds ?? this.stepIntervalSeconds,
      beatsPerMeasure: beatsPerMeasure ?? this.beatsPerMeasure,
      beatUnit: beatUnit ?? this.beatUnit,
      endBehavior: endBehavior ?? this.endBehavior,
      isBuiltIn: isBuiltIn ?? this.isBuiltIn,
      isCustomUserPreset: isCustomUserPreset ?? this.isCustomUserPreset,
      isStrummingEnabled: isStrummingEnabled ?? this.isStrummingEnabled,
      strummingPatternId: strummingPatternId ?? this.strummingPatternId,
      strummingPatternName: strummingPatternName ?? this.strummingPatternName,
      songKey: songKey ?? this.songKey,
      chordChartText: chordChartText ?? this.chordChartText,
      transposeOffset: transposeOffset ?? this.transposeOffset,
      bpmSource: bpmSource ?? this.bpmSource,
      bpmStatus: bpmStatus ?? this.bpmStatus,
      reviewNote: reviewNote ?? this.reviewNote,
      sourceTrackId: sourceTrackId ?? this.sourceTrackId,
      replacesPresetId: replacesPresetId ?? this.replacesPresetId,
      sectionHint: sectionHint ?? this.sectionHint,
      difficulty: difficulty ?? this.difficulty,
      regionTags: regionTags ?? this.regionTags,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'movie': movie,
        'artist': artist,
        'packId': packId,
        'language': language,
        'startBpm': startBpm,
        'targetBpm': targetBpm,
        'halfTimeBpm': halfTimeBpm,
        'stepIncrement': stepIncrement,
        'stepIntervalSeconds': stepIntervalSeconds,
        'beatsPerMeasure': beatsPerMeasure,
        'beatUnit': beatUnit,
        'endBehavior': endBehavior.name,
        'isBuiltIn': isBuiltIn,
        'isCustomUserPreset': isCustomUserPreset,
        'isStrummingEnabled': isStrummingEnabled,
        'strummingPatternId': strummingPatternId,
        'strummingPatternName': strummingPatternName,
        'songKey': songKey,
        'chordChartText': chordChartText,
        'transposeOffset': transposeOffset,
        'bpmSource': bpmSource.name,
        'bpmStatus': bpmStatus.name,
        'reviewNote': reviewNote,
        'sourceTrackId': sourceTrackId,
        'replacesPresetId': replacesPresetId,
        'sectionHint': sectionHint,
        'difficulty': difficulty,
        'regionTags': regionTags,
      };

  factory PracticePreset.fromJson(Map<String, dynamic> json) {
    final isBuiltIn = json['isBuiltIn'] as bool? ?? false;
    final isCustom = (json['isCustomUserPreset'] as bool?) ?? !isBuiltIn;
    final strummingEnabled = (json['isStrummingEnabled'] as bool?) ??
        (json['strumGuideEnabled'] as bool?) ??
        false;
    final patternId = strummingEnabled
        ? ((json['strummingPatternId'] as String?) ??
            (json['strumPatternId'] as String?))
        : null;
    final fallbackSource =
        isCustom ? BpmSource.userCustom : BpmSource.curatedUnverified;

    return PracticePreset(
      id: json['id'] as String,
      name: json['name'] as String,
      movie: json['movie'] as String?,
      artist: json['artist'] as String?,
      packId: json['packId'] as String?,
      language: json['language'] as String?,
      startBpm: (json['startBpm'] as num).toInt(),
      targetBpm: (json['targetBpm'] as num).toInt(),
      halfTimeBpm: (json['halfTimeBpm'] as num?)?.toInt(),
      stepIncrement: (json['stepIncrement'] as num).toInt(),
      stepIntervalSeconds: (json['stepIntervalSeconds'] as num).toInt(),
      beatsPerMeasure: (json['beatsPerMeasure'] as num?)?.toInt() ?? 4,
      beatUnit: (json['beatUnit'] as num?)?.toInt() ?? 4,
      endBehavior: EndBehavior.values.firstWhere(
        (e) => e.name == json['endBehavior'],
        orElse: () => EndBehavior.holdAtMax,
      ),
      isBuiltIn: isBuiltIn,
      isCustomUserPreset: isCustom,
      isStrummingEnabled: strummingEnabled,
      strummingPatternId: patternId,
      strummingPatternName: strummingEnabled
          ? (StrumPattern.nameById(patternId) ??
              json['strummingPatternName'] as String?)
          : null,
      songKey: json['songKey'] as String?,
      chordChartText: json['chordChartText'] as String?,
      transposeOffset: (json['transposeOffset'] as num?)?.toInt() ?? 0,
      bpmSource: BpmSource.fromName(json['bpmSource'] as String?) ?? fallbackSource,
      bpmStatus: BpmStatus.fromName(json['bpmStatus'] as String?),
      reviewNote: json['reviewNote'] as String?,
      sourceTrackId: json['sourceTrackId'] as String?,
      replacesPresetId: json['replacesPresetId'] as String?,
      sectionHint: json['sectionHint'] as String?,
      difficulty: json['difficulty'] as String?,
      regionTags: (json['regionTags'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}
