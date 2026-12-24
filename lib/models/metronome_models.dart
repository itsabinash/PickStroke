enum MetronomeMode {
  continuous,
  speedTrainer,
  songPractice,
}

enum BpmSource {
  curatedVerified,
  curatedUnverified,
  deezer,
  getSongBpm,
  itunesUnknown,
  userCustom;

  static BpmSource? fromName(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    for (final v in BpmSource.values) {
      if (v.name == raw) return v;
    }
    return null;
  }
}

enum BpmStatus {
  verified,
  unverified,
  needsReview;

  static BpmStatus fromName(String? raw) {
    for (final v in BpmStatus.values) {
      if (v.name == raw) return v;
    }
    return BpmStatus.unverified;
  }
}

/// Computes a dynamic warm-up start BPM (~72.5% of [targetBpm], rounded to nearest 5).
/// Clamped >= 30 and strictly < [targetBpm] unless [targetBpm] <= 35.
/// When [targetBpm] is null (unknown API tempo), returns null.
int? computeWarmupStartBpm(int? targetBpm) {
  if (targetBpm == null) return null;
  final clampedTarget = targetBpm.clamp(30, 300);
  if (clampedTarget <= 35) return 30;
  final raw = (clampedTarget * 0.725 / 5.0).round() * 5;
  var result = raw.clamp(30, clampedTarget - 1);
  if (result >= clampedTarget) {
    result = (clampedTarget - 5).clamp(30, clampedTarget - 1);
  }
  return result;
}

class ActiveSongSession {
  final String title;
  final String artist;
  final int? targetBpm;
  final int? originalBpm;
  final int? halfTimeBpm;
  final int beatsPerMeasure;
  final int beatUnit;
  final String? songKey;
  final String strummingPatternId;
  final String chordChartText;
  final int transposeOffset;
  final BpmSource? bpmSource;
  final String? sourceTrackId;

  const ActiveSongSession({
    required this.title,
    required this.artist,
    this.targetBpm,
    this.originalBpm,
    this.halfTimeBpm,
    required this.beatsPerMeasure,
    required this.beatUnit,
    this.songKey,
    required this.strummingPatternId,
    required this.chordChartText,
    this.transposeOffset = 0,
    this.bpmSource,
    this.sourceTrackId,
  });

  TimeSignature get timeSignature => TimeSignature(beatsPerMeasure, beatUnit);

  ActiveSongSession copyWith({
    String? title,
    String? artist,
    int? targetBpm,
    int? originalBpm,
    int? halfTimeBpm,
    int? beatsPerMeasure,
    int? beatUnit,
    String? songKey,
    String? strummingPatternId,
    String? chordChartText,
    int? transposeOffset,
    BpmSource? bpmSource,
    String? sourceTrackId,
  }) {
    return ActiveSongSession(
      title: title ?? this.title,
      artist: artist ?? this.artist,
      targetBpm: targetBpm ?? this.targetBpm,
      originalBpm: originalBpm ?? this.originalBpm,
      halfTimeBpm: halfTimeBpm ?? this.halfTimeBpm,
      beatsPerMeasure: beatsPerMeasure ?? this.beatsPerMeasure,
      beatUnit: beatUnit ?? this.beatUnit,
      songKey: songKey ?? this.songKey,
      strummingPatternId: strummingPatternId ?? this.strummingPatternId,
      chordChartText: chordChartText ?? this.chordChartText,
      transposeOffset: transposeOffset ?? this.transposeOffset,
      bpmSource: bpmSource ?? this.bpmSource,
      sourceTrackId: sourceTrackId ?? this.sourceTrackId,
    );
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'artist': artist,
        'targetBpm': targetBpm,
        'originalBpm': originalBpm,
        'halfTimeBpm': halfTimeBpm,
        'beatsPerMeasure': beatsPerMeasure,
        'beatUnit': beatUnit,
        'songKey': songKey,
        'strummingPatternId': strummingPatternId,
        'chordChartText': chordChartText,
        'transposeOffset': transposeOffset,
        'bpmSource': bpmSource?.name,
        'sourceTrackId': sourceTrackId,
      };

  factory ActiveSongSession.fromJson(Map<String, dynamic> json) {
    final rawTarget = json['targetBpm'];
    final parsedTarget = rawTarget is num ? rawTarget.round() : null;
    final rawOriginal = json['originalBpm'];
    final parsedOriginal = rawOriginal is num ? rawOriginal.round() : null;
    final rawHalf = json['halfTimeBpm'];
    return ActiveSongSession(
      title: (json['title'] as String?) ?? 'Untitled Song',
      artist: (json['artist'] as String?) ?? '',
      targetBpm: parsedTarget,
      originalBpm: parsedOriginal,
      halfTimeBpm: rawHalf is num ? rawHalf.round() : null,
      beatsPerMeasure: (json['beatsPerMeasure'] as num?)?.toInt() ?? 4,
      beatUnit: (json['beatUnit'] as num?)?.toInt() ?? 4,
      songKey: json['songKey'] as String?,
      strummingPatternId:
          (json['strummingPatternId'] as String?) ?? 'builtin_island_strum',
      chordChartText: (json['chordChartText'] as String?) ?? '',
      transposeOffset: (json['transposeOffset'] as num?)?.toInt() ?? 0,
      // Leave null on legacy sessions so we never falsely attribute to GetSongBPM.
      bpmSource: BpmSource.fromName(json['bpmSource'] as String?),
      sourceTrackId: json['sourceTrackId'] as String?,
    );
  }
}

enum BeatAccent {
  accent,
  normal,
  mute;

  BeatAccent next() {
    switch (this) {
      case BeatAccent.accent:
        return BeatAccent.normal;
      case BeatAccent.normal:
        return BeatAccent.mute;
      case BeatAccent.mute:
        return BeatAccent.accent;
    }
  }
}

enum EndBehavior {
  holdAtMax,
  stopAtMax,
}

enum Subdivision {
  quarter(1, '1/4'),
  eighth(2, '1/8'),
  triplet(3, 'Triplet'),
  sixteenth(4, '1/16');

  final int pulsesPerBeat;
  final String label;
  const Subdivision(this.pulsesPerBeat, this.label);
}

class TimeSignature {
  final int beats;
  final int unit;

  const TimeSignature(this.beats, this.unit);

  String get label => '$beats/$unit';

  static const List<TimeSignature> all = [
    TimeSignature(4, 4),
    TimeSignature(3, 4),
    TimeSignature(6, 8),
    TimeSignature(2, 4),
    TimeSignature(5, 4),
    TimeSignature(7, 8),
    TimeSignature(10, 8),
  ];

  @override
  bool operator ==(Object other) =>
      other is TimeSignature && other.beats == beats && other.unit == unit;

  @override
  int get hashCode => Object.hash(beats, unit);
}

class SpeedTrainerConfig {
  final int startBpm;
  final int targetBpm;
  final int stepIncrement;
  final int stepIntervalSeconds;
  final EndBehavior endBehavior;

  const SpeedTrainerConfig({
    this.startBpm = 60,
    this.targetBpm = 150,
    this.stepIncrement = 10,
    this.stepIntervalSeconds = 90,
    this.endBehavior = EndBehavior.holdAtMax,
  });

  SpeedTrainerConfig copyWith({
    int? startBpm,
    int? targetBpm,
    int? stepIncrement,
    int? stepIntervalSeconds,
    EndBehavior? endBehavior,
  }) {
    return SpeedTrainerConfig(
      startBpm: startBpm ?? this.startBpm,
      targetBpm: targetBpm ?? this.targetBpm,
      stepIncrement: stepIncrement ?? this.stepIncrement,
      stepIntervalSeconds: stepIntervalSeconds ?? this.stepIntervalSeconds,
      endBehavior: endBehavior ?? this.endBehavior,
    );
  }

  /// Total number of upward steps required to reach targetBpm.
  int get totalSteps {
    if (targetBpm <= startBpm || stepIncrement <= 0) return 0;
    return ((targetBpm - startBpm) / stepIncrement).ceil();
  }

  /// Total duration in seconds to reach targetBpm from startBpm.
  int get totalDurationSeconds => totalSteps * stepIntervalSeconds;
}
