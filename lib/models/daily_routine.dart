import 'etude_models.dart';
import 'scale_definition.dart';

enum DailyRoutineDuration {
  min10(10, '10 min'),
  min20(20, '20 min'),
  min30(30, '30 min');

  final int minutes;
  final String label;
  const DailyRoutineDuration(this.minutes, this.label);
}

enum DailyRoutineBlockKind {
  warmUp('Warm-Up'),
  scale('Scale'),
  interleaved('Mix'),
  agility('Agility'),
  recall('Recall'),
  breakRest('Reset');

  final String shortTag;
  const DailyRoutineBlockKind(this.shortTag);

  bool get isBreak => this == DailyRoutineBlockKind.breakRest;
  bool get isDrill =>
      this == DailyRoutineBlockKind.warmUp ||
      this == DailyRoutineBlockKind.agility;

  static DailyRoutineBlockKind fromName(String? raw) {
    return DailyRoutineBlockKind.values.firstWhere(
      (k) => k.name == raw,
      orElse: () => DailyRoutineBlockKind.scale,
    );
  }
}

class DailyRoutineBlock {
  final int index; // 0-based position in plan.blocks
  final String label; // e.g., "Chromatic Crawl", "C Major · Flow", "30s Reset"
  final int durationSeconds;
  final int level; // 1, 2, or 3
  final DailyRoutineBlockKind kind;
  final Etude? etude; // null only when kind == breakRest
  final int startSpeedPercent;
  final bool autoRamp;
  final bool isPinned;
  final String whyCue;
  final bool defaultShowNoteNames;
  final String? warmupDrillId;
  final String? scaleId;
  final int? rootPitchClass;

  const DailyRoutineBlock({
    required this.index,
    required this.label,
    required this.durationSeconds,
    required this.level,
    this.kind = DailyRoutineBlockKind.scale,
    required this.etude,
    required this.startSpeedPercent,
    this.autoRamp = true,
    this.isPinned = false,
    this.whyCue = '',
    this.defaultShowNoteNames = true,
    this.warmupDrillId,
    this.scaleId,
    this.rootPitchClass,
  });

  bool get isBreak => kind.isBreak;

  DailyRoutineBlock copyWith({
    int? index,
    String? label,
    int? durationSeconds,
    int? level,
    DailyRoutineBlockKind? kind,
    Etude? etude,
    int? startSpeedPercent,
    bool? autoRamp,
    bool? isPinned,
    String? whyCue,
    bool? defaultShowNoteNames,
    String? warmupDrillId,
    String? scaleId,
    int? rootPitchClass,
    bool clearWarmupDrillId = false,
    bool clearScaleId = false,
    bool clearRootPitchClass = false,
  }) {
    return DailyRoutineBlock(
      index: index ?? this.index,
      label: label ?? this.label,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      level: level ?? this.level,
      kind: kind ?? this.kind,
      etude: etude ?? this.etude,
      startSpeedPercent: startSpeedPercent ?? this.startSpeedPercent,
      autoRamp: autoRamp ?? this.autoRamp,
      isPinned: isPinned ?? this.isPinned,
      whyCue: whyCue ?? this.whyCue,
      defaultShowNoteNames: defaultShowNoteNames ?? this.defaultShowNoteNames,
      warmupDrillId:
          clearWarmupDrillId ? null : (warmupDrillId ?? this.warmupDrillId),
      scaleId: clearScaleId ? null : (scaleId ?? this.scaleId),
      rootPitchClass:
          clearRootPitchClass ? null : (rootPitchClass ?? this.rootPitchClass),
    );
  }

  Map<String, dynamic> toJson() => {
        'index': index,
        'label': label,
        'durationSeconds': durationSeconds,
        'level': level,
        'kind': kind.name,
        'startSpeedPercent': startSpeedPercent,
        'autoRamp': autoRamp,
        'isPinned': isPinned,
        'whyCue': whyCue,
        'defaultShowNoteNames': defaultShowNoteNames,
        if (warmupDrillId != null) 'warmupDrillId': warmupDrillId,
        if (scaleId != null) 'scaleId': scaleId,
        if (rootPitchClass != null) 'rootPitchClass': rootPitchClass,
      };
}

class DailyRoutinePlan {
  final DailyRoutineDuration duration;
  final int tier; // 1 = Foundations, 2 = Pentatonics & Blues, 3 = Full Catalog
  final bool breaksEnabled;
  final RootKey rootKey;
  final ScaleDefinition scale;
  final int maxFret;
  final List<DailyRoutineBlock> blocks;

  const DailyRoutinePlan({
    required this.duration,
    this.tier = 1,
    this.breaksEnabled = true,
    required this.rootKey,
    required this.scale,
    required this.maxFret,
    required this.blocks,
  });

  int get totalSeconds =>
      blocks.fold<int>(0, (sum, b) => sum + b.durationSeconds);

  List<DailyRoutineBlock> get workBlocks =>
      blocks.where((b) => !b.isBreak).toList(growable: false);

  int get workBlockCount => blocks.where((b) => !b.isBreak).length;
  int get breakCount => blocks.where((b) => b.isBreak).length;

  /// 1-based display number for a work block at [blockIndex], or null if break.
  int? workNumberForIndex(int blockIndex) {
    if (blockIndex < 0 || blockIndex >= blocks.length) return null;
    if (blocks[blockIndex].isBreak) return null;
    var num = 0;
    for (var i = 0; i <= blockIndex; i++) {
      if (!blocks[i].isBreak) num++;
    }
    return num;
  }

  DailyRoutinePlan copyWith({
    DailyRoutineDuration? duration,
    int? tier,
    bool? breaksEnabled,
    RootKey? rootKey,
    ScaleDefinition? scale,
    int? maxFret,
    List<DailyRoutineBlock>? blocks,
  }) {
    return DailyRoutinePlan(
      duration: duration ?? this.duration,
      tier: tier ?? this.tier,
      breaksEnabled: breaksEnabled ?? this.breaksEnabled,
      rootKey: rootKey ?? this.rootKey,
      scale: scale ?? this.scale,
      maxFret: maxFret ?? this.maxFret,
      blocks: blocks ?? this.blocks,
    );
  }

  Map<String, dynamic> toJson() => {
        'duration': duration.name,
        'tier': tier,
        'breaksEnabled': breaksEnabled,
        'rootPitchClass': rootKey.pitchClass,
        'scaleId': scale.id,
        'maxFret': maxFret,
        'blocks': blocks.map((b) => b.toJson()).toList(),
      };
}

class DailySessionHistoryEntry {
  final String dateIso; // yyyy-MM-dd
  final int rootPitchClass;
  final String scaleId;
  final String label;

  const DailySessionHistoryEntry({
    required this.dateIso,
    required this.rootPitchClass,
    required this.scaleId,
    required this.label,
  });

  Map<String, dynamic> toJson() => {
        'dateIso': dateIso,
        'rootPitchClass': rootPitchClass,
        'scaleId': scaleId,
        'label': label,
      };

  factory DailySessionHistoryEntry.fromJson(Map<String, dynamic> json) {
    return DailySessionHistoryEntry(
      dateIso: json['dateIso'] as String? ?? '',
      rootPitchClass: (json['rootPitchClass'] as num?)?.toInt() ?? 0,
      scaleId: json['scaleId'] as String? ?? 'major_bilawal',
      label: json['label'] as String? ?? '',
    );
  }
}

class ActiveDailySessionSnapshot {
  final DailyRoutinePlan plan;
  final int blockIndex;
  final int blockElapsedSeconds;
  final int speedPercent;
  final int savedAtMillis;

  const ActiveDailySessionSnapshot({
    required this.plan,
    required this.blockIndex,
    required this.blockElapsedSeconds,
    required this.speedPercent,
    required this.savedAtMillis,
  });

  DailyRoutineBlock? get currentBlock {
    if (plan.blocks.isEmpty) return null;
    return plan.blocks[blockIndex.clamp(0, plan.blocks.length - 1)];
  }
}
