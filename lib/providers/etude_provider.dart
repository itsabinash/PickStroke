import 'dart:async';
import 'dart:convert';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/daily_routine.dart';
import '../models/etude_models.dart';
import '../models/scale_definition.dart';
import '../services/daily_routine_builder.dart';
import '../services/etude_engine.dart';

class EtudeProvider extends ChangeNotifier {
  final EtudeAudioBackend _audio;
  final EtudeFeedbackSource feedbackSource;

  // High-frequency ValueNotifiers (consumed directly by CustomPainter -> zero rebuilds!)
  final ValueNotifier<double> beatPosition = ValueNotifier<double>(0.0);
  final ValueNotifier<double> countInBeatPosition = ValueNotifier<double>(0.0);
  final ValueNotifier<int> beatOnePulseCounter = ValueNotifier<int>(0);
  final ValueNotifier<EtudeFeedbackEvent?> latestFeedback =
      ValueNotifier<EtudeFeedbackEvent?>(null);

  // Persisted preference keys (all prefixed with etude_*).
  // Legacy `etude_guideToneEnabled`, `etude_beatOneHapticEnabled`, and
  // `etude_metronomeEnabled` are ignored so upgraded installs get clean v2 defaults.
  static const String _kStringOrder = 'etude_stringOrder';
  static const String _kMetronomeV2 = 'etude_metronomeEnabled_v2';
  static const String _kAutoRamp = 'etude_autoRampEnabled';
  static const String _kCountIn = 'etude_countInEnabled';
  static const String _kSpeedPercent = 'etude_speedPercent';
  static const String _kLegacyLastBpm = 'etude_lastBpm';
  static const String _kBeatOneFlash = 'etude_beatOneFlashEnabled';
  static const String _kShowNoteNames = 'etude_showNoteNames';
  static String _highestPercentKey(String mvtId) =>
      'etude_highestCompletedPercent_$mvtId';

  static const int minSpeedPercent = 10;
  static const int maxSpeedPercent = 125;
  static const int speedStepPercent = 5;

  Etude? _etude;
  bool _isLoading = true;
  String? _loadError;

  // Playback state
  bool _isPlaying = false;
  bool _isPaused = false;
  bool _inCountIn = false;
  double _countInAnchorBeat = 0.0;
  int _loopsCompletedInCycle = 0;
  int _activeMovementIndex = 0;
  int _lastClickBeat = -1;
  String? _roundTransitionCue;
  bool _targetReached = false;

  // Daily Routine state (optional)
  DailyRoutinePlan? _routinePlan;
  int _routineBlockIndex = 0;
  int _routineBlockElapsedSec = 0;
  int _routineElapsedMicros = 0;
  bool _routineBlockPendingAdvance = false;
  bool _routineComplete = false;
  bool _isInBreak = false;
  bool _isBreakPaused = false;
  int _breakRemainingSeconds = 0;
  int _breakElapsedMillis = 0;
  Timer? _breakTimer;
  bool _globalShowNoteNames = true;
  bool _didRecordRoutineHistory = false;

  // Settings (persisted)
  StringOrder _stringOrder = StringOrder.tab;
  bool _metronomeEnabled = false; // Phase 1.7 visual-first default: OFF
  bool _autoRampEnabled = false;
  bool _countInEnabled = false; // Default OFF
  bool _beatOneFlashEnabled = true;
  bool _showNoteNames = true; // Default ON for fretboard fluency
  int _speedPercent = 25; // Default 25% of target (30 BPM on 120 target)
  EtudeLoopMode _loopMode = EtudeLoopMode.fullCycle;
  final Map<String, int> _highestCompletedPercent = {};

  // Visual clock (monotonic Stopwatch + frame Ticker)
  final Stopwatch _watch = Stopwatch();
  Ticker? _ticker;
  double _anchorBeat = 0.0;
  int _anchorMicros = 0;
  int _lastRoutineTickMicros = 0;

  // Dedicated drift-corrected Stopwatch click scheduler (decoupled from frame Ticker)
  final Stopwatch _clickWatch = Stopwatch();
  Timer? _clickTimer;
  int _nextClickTargetMicros = 0;
  int _clickBeatIndex = 0;

  // Audio focus / feedback / disposal
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  StreamSubscription<void>? _becomingNoisySub;
  StreamSubscription<EtudeFeedbackEvent>? _feedbackSub;
  String? _interruptionNotice;
  bool _isDisposed = false;

  EtudeProvider({
    EtudeAudioBackend? audioBackend,
    EtudeFeedbackSource? feedbackSource,
    Etude? preloadedEtude,
    DailyRoutinePlan? routinePlan,
    int? initialRoutineBlockIndex,
    int? initialRoutineBlockElapsedSec,
    int? initialSpeedPercent,
    bool? initialAutoRamp,
    bool? initialShowNoteNames,
  })  : _audio = audioBackend ?? FretPulseEtudeAudioBackend(),
        feedbackSource = feedbackSource ?? NoOpEtudeFeedbackSource() {
    _feedbackSub = this.feedbackSource.feedbackStream.listen((ev) {
      if (!_isDisposed) latestFeedback.value = ev;
    });
    if (initialShowNoteNames != null) {
      _globalShowNoteNames = initialShowNoteNames;
      _showNoteNames = initialShowNoteNames;
      _hasExplicitShowNoteNames = true;
    }
    if (routinePlan != null && routinePlan.blocks.isNotEmpty) {
      _routinePlan = routinePlan;
      _routineBlockIndex = (initialRoutineBlockIndex ?? 0)
          .clamp(0, routinePlan.blocks.length - 1);
      final current = routinePlan.blocks[_routineBlockIndex];
      _routineBlockElapsedSec = (initialRoutineBlockElapsedSec ?? 0)
          .clamp(0, current.durationSeconds);
      _routineElapsedMicros = _routineBlockElapsedSec * 1000000;
      if (current.isBreak) {
        final fallback = routinePlan.blocks.firstWhere(
          (b) => !b.isBreak && b.etude != null,
          orElse: () => routinePlan.blocks.first,
        );
        _etude = fallback.etude;
        _isInBreak = true;
        _isBreakPaused = true;
        _breakRemainingSeconds =
            (current.durationSeconds - _routineBlockElapsedSec)
                .clamp(1, current.durationSeconds);
      } else {
        _etude = current.etude;
        _speedPercent =
            current.startSpeedPercent.clamp(minSpeedPercent, maxSpeedPercent);
        _autoRampEnabled = current.autoRamp;
        _showNoteNames = current.defaultShowNoteNames
            ? _globalShowNoteNames
            : false;
        _hasExplicitSpeedPercent = true;
        _hasExplicitAutoRamp = true;
        _hasExplicitShowNoteNames = true;
      }
      _isLoading = false;
    } else if (preloadedEtude != null) {
      _etude = preloadedEtude;
      _speedPercent = preloadedEtude.defaultStartPercent;
      _isLoading = false;
    }
    if (initialSpeedPercent != null) {
      _speedPercent = initialSpeedPercent.clamp(minSpeedPercent, maxSpeedPercent);
      _targetReached = _speedPercent >= 100;
      _hasExplicitSpeedPercent = true;
    }
    if (initialAutoRamp != null) {
      _autoRampEnabled = initialAutoRamp;
      _hasExplicitAutoRamp = true;
    }
  }

  bool _hasExplicitSpeedPercent = false;
  bool _hasExplicitAutoRamp = false;
  bool _hasExplicitShowNoteNames = false;

  // Getters
  Etude? get etude => _etude;
  bool get isLoading => _isLoading;
  String? get loadError => _loadError;
  bool get isPlaying => _isPlaying;
  bool get isPaused => _isPaused;
  bool get isSessionActive => _isPlaying || _isPaused;
  bool get inCountIn => _inCountIn;
  int get speedPercent => _speedPercent;
  int get targetBpm => _etude?.defaultTargetBpm ?? 120;
  double get effectiveBpm => EtudeClock.effectiveBpm(targetBpm, _speedPercent);
  int get bpm => effectiveBpm.round();
  bool get autoRampEnabled => _autoRampEnabled;
  EtudeLoopMode get loopMode => _loopMode;
  int get activeMovementIndex => _activeMovementIndex;
  StringOrder get stringOrder => _stringOrder;
  bool get metronomeEnabled => _metronomeEnabled;
  bool get countInEnabled => _countInEnabled;
  bool get beatOneFlashEnabled => _beatOneFlashEnabled;
  bool get showNoteNames => _showNoteNames;
  int get loopsCompletedInCycle => _loopsCompletedInCycle;
  String? get roundTransitionCue => _roundTransitionCue;
  bool get targetReached => _targetReached;
  String? get interruptionNotice => _interruptionNotice;

  // Daily Routine getters
  DailyRoutinePlan? get routinePlan => _routinePlan;
  bool get isDailyRoutine => _routinePlan != null;
  int get routineBlockIndex => _routineBlockIndex;
  bool get routineComplete => _routineComplete;
  bool get isInBreak => _isInBreak;
  bool get isBreakPaused => _isBreakPaused;
  int get breakRemainingSeconds => _breakRemainingSeconds;

  DailyRoutineBlock? get currentRoutineBlock {
    final plan = _routinePlan;
    if (plan == null || plan.blocks.isEmpty) return null;
    return plan.blocks[_routineBlockIndex.clamp(0, plan.blocks.length - 1)];
  }

  /// Next non-break work block after the current index (for break "Up Next:" preview).
  DailyRoutineBlock? get nextWorkRoutineBlock {
    final plan = _routinePlan;
    if (plan == null) return null;
    for (var i = _routineBlockIndex + 1; i < plan.blocks.length; i++) {
      if (!plan.blocks[i].isBreak) return plan.blocks[i];
    }
    return null;
  }

  int get routineBlockRemainingSeconds {
    final block = currentRoutineBlock;
    if (block == null) return 0;
    if (_isInBreak) return _breakRemainingSeconds;
    return (block.durationSeconds - _routineBlockElapsedSec)
        .clamp(0, block.durationSeconds);
  }

  void _startBreakTimer() {
    _breakTimer?.cancel();
    _breakTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_isDisposed || !_isInBreak || _isBreakPaused) return;
      _breakElapsedMillis += 250;
      if (_breakElapsedMillis >= 1000) {
        final dec = _breakElapsedMillis ~/ 1000;
        _breakElapsedMillis %= 1000;
        _breakRemainingSeconds = (_breakRemainingSeconds - dec).clamp(0, 999);
        if (_breakRemainingSeconds <= 0) {
          skipBreak(autoStartNext: true);
          return;
        }
        _safeNotify();
      }
    });
  }

  void _stopBreakTimer() {
    _breakTimer?.cancel();
    _breakTimer = null;
    _breakElapsedMillis = 0;
  }

  void toggleBreakPause() {
    if (!_isInBreak) return;
    _isBreakPaused = !_isBreakPaused;
    if (_isBreakPaused) {
      unawaited(_persistRoutineProgress());
    }
    _safeNotify();
  }

  void extendBreakBy(int seconds) {
    if (!_isInBreak) return;
    _breakRemainingSeconds = (_breakRemainingSeconds + seconds).clamp(1, 300);
    _safeNotify();
  }

  void skipBreak({bool autoStartNext = false}) {
    if (!_isInBreak) return;
    _stopBreakTimer();
    _isInBreak = false;
    _isBreakPaused = false;
    _breakRemainingSeconds = 0;
    final plan = _routinePlan;
    if (plan == null) return;
    if (_routineBlockIndex + 1 >= plan.blocks.length) {
      _completeRoutine();
      return;
    }
    _enterRoutineBlock(_routineBlockIndex + 1, autoStart: autoStartNext);
  }

  /// Advances cleanly to the next routine block (entering a 30s break if present).
  void skipToNextRoutineBlock() {
    final plan = _routinePlan;
    if (plan == null) return;
    if (_isInBreak) {
      skipBreak(autoStartNext: false);
      return;
    }
    _routineBlockPendingAdvance = false;
    _routineBlockElapsedSec = 0;
    _routineElapsedMicros = 0;
    if (_routineBlockIndex + 1 >= plan.blocks.length) {
      _completeRoutine();
      return;
    }
    _enterRoutineBlock(_routineBlockIndex + 1, autoStart: _isPlaying);
  }

  void prevRoutineBlock() {
    final plan = _routinePlan;
    if (plan == null || plan.blocks.isEmpty) return;
    _stopBreakTimer();
    _isInBreak = false;
    _isBreakPaused = false;
    var target = _routineBlockIndex - 1;
    while (target > 0 && plan.blocks[target].isBreak) {
      target--;
    }
    if (target < 0) target = 0;
    _enterRoutineBlock(target, autoStart: _isPlaying);
  }

  void extendCurrentBlockBy(int seconds) {
    final plan = _routinePlan;
    if (plan == null) return;
    if (_isInBreak) {
      extendBreakBy(seconds);
      return;
    }
    final list = List<DailyRoutineBlock>.from(plan.blocks);
    final cur = list[_routineBlockIndex];
    list[_routineBlockIndex] = cur.copyWith(
      durationSeconds: (cur.durationSeconds + seconds).clamp(30, 1800),
    );
    _routinePlan = plan.copyWith(blocks: list);
    _routineBlockPendingAdvance = false;
    unawaited(_persistRoutineProgress());
    _safeNotify();
  }

  void swapRoutineBlock(int blockIndex, DailyRoutineBlock replacement) {
    final plan = _routinePlan;
    if (plan == null || blockIndex < 0 || blockIndex >= plan.blocks.length) {
      return;
    }
    _routinePlan = DailyRoutineBuilder.replaceBlock(
      plan,
      blockIndex,
      replacement,
    );
    if (blockIndex == _routineBlockIndex && !_isInBreak) {
      _enterRoutineBlock(_routineBlockIndex, autoStart: _isPlaying);
    } else {
      unawaited(_persistRoutineProgress());
      _safeNotify();
    }
  }

  Future<void> endRoutineEarly() async {
    _stopBreakTimer();
    _isInBreak = false;
    _isBreakPaused = false;
    _routineBlockPendingAdvance = false;
    await _recordRoutineHistoryIfNeeded();
    await DailyRoutineBuilder.clearActiveSession();
    await stop();
    _safeNotify();
  }

  void _enterRoutineBlock(int newIndex, {required bool autoStart}) {
    final plan = _routinePlan;
    if (plan == null || newIndex < 0 || newIndex >= plan.blocks.length) return;
    _routineBlockIndex = newIndex;
    _routineBlockPendingAdvance = false;
    _routineBlockElapsedSec = 0;
    _routineElapsedMicros = 0;
    _lastRoutineTickMicros = 0;

    final next = plan.blocks[newIndex];
    if (next.isBreak) {
      _isInBreak = true;
      _isBreakPaused = false;
      _breakRemainingSeconds = next.durationSeconds;
      _breakElapsedMillis = 0;
      _isPlaying = false;
      _isPaused = true;
      _watch.stop();
      _ticker?.stop();
      _stopClickScheduler();
      _startBreakTimer();
      unawaited(_persistRoutineProgress());
      _safeNotify();
      return;
    }

    _stopBreakTimer();
    _isInBreak = false;
    _isBreakPaused = false;
    _etude = next.etude;
    _speedPercent =
        next.startSpeedPercent.clamp(minSpeedPercent, maxSpeedPercent);
    _autoRampEnabled = next.autoRamp;
    _showNoteNames =
        next.defaultShowNoteNames ? _globalShowNoteNames : false;
    _loopsCompletedInCycle = 0;
    _activeMovementIndex = 0;
    beatPosition.value = 0.0;
    _lastClickBeat = -1;
    _roundTransitionCue = 'Up Next: ${next.label}';

    if (autoStart) {
      _isPlaying = true;
      _isPaused = false;
      _anchorBeat = 0.0;
      _watch
        ..reset()
        ..start();
      _anchorMicros = 0;
      _startClickScheduler(startBeatIndex: 0);
      _ticker?.stop();
      _ticker?.start();
    }
    unawaited(_persistRoutineProgress());
    _safeNotify();
  }

  void _completeRoutine() {
    _stopBreakTimer();
    _isInBreak = false;
    _isBreakPaused = false;
    _routineComplete = true;
    unawaited(_recordRoutineHistoryIfNeeded());
    unawaited(DailyRoutineBuilder.clearActiveSession());
    unawaited(pause());
    _safeNotify();
  }

  Future<void> _recordRoutineHistoryIfNeeded() async {
    if (_didRecordRoutineHistory) return;
    final plan = _routinePlan;
    if (plan == null) return;
    _didRecordRoutineHistory = true;
    await DailyRoutineBuilder.recordHistoryEntry(
      DailySessionHistoryEntry(
        dateIso: DailyRoutineBuilder.todayIso(),
        rootPitchClass: plan.rootKey.pitchClass,
        scaleId: plan.scale.id,
        label: '${plan.rootKey.label} ${plan.scale.shortName(ScaleLabelMode.both)}',
      ),
    );
  }

  Future<void> _persistRoutineProgress() async {
    final plan = _routinePlan;
    if (plan == null || _routineComplete) return;
    await DailyRoutineBuilder.saveActiveSession(
      plan: plan,
      blockIndex: _routineBlockIndex,
      blockElapsedSeconds: _routineBlockElapsedSec,
      speedPercent: _speedPercent,
    );
  }

  void restartDailyRoutine() {
    final plan = _routinePlan;
    if (plan == null || plan.blocks.isEmpty) return;
    _stopBreakTimer();
    _routineComplete = false;
    _didRecordRoutineHistory = false;
    _enterRoutineBlock(0, autoStart: false);
    _roundTransitionCue = null;
    _safeNotify();
  }

  /// Advances routine elapsed timer by [seconds] (used by live tick and tests).
  @visibleForTesting
  void tickRoutineClock(double seconds) {
    final block = currentRoutineBlock;
    if (block == null || _routineComplete || _isInBreak) return;
    _routineElapsedMicros += (seconds * 1000000).round();
    final newElapsed = _routineElapsedMicros ~/ 1000000;
    if (newElapsed != _routineBlockElapsedSec) {
      _routineBlockElapsedSec = newElapsed;
      if (_routineBlockElapsedSec >= block.durationSeconds) {
        _routineBlockPendingAdvance = true;
      }
      _safeNotify();
    }
  }

  int highestPercentForMovement(String mvtId) =>
      _highestCompletedPercent[mvtId] ?? 0;

  int highestBpmForMovement(String mvtId) {
    final pct = highestPercentForMovement(mvtId);
    return pct <= 0 ? 0 : EtudeClock.effectiveBpm(targetBpm, pct).round();
  }

  EtudeMovement? get activeMovement {
    final e = _etude;
    if (e == null || e.movements.isEmpty) return null;
    // Derive directly from beatPosition so the top pill never drifts on idle/reset/count-in.
    return e.movementForBeat(beatPosition.value);
  }

  double get _loopStartBeat {
    if (_loopMode == EtudeLoopMode.movementLoop) {
      return activeMovement?.startBeat ?? 0.0;
    }
    return 0.0;
  }

  double get _loopEndBeat {
    if (_loopMode == EtudeLoopMode.movementLoop) {
      return activeMovement?.endBeat ?? (_etude?.totalBeats ?? 32.0);
    }
    return _etude?.totalBeats ?? 128.0;
  }

  Future<void> init({TickerProvider? vsync}) async {
    if (vsync != null && _ticker == null) {
      _ticker = vsync.createTicker(_onTick);
    }
    await _loadPrefs();
    if (_etude == null) {
      await _loadBundledEtude();
    } else {
      await _loadHighestPercentsForEtude(_etude!);
    }
    _isLoading = false;
    _safeNotify();
    try {
      await _initAudioSession();
    } catch (_) {}
    try {
      await _audio.init();
    } catch (_) {}
  }

  void attachTicker(TickerProvider vsync) {
    if (_ticker != null) return;
    _ticker = vsync.createTicker(_onTick);
  }

  Future<void> _loadBundledEtude() async {
    try {
      final raw =
          await rootBundle.loadString('assets/data/etudes/c_major_odyssey.json');
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      _etude = Etude.fromJson(decoded);
      await _loadHighestPercentsForEtude(_etude!);
    } catch (e) {
      _loadError = 'Could not load etude: $e';
    }
  }

  Future<void> _loadHighestPercentsForEtude(Etude etude) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final m in etude.movements) {
        final v = prefs.getInt(_highestPercentKey(m.id));
        if (v != null && v > 0) {
          _highestCompletedPercent[m.id] = v;
        }
      }
    } catch (_) {}
  }

  Future<void> _loadPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final orderName = prefs.getString(_kStringOrder);
      _stringOrder = orderName == StringOrder.neck.name
          ? StringOrder.neck
          : StringOrder.tab;
      // Phase 1.7: v2 key defaults to OFF (ignoring legacy etude_metronomeEnabled)
      _metronomeEnabled = prefs.getBool(_kMetronomeV2) ?? false;
      _autoRampEnabled = _hasExplicitAutoRamp
          ? _autoRampEnabled
          : (prefs.getBool(_kAutoRamp) ?? false);
      _countInEnabled = prefs.getBool(_kCountIn) ?? false;
      _beatOneFlashEnabled = prefs.getBool(_kBeatOneFlash) ?? true;
      _showNoteNames = _hasExplicitShowNoteNames
          ? _showNoteNames
          : (prefs.getBool(_kShowNoteNames) ?? true);

      if (!_hasExplicitSpeedPercent) {
        final savedPct = prefs.getInt(_kSpeedPercent);
        if (savedPct != null) {
          _speedPercent = savedPct.clamp(minSpeedPercent, maxSpeedPercent);
        } else {
          // One-time migration from legacy etude_lastBpm if present
          final legacyBpm = prefs.getInt(_kLegacyLastBpm);
          if (legacyBpm != null && targetBpm > 0) {
            final pct =
                ((legacyBpm / targetBpm) * 100.0 / speedStepPercent).round() *
                    speedStepPercent;
            _speedPercent = pct.clamp(minSpeedPercent, maxSpeedPercent);
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _savePrefBool(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {}
  }

  Future<void> _savePrefInt(String key, int value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(key, value);
    } catch (_) {}
  }

  Future<void> _initAudioSession() async {
    final session = await AudioSession.instance;
    await _interruptionSub?.cancel();
    _interruptionSub = session.interruptionEventStream.listen((event) {
      if (event.begin && _isPlaying) {
        _interruptionNotice = 'Paused — Audio interrupted';
        unawaited(pause());
      }
    });
    await _becomingNoisySub?.cancel();
    _becomingNoisySub = session.becomingNoisyEventStream.listen((_) {
      if (_isPlaying) {
        _interruptionNotice = 'Paused — Audio output disconnected';
        unawaited(pause());
      }
    });
  }

  void clearInterruptionNotice() {
    if (_interruptionNotice == null) return;
    _interruptionNotice = null;
    _safeNotify();
  }

  Future<void> handleAppLifecyclePaused() async {
    if (_isInBreak && !_isBreakPaused) {
      _isBreakPaused = true;
      await _persistRoutineProgress();
      _safeNotify();
    }
    if (_isPlaying) {
      await pause();
    }
  }

  // ===========================================================================
  // Settings Mutators (all persisted under etude_*)
  // ===========================================================================

  Future<void> setStringOrder(StringOrder order) async {
    if (_stringOrder == order) return;
    _stringOrder = order;
    _safeNotify();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kStringOrder, order.name);
    } catch (_) {}
  }

  Future<void> setMetronomeEnabled(bool value) async {
    if (_metronomeEnabled == value) return;
    _metronomeEnabled = value;
    _safeNotify();
    await _savePrefBool(_kMetronomeV2, value);
  }

  Future<void> setAutoRampEnabled(bool value) async {
    if (_autoRampEnabled == value) return;
    _autoRampEnabled = value;
    if (!value) _roundTransitionCue = null;
    _safeNotify();
    await _savePrefBool(_kAutoRamp, value);
  }

  Future<void> setCountInEnabled(bool value) async {
    if (_countInEnabled == value) return;
    _countInEnabled = value;
    // If turned OFF mid-count-in, exit count-in cleanly so the clock never stalls.
    if (!value && _inCountIn) {
      _inCountIn = false;
      _roundTransitionCue = null;
      countInBeatPosition.value = 0.0;
      beatPosition.value = _countInAnchorBeat;
      _lastClickBeat = _countInAnchorBeat.floor() - 1;
      if (_isPlaying) {
        _anchorBeat = _countInAnchorBeat;
        _watch
          ..reset()
          ..start();
        _anchorMicros = 0;
        _startClickScheduler(startBeatIndex: _countInAnchorBeat.floor());
      }
    }
    _safeNotify();
    await _savePrefBool(_kCountIn, value);
  }

  Future<void> setBeatOneFlashEnabled(bool value) async {
    if (_beatOneFlashEnabled == value) return;
    _beatOneFlashEnabled = value;
    _safeNotify();
    await _savePrefBool(_kBeatOneFlash, value);
  }

  Future<void> setShowNoteNames(bool value) async {
    if (_showNoteNames == value) return;
    _showNoteNames = value;
    if (currentRoutineBlock == null || !currentRoutineBlock!.kind.isDrill) {
      _globalShowNoteNames = value;
    }
    _safeNotify();
    await _savePrefBool(_kShowNoteNames, _globalShowNoteNames);
  }

  void setLoopMode(EtudeLoopMode mode) {
    if (_loopMode == mode) return;
    _loopMode = mode;
    _loopsCompletedInCycle = 0;
    if (mode == EtudeLoopMode.movementLoop) {
      final m = activeMovement;
      if (m != null &&
          (beatPosition.value < m.startBeat || beatPosition.value >= m.endBeat)) {
        seekToBeat(m.startBeat);
      }
    }
    _safeNotify();
  }

  Future<void> setSpeedPercent(int newPercent) async {
    final clamped = newPercent.clamp(minSpeedPercent, maxSpeedPercent);
    if (_speedPercent == clamped) return;

    if (_isPlaying && !_inCountIn) {
      _anchorBeat = beatPosition.value;
      _anchorMicros = _watch.elapsedMicroseconds;
    } else if (_isPlaying && _inCountIn) {
      _anchorBeat = countInBeatPosition.value;
      _anchorMicros = _watch.elapsedMicroseconds;
    }

    _speedPercent = clamped;
    _targetReached = clamped >= 100;
    if (_isPlaying) {
      _rescheduleClickFromNow();
    }
    _safeNotify();
    await _savePrefInt(_kSpeedPercent, clamped);
  }

  Future<void> setBpm(int newBpm) async {
    final t = targetBpm;
    if (t <= 0) return;
    final pct = ((newBpm / t) * 100.0).round();
    await setSpeedPercent(pct);
  }

  void jumpToMovement(int index) {
    final e = _etude;
    if (e == null || e.movements.isEmpty) return;
    final clamped = index.clamp(0, e.movements.length - 1);
    _activeMovementIndex = clamped;
    _loopsCompletedInCycle = 0;
    seekToBeat(e.movements[clamped].startBeat);
    _safeNotify();
  }

  void seekToBeat(double targetBeat) {
    final e = _etude;
    if (e == null) return;
    final clamped =
        targetBeat.clamp(0.0, (e.totalBeats - 0.001).clamp(0.0, 9999.0));
    beatPosition.value = clamped;
    _activeMovementIndex = e.movementForBeat(clamped).index;
    _lastClickBeat = clamped.floor() - 1;
    _clickBeatIndex = clamped.floor();
    _roundTransitionCue = null;
    if (_isPlaying && !_inCountIn) {
      _anchorBeat = clamped;
      _anchorMicros = _watch.elapsedMicroseconds;
      _rescheduleClickFromNow();
    }
    _safeNotify();
  }

  // ===========================================================================
  // Dedicated Drift-Corrected Stopwatch Audio Click Scheduler
  // ===========================================================================

  void _startClickScheduler({required int startBeatIndex}) {
    _clickTimer?.cancel();
    _clickBeatIndex = startBeatIndex;
    _clickWatch
      ..reset()
      ..start();
    _nextClickTargetMicros = 0;
    _fireScheduledClick();
  }

  void _stopClickScheduler() {
    _clickTimer?.cancel();
    _clickTimer = null;
    _clickWatch
      ..stop()
      ..reset();
    unawaited(_audio.stopClicks());
  }

  void _rescheduleClickFromNow() {
    unawaited(_audio.stopClicks());
    final intervalMicros = (60000000.0 / effectiveBpm).round();
    final curFrac = _inCountIn
        ? (countInBeatPosition.value - countInBeatPosition.value.floor())
        : (beatPosition.value - beatPosition.value.floor());
    final waitMicros =
        ((1.0 - curFrac) * intervalMicros).round().clamp(0, intervalMicros);
    _nextClickTargetMicros = _clickWatch.elapsedMicroseconds + waitMicros;
    _clickTimer?.cancel();
    _clickTimer = Timer(Duration(microseconds: waitMicros), _fireScheduledClick);
  }

  void _fireScheduledClick() {
    if (!_isPlaying || _etude == null) return;
    final e = _etude!;
    final isBeatOne = (_clickBeatIndex % e.beatsPerMeasure) == 0;
    if (_metronomeEnabled) {
      unawaited(_audio.playClick(isAccent: isBeatOne));
    }
    if (isBeatOne) {
      _fireBeatOneCue();
    }

    _clickBeatIndex++;
    final intervalMicros = (60000000.0 / effectiveBpm).round();
    _nextClickTargetMicros += intervalMicros;
    final elapsedMicros = _clickWatch.elapsedMicroseconds;
    var waitMicros = _nextClickTargetMicros - elapsedMicros;
    if (waitMicros < -intervalMicros) {
      _nextClickTargetMicros = elapsedMicros + intervalMicros;
      waitMicros = intervalMicros;
    } else if (waitMicros < 0) {
      waitMicros = 0;
    }

    _clickTimer?.cancel();
    _clickTimer = Timer(Duration(microseconds: waitMicros), _fireScheduledClick);
  }

  // ===========================================================================
  // Playback Controls
  // ===========================================================================

  Future<void> togglePlay() async {
    if (_isPlaying) {
      await pause();
    } else if (_isPaused) {
      await resume();
    } else {
      await start();
    }
  }

  Future<void> start() async {
    final e = _etude;
    if (_isPlaying || e == null) return;

    _interruptionNotice = null;
    _roundTransitionCue = null;
    _isPlaying = true;
    _isPaused = false;

    try {
      await WakelockPlus.enable();
    } catch (_) {}

    final startBeat =
        beatPosition.value.clamp(_loopStartBeat, _loopEndBeat - 0.001);
    beatPosition.value = startBeat;
    _lastClickBeat = startBeat.floor() - 1;

    if (_countInEnabled) {
      _beginCountIn(targetBeatAfterCountIn: startBeat);
    } else {
      _inCountIn = false;
      _anchorBeat = startBeat;
      _watch
        ..reset()
        ..start();
      _anchorMicros = 0;
      _startClickScheduler(startBeatIndex: startBeat.floor());
    }

    _ticker?.stop();
    _ticker?.start();
    _safeNotify();
  }

  void _beginCountIn({required double targetBeatAfterCountIn, String? cue}) {
    _inCountIn = true;
    _roundTransitionCue = cue;
    _countInAnchorBeat = targetBeatAfterCountIn;
    countInBeatPosition.value = 0.0;
    _anchorBeat = 0.0;
    _watch
      ..reset()
      ..start();
    _anchorMicros = 0;
    _startClickScheduler(startBeatIndex: 0);
  }

  Future<void> pause() async {
    if (!_isPlaying) return;
    _isPlaying = false;
    _isPaused = true;
    _lastRoutineTickMicros = 0;
    _watch.stop();
    _ticker?.stop();
    _stopClickScheduler();
    if (_routinePlan != null && !_routineComplete) {
      unawaited(_persistRoutineProgress());
    }
    try {
      await WakelockPlus.disable();
    } catch (_) {}
    _safeNotify();
  }

  Future<void> resume() async {
    if (!_isPaused || _etude == null) return;
    _interruptionNotice = null;
    _isPlaying = true;
    _isPaused = false;

    try {
      await WakelockPlus.enable();
    } catch (_) {}

    final resumeBeat =
        _inCountIn ? countInBeatPosition.value : beatPosition.value;
    _anchorBeat = resumeBeat;
    _watch
      ..reset()
      ..start();
    _anchorMicros = 0;
    _lastClickBeat = resumeBeat.floor() - 1;
    _startClickScheduler(startBeatIndex: resumeBeat.floor());
    _ticker?.stop();
    _ticker?.start();
    _safeNotify();
  }

  Future<void> stop() async {
    if (!_isPlaying && !_isPaused && !(_ticker?.isActive ?? false)) return;
    _isPlaying = false;
    _isPaused = false;
    _inCountIn = false;
    _roundTransitionCue = null;
    _loopsCompletedInCycle = 0;
    _watch
      ..stop()
      ..reset();
    _ticker?.stop();
    _stopClickScheduler();
    final resetBeat = _loopStartBeat;
    beatPosition.value = resetBeat;
    countInBeatPosition.value = 0.0;
    _lastClickBeat = resetBeat.floor() - 1;
    final e = _etude;
    if (e != null) {
      _activeMovementIndex = e.movementForBeat(resetBeat).index;
    }
    try {
      await WakelockPlus.disable();
    } catch (_) {}
    _safeNotify();
  }

  // ===========================================================================
  // Frame Tick (visual highway only — clicks run on _clickTimer above!)
  // ===========================================================================

  void _onTick(Duration _) {
    if (!_isPlaying || _etude == null) return;
    final elapsedSec = (_watch.elapsedMicroseconds - _anchorMicros) / 1000000.0;
    final deltaBeats = EtudeClock.secondsToBeats(elapsedSec, effectiveBpm);
    final rawBeat = _anchorBeat + deltaBeats;

    if (_inCountIn) {
      countInBeatPosition.value = rawBeat.clamp(0.0, 4.0);
      if (rawBeat >= 4.0) {
        _inCountIn = false;
        _roundTransitionCue = null;
        beatPosition.value = _countInAnchorBeat;
        _lastClickBeat = _countInAnchorBeat.floor() - 1;
        _anchorBeat = _countInAnchorBeat;
        _watch
          ..reset()
          ..start();
        _anchorMicros = 0;
        // Re-anchor dedicated click scheduler cleanly to Beat 1 after count-in!
        _startClickScheduler(startBeatIndex: _countInAnchorBeat.floor());
        _safeNotify();
      }
      return;
    }

    if (_isPlaying && !_inCountIn && _routinePlan != null && !_routineComplete && !_isInBreak) {
      final curMicros = _watch.elapsedMicroseconds;
      if (_lastRoutineTickMicros == 0) {
        _lastRoutineTickMicros = curMicros;
      } else {
        final dt = curMicros - _lastRoutineTickMicros;
        if (dt > 0) {
          _lastRoutineTickMicros = curMicros;
          tickRoutineClock(dt / 1000000.0);
        }
      }
    }
    advanceToBeat(rawBeat, fireClicks: false);
  }

  @visibleForTesting
  void advanceToBeat(double rawBeat, {bool fireClicks = true}) {
    final e = _etude;
    if (e == null) return;

    final startBeat = _loopStartBeat;
    final endBeat = _loopEndBeat;

    if (rawBeat >= endBeat) {
      _handleLoopCompleted(e, startBeat, fireClicks: fireClicks);
      return;
    }

    beatPosition.value = rawBeat;

    final mvtIdx = e.movementForBeat(rawBeat).index;
    if (mvtIdx != _activeMovementIndex) {
      _activeMovementIndex = mvtIdx;
      _safeNotify();
    }

    if (fireClicks) {
      final currentIntBeat = rawBeat.floor();
      if (currentIntBeat > _lastClickBeat) {
        _lastClickBeat = currentIntBeat;
        final isBeatOne = (currentIntBeat % e.beatsPerMeasure) == 0;
        if (_metronomeEnabled) {
          unawaited(_audio.playClick(isAccent: isBeatOne));
        }
        if (isBeatOne) {
          _fireBeatOneCue();
        }
        // Advance routine block cleanly at barline when block timer expired.
        if (isBeatOne && _routineBlockPendingAdvance) {
          skipToNextRoutineBlock();
          return;
        }
      }
    } else if (_routineBlockPendingAdvance &&
        (rawBeat % e.beatsPerMeasure) < 0.08 &&
        rawBeat > 0.2) {
      skipToNextRoutineBlock();
      return;
    }
  }

  @visibleForTesting
  void advanceBySeconds(double elapsedSeconds) {
    final start = beatPosition.value;
    final deltaBeats = EtudeClock.secondsToBeats(elapsedSeconds, effectiveBpm);
    final target = start + deltaBeats;
    final firstInt = start.floor() + 1;
    if (_lastClickBeat < start.floor()) {
      advanceToBeat(start, fireClicks: true);
    }
    for (var b = firstInt; b < target - 1e-6; b++) {
      if (b < _loopEndBeat) {
        advanceToBeat(b.toDouble(), fireClicks: true);
      }
    }
    if (target >= _loopEndBeat - 1e-6) {
      _handleLoopCompleted(_etude!, _loopStartBeat, fireClicks: true);
    } else {
      beatPosition.value = target;
      final mvtIdx = _etude?.movementForBeat(beatPosition.value).index ?? 0;
      if (mvtIdx != _activeMovementIndex) {
        _activeMovementIndex = mvtIdx;
        _safeNotify();
      }
    }
  }

  void _handleLoopCompleted(
    Etude e,
    double startBeat, {
    required bool fireClicks,
  }) {
    _loopsCompletedInCycle++;

    final completedMovements = _loopMode == EtudeLoopMode.movementLoop
        ? [?activeMovement]
        : e.movements;
    for (final m in completedMovements) {
      final prev = _highestCompletedPercent[m.id] ?? 0;
      if (_speedPercent > prev) {
        _highestCompletedPercent[m.id] = _speedPercent;
        unawaited(_savePrefInt(_highestPercentKey(m.id), _speedPercent));
      }
    }

    final requiredLoops =
        _loopMode == EtudeLoopMode.movementLoop ? 1 : e.loopsPerCycle;
    final cycleFinished = _loopsCompletedInCycle >= requiredLoops;

    // Auto-ramp strictly caps at 100% target (never ramps past intended target BPM).
    if (_autoRampEnabled && cycleFinished && _speedPercent < 100) {
      final nextPct = (_speedPercent + speedStepPercent).clamp(
        minSpeedPercent,
        100,
      );
      _loopsCompletedInCycle = 0;
      _speedPercent = nextPct;
      if (nextPct >= 100) {
        _targetReached = true;
      }
      unawaited(_savePrefInt(_kSpeedPercent, nextPct));
      final nextBpm = EtudeClock.effectiveBpm(targetBpm, nextPct).round();
      final cue = 'Round Complete · Next: $nextPct% ($nextBpm BPM)';
      beatPosition.value = startBeat;
      if (fireClicks) {
        _inCountIn = true;
        _roundTransitionCue = cue;
        _countInAnchorBeat = startBeat;
        countInBeatPosition.value = 0.0;
      } else {
        _beginCountIn(targetBeatAfterCountIn: startBeat, cue: cue);
      }
      _safeNotify();
      return;
    }

    if (cycleFinished && _speedPercent >= 100) {
      _targetReached = true;
    }
    if (cycleFinished) {
      _loopsCompletedInCycle = 0;
    }

    beatPosition.value = startBeat;
    _lastClickBeat = startBeat.floor() - 1;
    _anchorBeat = startBeat;
    _watch
      ..reset()
      ..start();
    _anchorMicros = 0;
    _activeMovementIndex = e.movementForBeat(startBeat).index;
    if (_isPlaying && !fireClicks) {
      // Re-anchor click scheduler at loop wrap so clicks never drift from highway!
      _startClickScheduler(startBeatIndex: startBeat.floor());
    }
    _safeNotify();
  }

  void _fireBeatOneCue() {
    beatOnePulseCounter.value = beatOnePulseCounter.value + 1;
  }

  void _safeNotify() {
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _interruptionSub?.cancel();
    _becomingNoisySub?.cancel();
    _feedbackSub?.cancel();
    _stopBreakTimer();
    _watch.stop();
    _ticker?.dispose();
    _stopClickScheduler();
    unawaited(_audio.dispose());
    feedbackSource.dispose();
    beatPosition.dispose();
    countInBeatPosition.dispose();
    beatOnePulseCounter.dispose();
    latestFeedback.dispose();
    unawaited(WakelockPlus.disable().catchError((_) {}));
    super.dispose();
  }
}
