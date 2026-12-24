import 'dart:async';
import 'dart:convert';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/metronome_models.dart';
import '../models/practice_preset.dart';
import '../models/strum_pattern.dart';
import '../services/audio_engine.dart';
import '../services/preset_storage.dart';
import '../services/strum_pattern_storage.dart';

enum PresetSortOption {
  byStrummingPattern('By Strumming Pattern'),
  customFirst('My Custom Routines First'),
  titleAZ('Song Title (A–Z)'),
  targetBpmAsc('Target BPM (Slow → Fast)');

  final String label;
  const PresetSortOption(this.label);
}

class MetronomeProvider extends ChangeNotifier {
  final AudioEngine _audio = AudioEngine();
  final PresetStorage _presetStorage = PresetStorage();
  final StrumPatternStorage _strumStorage = StrumPatternStorage();

  MetronomeMode _mode = MetronomeMode.continuous;
  int _continuousBpm = 100;
  int _activeBpm = 100;
  TimeSignature _timeSignature = TimeSignature.all.first; // 4/4 default
  Subdivision _subdivision = Subdivision.quarter;
  double _volume = 1.0;
  List<BeatAccent> _beatAccents = _defaultAccents(4);
  SpeedTrainerConfig _trainerConfig = const SpeedTrainerConfig(
    startBpm: 60,
    targetBpm: 150,
    stepIncrement: 10,
    stepIntervalSeconds: 90,
    endBehavior: EndBehavior.holdAtMax,
  );

  bool _isPlaying = false;
  bool _isPaused = false;
  int _currentBeat = -1; // 0-indexed while playing/paused, -1 when stopped
  int _currentSubPulse = 0; // 0 = main beat, 1..n-1 = subdivision click
  int _beatPulseCounter = 0; // Increments on every main beat for animation trigger

  // Precision Stopwatch-compensated scheduling state
  final Stopwatch _beatWatch = Stopwatch();
  int _nextPulseTargetMicros = 0;
  Timer? _beatTimer;

  // Speed Trainer session progress
  final Stopwatch _sessionWatch = Stopwatch();
  Timer? _progressTimer;
  int _elapsedInStepMs = 0;
  int _totalSessionElapsedMs = 0;
  bool _reachedTarget = false;
  bool _completedAndStopped = false;
  int? _pendingNextBpm; // Queued BPM waiting for current measure to finish
  bool _inCountIn = false; // True during 1-bar count-in (start or between BPM steps)
  bool _isInitialCountIn = false; // Distinguishes START count-in from step-switch count-in
  int _countInBeatsRemaining = 0;
  int _stepElapsedOffsetMs = 0; // Completed step time so count-in pauses timer cleanly
  int _stepsCompleted = 0;

  // Practice Preferences (persisted, all default false).
  // Legacy `fretpulse_beat_one_haptic_v1` is safely ignored on read.
  static const String _countInOnStartKey = 'fretpulse_count_in_on_start_v1';
  static const String _beatOneFlashKey = 'fretpulse_beat_one_flash_v1';
  bool _countInOnStart = false;
  bool _beatOneFlashEnabled = false;
  int _beatOneCueCounter = 0; // Increments strictly on Beat 1 (even when muted)

  // Audio-Focus & Interruption Handling
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  StreamSubscription<void>? _becomingNoisySub;
  String? _interruptionNotice;
  bool _isDisposed = false;

  // Tap tempo state
  final List<int> _tapTimestampsMs = [];

  // Presets (bundled JSON packs + user custom overrides)
  List<PracticePreset> _bundledPresets = [];
  List<PracticePreset> _customPresets = [];
  List<PracticePreset> _presets = [];
  String? _activePresetId;
  PresetSortOption _presetSortOption = PresetSortOption.byStrummingPattern;

  // Persistent Active Song Practice Session
  static const String _activeSongPrefsKey = 'fretpulse_active_song_session_v1';
  ActiveSongSession? _activeSongSession;
  int _requestedTabIndex = -1; // Simple cross-screen navigation trigger (-1 = none)

  // Strumming Pattern Guide
  bool _strumGuideEnabled = false;
  List<StrumPattern> _allStrumPatterns = List.of(StrumPattern.builtInPatterns);
  String? _selectedStrumPatternId = StrumPattern.builtInPatterns.first.id;
  int _currentStrumSlot = -1;
  Timer? _strumVisualTimer;

  MetronomeProvider() {
    _init();
  }

  Future<void> _init() async {
    _bundledPresets = await _presetStorage.loadBundledPacks();
    _customPresets = await _presetStorage.loadCustomPresetsOnly();
    _presets = PresetStorage.mergeWithOverrides(
      bundled: _bundledPresets,
      custom: _customPresets,
    );
    _allStrumPatterns = await _strumStorage.loadPatterns();
    await _loadPracticePreferences();
    await _loadActiveSongSession();
    _ensureValidStrumPattern();
    notifyListeners();
    try {
      await _initAudioSession();
    } catch (_) {
      // AudioSession may not be available in headless unit tests.
    }
    try {
      await _audio.init();
    } catch (_) {
      // Audio initialization may fail in headless unit tests.
    }
  }

  Future<void> _loadPracticePreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _countInOnStart = prefs.getBool(_countInOnStartKey) ?? false;
      _beatOneFlashEnabled = prefs.getBool(_beatOneFlashKey) ?? false;
    } catch (_) {
      // Safe defaults remain false.
    }
  }

  Future<void> _initAudioSession() async {
    final session = await AudioSession.instance;
    await _interruptionSub?.cancel();
    _interruptionSub = session.interruptionEventStream.listen((event) {
      if (event.begin) {
        if (_isPlaying) {
          _interruptionNotice = 'Paused — Audio interrupted';
          unawaited(pause());
        }
      }
      // On interruption end (event.begin == false), stay paused so we never
      // startle the guitarist by blasting clicks right after a call hangs up.
    });
    await _becomingNoisySub?.cancel();
    _becomingNoisySub = session.becomingNoisyEventStream.listen((_) {
      if (_isPlaying) {
        _interruptionNotice = 'Paused — Audio output disconnected';
        unawaited(pause());
      }
    });
  }

  /// Called by `HomeShell` on `AppLifecycleState.paused` / `hidden`.
  /// Ignores brief `inactive` blips (notification shade, volume overlay).
  Future<void> handleAppLifecyclePaused() async {
    if (_isPlaying) {
      await pause();
    }
  }

  Future<void> _loadActiveSongSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_activeSongPrefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _activeSongSession = ActiveSongSession.fromJson(decoded);
        }
      }
    } catch (_) {
      // Safe fallback to null
    }
  }

  Future<void> _persistActiveSongSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_activeSongSession == null) {
        await prefs.remove(_activeSongPrefsKey);
      } else {
        await prefs.setString(
          _activeSongPrefsKey,
          jsonEncode(_activeSongSession!.toJson()),
        );
      }
    } catch (_) {
      // Ignore storage error
    }
  }

  // Getters
  MetronomeMode get mode => _mode;
  int get continuousBpm => _continuousBpm;
  int get currentBpm {
    if (_isPlaying || _isPaused) return _activeBpm;
    if (_mode == MetronomeMode.speedTrainer) return _trainerConfig.startBpm;
    return _continuousBpm;
  }
  TimeSignature get timeSignature => _timeSignature;
  Subdivision get subdivision => _subdivision;
  double get volume => _volume;
  List<BeatAccent> get beatAccents => List.unmodifiable(_beatAccents);
  SpeedTrainerConfig get trainerConfig => _trainerConfig;
  bool get isPlaying => _isPlaying;
  bool get isPaused => _isPaused;
  bool get isSessionActive => _isPlaying || _isPaused;
  int get currentBeat => _currentBeat;
  int get beatPulseCounter => _beatPulseCounter;
  bool get reachedTarget => _reachedTarget;
  bool get completedAndStopped => _completedAndStopped;
  bool get inCountIn => _inCountIn;
  bool get isWaitingForBarEnd => _pendingNextBpm != null && !_inCountIn;
  int? get pendingNextBpm => _pendingNextBpm;
  bool get countInOnStart => _countInOnStart;
  bool get beatOneFlashEnabled => _beatOneFlashEnabled;
  int get beatOneCueCounter => _beatOneCueCounter;
  String? get interruptionNotice => _interruptionNotice;

  void clearInterruptionNotice() {
    if (_interruptionNotice == null) return;
    _interruptionNotice = null;
    notifyListeners();
  }

  Future<void> setCountInOnStart(bool value) async {
    if (_countInOnStart == value) return;
    _countInOnStart = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_countInOnStartKey, value);
    } catch (_) {}
  }

  Future<void> setBeatOneFlashEnabled(bool value) async {
    if (_beatOneFlashEnabled == value) return;
    _beatOneFlashEnabled = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_beatOneFlashKey, value);
    } catch (_) {}
  }
  List<PracticePreset> get presets => List.unmodifiable(_presets);
  String? get activePresetId => _activePresetId;
  PresetSortOption get presetSortOption => _presetSortOption;
  ActiveSongSession? get activeSongSession => _activeSongSession;
  int get requestedTabIndex => _requestedTabIndex;

  void requestTab(int index) {
    _requestedTabIndex = index;
    notifyListeners();
  }

  int consumeRequestedTab() {
    final idx = _requestedTabIndex;
    _requestedTabIndex = -1;
    return idx;
  }

  Future<void> setActiveSongSession(
    ActiveSongSession session, {
    bool switchToSongPracticeMode = false,
  }) async {
    _activeSongSession = session;
    _timeSignature = session.timeSignature;
    _beatAccents = _defaultAccents(session.beatsPerMeasure);
    _strumGuideEnabled = true;
    _selectedStrumPatternId = session.strummingPatternId;
    _ensureValidStrumPattern();
    if (switchToSongPracticeMode) {
      _mode = MetronomeMode.songPractice;
    }
    // Keep _continuousBpm synced to song target BPM so Tab 1 Slider & BPM never desync.
    if (session.targetBpm != null) {
      _continuousBpm = session.targetBpm!.clamp(30, 300);
    }
    if (_mode == MetronomeMode.songPractice) {
      // Fall back to 100 only for live playback engine display without mutating session.
      _activeBpm = (session.targetBpm ?? 100).clamp(30, 300);
    }
    await _persistActiveSongSession();
    notifyListeners();
  }

  Future<void> updateActiveSongSession({
    String? chordChartText,
    int? transposeOffset,
    int? targetBpm,
    String? strummingPatternId,
    BpmSource? bpmSource,
  }) async {
    final current = _activeSongSession;
    if (current == null) return;
    _activeSongSession = current.copyWith(
      chordChartText: chordChartText,
      transposeOffset: transposeOffset,
      targetBpm: targetBpm,
      strummingPatternId: strummingPatternId,
      bpmSource: bpmSource,
    );
    if (targetBpm != null) {
      final clamped = targetBpm.clamp(30, 300);
      _continuousBpm = clamped;
      _activeBpm = clamped;
      if (_isPlaying &&
          (_mode == MetronomeMode.songPractice ||
              _mode == MetronomeMode.continuous)) {
        _rescheduleNextPulseFromNow();
      }
    }
    await _persistActiveSongSession();
    notifyListeners();
  }

  void setPresetSortOption(PresetSortOption option) {
    if (_presetSortOption == option) return;
    _presetSortOption = option;
    notifyListeners();
  }

  // Strumming Pattern getters
  bool get strumGuideEnabled => _strumGuideEnabled;
  int get currentStrumSlot => _currentStrumSlot;
  List<StrumPattern> get allStrumPatterns =>
      List.unmodifiable(_allStrumPatterns);
  List<StrumPattern> get patternsForCurrentTimeSignature => _allStrumPatterns
      .where((p) => p.timeSignature == _timeSignature)
      .toList();

  StrumPattern? get selectedStrumPattern {
    final matching = patternsForCurrentTimeSignature;
    if (matching.isEmpty) return null;
    for (final p in matching) {
      if (p.id == _selectedStrumPatternId) return p;
    }
    return matching.first;
  }

  int get stepIntervalMs => _trainerConfig.stepIntervalSeconds * 1000;
  int get nextBpm {
    if (_pendingNextBpm != null) return _pendingNextBpm!;
    if (_activeBpm >= _trainerConfig.targetBpm) return _trainerConfig.targetBpm;
    final candidate = _activeBpm + _trainerConfig.stepIncrement;
    return candidate > _trainerConfig.targetBpm
        ? _trainerConfig.targetBpm
        : candidate;
  }

  int get secondsUntilNextStep {
    if (_reachedTarget) return 0;
    if (!_isPlaying && !_isPaused) return _trainerConfig.stepIntervalSeconds;
    final remainingMs =
        (stepIntervalMs - _elapsedInStepMs).clamp(0, stepIntervalMs);
    return (remainingMs / 1000.0).ceil();
  }

  double get stepProgress {
    if (_reachedTarget) return 1.0;
    if ((!_isPlaying && !_isPaused) || stepIntervalMs == 0) return 0.0;
    return (_elapsedInStepMs / stepIntervalMs).clamp(0.0, 1.0);
  }

  double get overallProgress {
    final totalMs = _trainerConfig.totalDurationSeconds * 1000;
    if (totalMs <= 0) return 1.0;
    if (_reachedTarget) return 1.0;
    return (_totalSessionElapsedMs / totalMs).clamp(0.0, 1.0);
  }

  int get totalSessionElapsedSeconds => _totalSessionElapsedMs ~/ 1000;

  static List<BeatAccent> _defaultAccents(int count) {
    return List.generate(
      count,
      (i) => i == 0 ? BeatAccent.accent : BeatAccent.normal,
    );
  }

  void setMode(MetronomeMode mode) {
    if (_mode == mode) return;
    if (_isPlaying || _isPaused) {
      unawaited(stop());
    }
    _mode = mode;
    if (mode == MetronomeMode.continuous) {
      _activeBpm = _continuousBpm;
    } else if (mode == MetronomeMode.songPractice && _activeSongSession != null) {
      final bpm = (_activeSongSession!.targetBpm ?? _continuousBpm).clamp(30, 300);
      _continuousBpm = bpm;
      _activeBpm = bpm;
      _timeSignature = _activeSongSession!.timeSignature;
      _beatAccents = _defaultAccents(_activeSongSession!.beatsPerMeasure);
      _strumGuideEnabled = true;
      _selectedStrumPatternId = _activeSongSession!.strummingPatternId;
      _ensureValidStrumPattern();
    } else {
      _activeBpm = _trainerConfig.startBpm;
    }
    _resetTrainerProgress();
    notifyListeners();
  }

  void setContinuousBpm(int bpm) {
    final clamped = bpm.clamp(30, 300);
    _continuousBpm = clamped;
    // Loaded song BPM is a starting guide, NEVER a lock: always allow adjustment!
    if (_mode == MetronomeMode.songPractice) {
      _activeBpm = clamped;
      if (_isPlaying) {
        _rescheduleNextPulseFromNow();
      }
    } else if (_mode == MetronomeMode.continuous) {
      _activeBpm = clamped;
      if (_isPlaying) {
        _rescheduleNextPulseFromNow();
      }
    }
    notifyListeners();
  }

  void adjustContinuousBpm(int delta) {
    setContinuousBpm(_continuousBpm + delta);
  }

  void setSubdivision(Subdivision subdivision) {
    if (_subdivision == subdivision) return;
    _subdivision = subdivision;
    _currentSubPulse = 0;
    if (_isPlaying) {
      _rescheduleNextPulseFromNow();
    }
    notifyListeners();
  }

  Future<void> setVolume(double value) async {
    _volume = value.clamp(0.0, 1.0);
    await _audio.setVolume(_volume);
    notifyListeners();
  }

  void tapTempo() {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (_tapTimestampsMs.isNotEmpty && nowMs - _tapTimestampsMs.last > 2000) {
      _tapTimestampsMs.clear();
    }
    _tapTimestampsMs.add(nowMs);
    if (_tapTimestampsMs.length > 6) {
      _tapTimestampsMs.removeAt(0);
    }
    if (_tapTimestampsMs.length >= 2) {
      int sumIntervals = 0;
      for (var i = 1; i < _tapTimestampsMs.length; i++) {
        sumIntervals += _tapTimestampsMs[i] - _tapTimestampsMs[i - 1];
      }
      final avgMs = sumIntervals / (_tapTimestampsMs.length - 1);
      if (avgMs > 0) {
        final bpm = (60000.0 / avgMs).round().clamp(30, 300);
        if (_mode == MetronomeMode.continuous) {
          setContinuousBpm(bpm);
        } else {
          updateTrainerConfig(_trainerConfig.copyWith(startBpm: bpm.clamp(30, 280)));
        }
      }
    }
  }

  void setTimeSignature(TimeSignature signature) {
    if (_timeSignature == signature) return;
    _timeSignature = signature;
    _beatAccents = _defaultAccents(signature.beats);
    if (_currentBeat >= signature.beats) {
      _currentBeat = 0;
    }
    _ensureValidStrumPattern();
    _currentStrumSlot = -1;
    _strumVisualTimer?.cancel();
    notifyListeners();
  }

  void setStrumGuideEnabled(bool enabled) {
    if (_strumGuideEnabled == enabled) return;
    _strumGuideEnabled = enabled;
    if (!enabled) {
      _strumVisualTimer?.cancel();
      _currentStrumSlot = -1;
    } else {
      _ensureValidStrumPattern();
    }
    notifyListeners();
  }

  void selectStrumPattern(String patternId) {
    _selectedStrumPatternId = patternId;
    _currentStrumSlot = -1;
    _strumVisualTimer?.cancel();
    notifyListeners();
  }

  Future<void> addCustomStrumPattern(StrumPattern pattern) async {
    _allStrumPatterns = [..._allStrumPatterns, pattern];
    _selectedStrumPatternId = pattern.id;
    _strumGuideEnabled = true;
    await _strumStorage.saveCustomPatterns(_allStrumPatterns);
    notifyListeners();
  }

  Future<void> deleteCustomStrumPattern(String patternId) async {
    _allStrumPatterns =
        _allStrumPatterns.where((p) => p.isBuiltIn || p.id != patternId).toList();
    if (_selectedStrumPatternId == patternId) {
      _ensureValidStrumPattern();
    }
    await _strumStorage.saveCustomPatterns(_allStrumPatterns);
    notifyListeners();
  }

  void _ensureValidStrumPattern() {
    final matching = patternsForCurrentTimeSignature;
    if (matching.isEmpty) {
      _selectedStrumPatternId = null;
      return;
    }
    final exists = matching.any((p) => p.id == _selectedStrumPatternId);
    if (!exists) {
      _selectedStrumPatternId = matching.first.id;
    }
  }

  void _scheduleStrumVisualsForBeat(int beatIndex) {
    _strumVisualTimer?.cancel();
    if (!_strumGuideEnabled || !_isPlaying || _inCountIn) {
      if (_currentStrumSlot != -1 && _inCountIn) {
        _currentStrumSlot = -1;
      }
      return;
    }

    final pattern = selectedStrumPattern;
    if (pattern == null || pattern.totalSlots == 0) return;

    final slotsPerBeat = pattern.slotsPerBeat;
    final baseSlot = (beatIndex * slotsPerBeat) % pattern.totalSlots;
    _currentStrumSlot = baseSlot;

    if (slotsPerBeat <= 1) return;

    final beatDurationMicros = 60000000.0 / _activeBpm;
    final subStepMicros = (beatDurationMicros / slotsPerBeat).round();
    int subOffset = 1;

    void scheduleNextVisualSub() {
      if (!_isPlaying || !_strumGuideEnabled || _inCountIn) return;
      if (subOffset >= slotsPerBeat) return;
      _strumVisualTimer = Timer(Duration(microseconds: subStepMicros), () {
        if (!_isPlaying || !_strumGuideEnabled || _inCountIn) return;
        _currentStrumSlot = (baseSlot + subOffset) % pattern.totalSlots;
        subOffset++;
        notifyListeners();
        scheduleNextVisualSub();
      });
    }

    scheduleNextVisualSub();
  }

  void toggleBeatAccent(int index) {
    if (index < 0 || index >= _beatAccents.length) return;
    _beatAccents[index] = _beatAccents[index].next();
    notifyListeners();
  }

  void updateTrainerConfig(SpeedTrainerConfig config) {
    final start = config.startBpm.clamp(30, 280);
    final target = config.targetBpm.clamp(40, 300);
    final adjustedTarget = target < start ? start : target;
    final stepInc = config.stepIncrement.clamp(1, 50);
    final stepSec = config.stepIntervalSeconds.clamp(5, 600);

    _trainerConfig = config.copyWith(
      startBpm: start,
      targetBpm: adjustedTarget,
      stepIncrement: stepInc,
      stepIntervalSeconds: stepSec,
    );
    _activePresetId = null;

    if (!_isPlaying && _mode == MetronomeMode.speedTrainer) {
      _isPaused = false;
      _activeBpm = _trainerConfig.startBpm;
      _currentBeat = -1;
      _sessionWatch.reset();
      _resetTrainerProgress();
    }
    notifyListeners();
  }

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
    if (_isPlaying) return;
    await _audio.init();
    await _audio.setVolume(_volume);
    await WakelockPlus.enable();

    _isPlaying = true;
    _isPaused = false;
    _completedAndStopped = false;
    _reachedTarget = false;
    _interruptionNotice = null;
    _currentBeat = -1;
    _currentSubPulse = 0;
    _elapsedInStepMs = 0;
    _totalSessionElapsedMs = 0;

    final startWithCountIn = _countInOnStart;
    if (startWithCountIn) {
      _inCountIn = true;
      _isInitialCountIn = true;
      _countInBeatsRemaining = _timeSignature.beats;
    } else {
      _inCountIn = false;
      _isInitialCountIn = false;
      _countInBeatsRemaining = 0;
    }

    if (_mode == MetronomeMode.continuous) {
      _activeBpm = _continuousBpm;
    } else if (_mode == MetronomeMode.songPractice) {
      _activeBpm = (_activeSongSession?.targetBpm ?? 100).clamp(30, 300);
    } else {
      _activeBpm = _trainerConfig.startBpm;
      if (_trainerConfig.startBpm >= _trainerConfig.targetBpm) {
        _reachedTarget = true;
      }
      _sessionWatch.reset();
      if (!startWithCountIn) {
        _sessionWatch.start();
      }
      _progressTimer?.cancel();
      _progressTimer =
          Timer.periodic(const Duration(milliseconds: 100), _onTrainerTick);
    }

    _beatWatch
      ..reset()
      ..start();
    _nextPulseTargetMicros = 0;
    _firePulse();
  }

  Future<void> pause() async {
    if (!_isPlaying) return;
    _isPlaying = false;
    _isPaused = true;
    _beatTimer?.cancel();
    _beatTimer = null;
    _strumVisualTimer?.cancel();
    _strumVisualTimer = null;
    _progressTimer?.cancel();
    _progressTimer = null;
    _beatWatch.stop();
    unawaited(_audio.stopAllClicks());
    if (_mode == MetronomeMode.speedTrainer) {
      _sessionWatch.stop();
      if (!_inCountIn && _pendingNextBpm == null) {
        _elapsedInStepMs = _sessionWatch.elapsedMilliseconds.clamp(0, stepIntervalMs);
        _totalSessionElapsedMs = _stepElapsedOffsetMs + _elapsedInStepMs;
      }
    }
    await WakelockPlus.disable();
    notifyListeners();
  }

  Future<void> resume() async {
    if (!_isPaused) return;
    await _audio.init();
    await _audio.setVolume(_volume);
    await WakelockPlus.enable();

    _isPlaying = true;
    _isPaused = false;
    _interruptionNotice = null;
    _currentSubPulse = 0;

    if (_mode == MetronomeMode.speedTrainer) {
      if (!_inCountIn && _pendingNextBpm == null && !_reachedTarget) {
        _sessionWatch.start();
      }
      _progressTimer?.cancel();
      _progressTimer =
          Timer.periodic(const Duration(milliseconds: 100), _onTrainerTick);
    }

    _beatWatch
      ..reset()
      ..start();
    _nextPulseTargetMicros = 0;
    _firePulse();
  }

  Future<void> stop() async {
    if (!_isPlaying && !_isPaused && !_beatTimerActive) return;
    _isPlaying = false;
    _isPaused = false;
    _beatTimer?.cancel();
    _beatTimer = null;
    _strumVisualTimer?.cancel();
    _strumVisualTimer = null;
    _progressTimer?.cancel();
    _progressTimer = null;
    _beatWatch.stop();
    unawaited(_audio.stopAllClicks());
    _sessionWatch
      ..stop()
      ..reset();
    _currentBeat = -1;
    _currentSubPulse = 0;
    _currentStrumSlot = -1;
    if (!_completedAndStopped) {
      _resetTrainerProgress();
    }
    if (_mode == MetronomeMode.speedTrainer) {
      _activeBpm = _trainerConfig.startBpm;
    } else {
      _activeBpm = _continuousBpm;
    }
    await WakelockPlus.disable();
    if (!_isDisposed) notifyListeners();
  }

  bool get _beatTimerActive => _beatTimer?.isActive ?? false;

  void _resetTrainerProgress() {
    _elapsedInStepMs = 0;
    _totalSessionElapsedMs = 0;
    _reachedTarget = false;
    _completedAndStopped = false;
    _pendingNextBpm = null;
    _inCountIn = false;
    _isInitialCountIn = false;
    _countInBeatsRemaining = 0;
    _stepElapsedOffsetMs = 0;
    _stepsCompleted = 0;
  }

  void _firePulse() {
    if (!_isPlaying) return;

    final pulsesPerBeat = _subdivision.pulsesPerBeat;
    if (_currentSubPulse == 0) {
      // Check if we just finished a full measure and need to transition BPM or finish count-in.
      final atEndOfMeasure = _currentBeat == _timeSignature.beats - 1;
      if (atEndOfMeasure && _inCountIn && _countInBeatsRemaining <= 0) {
        if (_isInitialCountIn) {
          // Initial START count-in finished: begin Beat 1 normally without counting as a step.
          _inCountIn = false;
          _isInitialCountIn = false;
          _currentBeat = -1;
          if (_mode == MetronomeMode.speedTrainer && !_reachedTarget) {
            _elapsedInStepMs = 0;
            _stepsCompleted = 0;
            _stepElapsedOffsetMs = 0;
            _sessionWatch
              ..reset()
              ..start();
          }
        } else if (_mode == MetronomeMode.speedTrainer) {
          // Speed Trainer step-transition count-in finished! Begin actual step at new BPM.
          _inCountIn = false;
          _elapsedInStepMs = 0;
          _stepsCompleted++;
          _stepElapsedOffsetMs = _stepsCompleted * stepIntervalMs;
          _currentBeat = -1;
          if (_activeBpm >= _trainerConfig.targetBpm) {
            _reachedTarget = true;
            _elapsedInStepMs = stepIntervalMs;
            if (_trainerConfig.endBehavior == EndBehavior.stopAtMax) {
              _completedAndStopped = true;
              unawaited(stop());
              return;
            }
          } else {
            _sessionWatch
              ..reset()
              ..start();
          }
        }
      } else if (_mode == MetronomeMode.speedTrainer &&
          atEndOfMeasure &&
          _pendingNextBpm != null &&
          !_inCountIn) {
        // Switch BPM cleanly on the barline and start 1 full-measure count-in.
        _activeBpm = _pendingNextBpm!;
        _pendingNextBpm = null;
        _inCountIn = true;
        _isInitialCountIn = false;
        _countInBeatsRemaining = _timeSignature.beats;
        _currentBeat = -1;
        // Freeze session watch during count-in so user gets full step duration.
        _sessionWatch.stop();
      }

      _currentBeat = (_currentBeat + 1) % _timeSignature.beats;
      _beatPulseCounter++;

      // Silent visual Beat-1 cue (fires even when click audio is muted).
      if (_currentBeat == 0) {
        _beatOneCueCounter++;
      }

      if (_inCountIn) {
        // Count-in plays crisp main clicks (1, 2, 3, 4) with accent on beat 1.
        _countInBeatsRemaining--;
        _currentStrumSlot = -1;
        _strumVisualTimer?.cancel();
        unawaited(_audio.playClick(isAccent: _currentBeat == 0));
      } else {
        final accent = _beatAccents[_currentBeat];
        if (accent != BeatAccent.mute) {
          unawaited(_audio.playClick(isAccent: accent == BeatAccent.accent));
        }
        _scheduleStrumVisualsForBeat(_currentBeat);
      }
      notifyListeners();
    } else if (!_inCountIn) {
      // Skip subdivisions during the 1-bar count-in so "1, 2, 3, 4" is crystal clear.
      final accent = _beatAccents[_currentBeat];
      if (accent != BeatAccent.mute) {
        unawaited(_audio.playClick(isAccent: false, isSubdivision: true));
      }
    }

    _currentSubPulse = (_currentSubPulse + 1) % pulsesPerBeat;

    // Schedule next pulse using Stopwatch-compensated drift correction
    final intervalMicros =
        (60000000.0 / (_activeBpm * pulsesPerBeat)).round();
    _nextPulseTargetMicros += intervalMicros;
    final elapsedMicros = _beatWatch.elapsedMicroseconds;
    int waitMicros = _nextPulseTargetMicros - elapsedMicros;

    // If UI thread stalled severely (> 1 pulse late), re-anchor cleanly instead of bursting.
    if (waitMicros < -intervalMicros) {
      _nextPulseTargetMicros = elapsedMicros + intervalMicros;
      waitMicros = intervalMicros;
    } else if (waitMicros < 0) {
      waitMicros = 0;
    }

    _beatTimer?.cancel();
    _beatTimer = Timer(Duration(microseconds: waitMicros), _firePulse);
  }

  void _rescheduleNextPulseFromNow() {
    final intervalMicros =
        (60000000.0 / (_activeBpm * _subdivision.pulsesPerBeat)).round();
    _nextPulseTargetMicros = _beatWatch.elapsedMicroseconds + intervalMicros;
    _beatTimer?.cancel();
    _beatTimer = Timer(Duration(microseconds: intervalMicros), _firePulse);
  }

  void _onTrainerTick(Timer timer) {
    if (!_isPlaying || _mode != MetronomeMode.speedTrainer) {
      timer.cancel();
      return;
    }

    // While counting in or waiting for the current bar to finish, don't advance step timer.
    if (_inCountIn || _pendingNextBpm != null || _reachedTarget) {
      notifyListeners();
      return;
    }

    final stepMs = stepIntervalMs;
    final elapsedThisStep = _sessionWatch.elapsedMilliseconds;
    _elapsedInStepMs = elapsedThisStep.clamp(0, stepMs);
    _totalSessionElapsedMs = _stepElapsedOffsetMs + _elapsedInStepMs;

    if (elapsedThisStep >= stepMs) {
      final candidate = (_activeBpm + _trainerConfig.stepIncrement)
          .clamp(_trainerConfig.startBpm, _trainerConfig.targetBpm);
      if (candidate > _activeBpm) {
        // Queue the jump for the end of the current measure (never mid-bar!).
        _pendingNextBpm = candidate;
        _elapsedInStepMs = stepMs;
        _sessionWatch.stop();
      } else {
        _reachedTarget = true;
        _elapsedInStepMs = stepMs;
      }
    }

    notifyListeners();
  }

  // Preset Management
  void applyPreset(PracticePreset preset) {
    if (_isPlaying || _isPaused) {
      unawaited(stop());
    }

    // Keep user's current mode so Continuous, Speed Trainer & Song Practice feel integrated:
    // - Continuous / Song Practice load the song's original (target) BPM.
    // - Speed Trainer loads the dynamic warm-up ramp config (start → target BPM).
    _continuousBpm = preset.targetBpm.clamp(30, 300);
    _trainerConfig = preset.toSpeedTrainerConfig();
    _timeSignature = preset.timeSignature;
    _beatAccents = _defaultAccents(preset.beatsPerMeasure);
    _activeBpm = _mode == MetronomeMode.speedTrainer
        ? preset.startBpm
        : _continuousBpm;
    _activePresetId = preset.id;

    // Exact load behavior: only turn on strumming when preset has it enabled.
    if (preset.isStrummingEnabled) {
      _strumGuideEnabled = true;
      if (preset.strummingPatternId != null) {
        _selectedStrumPatternId = preset.strummingPatternId;
      }
      _ensureValidStrumPattern();
    } else {
      _strumGuideEnabled = false;
      _strumVisualTimer?.cancel();
      _currentStrumSlot = -1;
    }

    _resetTrainerProgress();
    notifyListeners();
  }

  Future<void> saveCurrentAsPreset(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;

    final activePattern = _strumGuideEnabled ? selectedStrumPattern : null;
    final preset = PracticePreset(
      id: 'preset_${DateTime.now().millisecondsSinceEpoch}',
      name: trimmed,
      startBpm: _trainerConfig.startBpm,
      targetBpm: _trainerConfig.targetBpm,
      stepIncrement: _trainerConfig.stepIncrement,
      stepIntervalSeconds: _trainerConfig.stepIntervalSeconds,
      beatsPerMeasure: _timeSignature.beats,
      beatUnit: _timeSignature.unit,
      endBehavior: _trainerConfig.endBehavior,
      isBuiltIn: false,
      isCustomUserPreset: true,
      isStrummingEnabled: _strumGuideEnabled,
      strummingPatternId: _strumGuideEnabled ? activePattern?.id : null,
      strummingPatternName: _strumGuideEnabled ? activePattern?.name : null,
    );

    _customPresets = [..._customPresets, preset];
    _presets = PresetStorage.mergeWithOverrides(
      bundled: _bundledPresets,
      custom: _customPresets,
    );
    _activePresetId = preset.id;
    await _presetStorage.saveCustomPresets(_customPresets);
    notifyListeners();
  }

  /// Saves a complete Song Finder preset (including chords, key, bpmSource, and transpose offset).
  Future<PracticePreset> saveCompleteSongPreset({
    required String title,
    required String artist,
    required int targetBpm,
    int? halfTimeBpm,
    required TimeSignature timeSignature,
    required String strummingPatternId,
    required String strummingPatternName,
    String? songKey,
    String? chordChartText,
    int transposeOffset = 0,
    BpmSource bpmSource = BpmSource.userCustom,
    BpmStatus bpmStatus = BpmStatus.unverified,
    String? sourceTrackId,
    String? replacesPresetId,
    int? startBpm,
  }) async {
    final clampedTarget = targetBpm.clamp(30, 300);
    final computedStart = startBpm ?? computeWarmupStartBpm(clampedTarget) ?? 30;
    final preset = PracticePreset(
      id: 'song_preset_${DateTime.now().millisecondsSinceEpoch}',
      name: title.trim().isEmpty ? 'Untitled Song' : title.trim(),
      artist: artist.trim().isEmpty ? null : artist.trim(),
      startBpm: computedStart,
      targetBpm: clampedTarget,
      halfTimeBpm: halfTimeBpm,
      stepIncrement: 5,
      stepIntervalSeconds: 60,
      beatsPerMeasure: timeSignature.beats,
      beatUnit: timeSignature.unit,
      endBehavior: EndBehavior.holdAtMax,
      isBuiltIn: false,
      isCustomUserPreset: true,
      isStrummingEnabled: true,
      strummingPatternId: strummingPatternId,
      strummingPatternName:
          StrumPattern.nameById(strummingPatternId) ?? strummingPatternName,
      songKey: songKey,
      chordChartText: chordChartText,
      transposeOffset: transposeOffset,
      bpmSource: bpmSource,
      bpmStatus: bpmStatus,
      sourceTrackId: sourceTrackId,
      replacesPresetId: replacesPresetId,
    );

    if (replacesPresetId != null && replacesPresetId.isNotEmpty) {
      _customPresets = [
        ..._customPresets.where((p) => p.replacesPresetId != replacesPresetId),
        preset,
      ];
    } else {
      _customPresets = [..._customPresets, preset];
    }
    _presets = PresetStorage.mergeWithOverrides(
      bundled: _bundledPresets,
      custom: _customPresets,
    );
    _activePresetId = preset.id;
    await _presetStorage.saveCustomPresets(_customPresets);
    notifyListeners();
    return preset;
  }

  /// Removes a local override for a bundled preset, restoring the original bundled entry.
  Future<void> resetBundledOverride(String bundledId) async {
    final before = _customPresets.length;
    _customPresets = _customPresets
        .where((p) => p.replacesPresetId != bundledId)
        .toList();
    if (_customPresets.length == before) return;
    _presets = PresetStorage.mergeWithOverrides(
      bundled: _bundledPresets,
      custom: _customPresets,
    );
    await _presetStorage.saveCustomPresets(_customPresets);
    notifyListeners();
  }

  Future<void> deletePreset(String id) async {
    _customPresets =
        _customPresets.where((p) => p.isBuiltIn || p.id != id).toList();
    _presets = PresetStorage.mergeWithOverrides(
      bundled: _bundledPresets,
      custom: _customPresets,
    );
    if (_activePresetId == id) {
      _activePresetId = null;
    }
    await _presetStorage.saveCustomPresets(_customPresets);
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _interruptionSub?.cancel();
    _becomingNoisySub?.cancel();
    _beatTimer?.cancel();
    _strumVisualTimer?.cancel();
    _progressTimer?.cancel();
    _beatWatch.stop();
    unawaited(_audio.stopAllClicks());
    _sessionWatch.stop();
    super.dispose();
  }
}
