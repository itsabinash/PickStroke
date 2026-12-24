import 'package:flutter_soloud/flutter_soloud.dart';

import 'wav_generator.dart';

/// Unified low-latency audio engine backed by `flutter_soloud` (C++ / miniaudio).
///
/// All metronome clicks and guitar reference tones are synthesized in pure Dart
/// and loaded directly into RAM via [SoLoud.loadMem] — zero temp files, zero
/// Android `SoundPool` recycling bugs, and crisp synchronous handle triggering.
class AudioEngine {
  static final AudioEngine _instance = AudioEngine._internal();
  factory AudioEngine() => _instance;
  AudioEngine._internal();

  bool _initialized = false;
  double _volume = 1.0;

  AudioSource? _accentSource;
  AudioSource? _normalSource;
  AudioSource? _subSource;

  final List<SoundHandle> _activeClickHandles = [];
  final Map<String, AudioSource> _toneSources = {};
  SoundHandle? _activeToneHandle;

  double get volume => _volume;

  Future<void> setVolume(double value) async {
    _volume = value.clamp(0.0, 1.0);
  }

  Future<void> init() async {
    if (_initialized) return;

    final soloud = SoLoud.instance;
    if (!soloud.isInitialized) {
      await soloud.init(
        sampleRate: WavGenerator.sampleRate,
        bufferSize: 2048,
        renderAheadFrames: 2048,
        devicePeriodFrames: 256,
        lowLatency: true,
        // Keep default idle timeout (500ms) so Android releases AudioMix wakelock when idle.
      );
    }

    _accentSource = await soloud.loadMem(
      'fretpulse_click_accent.wav',
      WavGenerator.generateClickWav(
        frequency: 1200,
        durationSeconds: 0.045,
        volume: 0.95,
        isAccent: true,
      ),
    );
    _normalSource = await soloud.loadMem(
      'fretpulse_click_normal.wav',
      WavGenerator.generateClickWav(
        frequency: 800,
        durationSeconds: 0.040,
        volume: 0.85,
        isAccent: false,
      ),
    );
    _subSource = await soloud.loadMem(
      'fretpulse_click_sub.wav',
      WavGenerator.generateClickWav(
        frequency: 600,
        durationSeconds: 0.025,
        volume: 0.55,
        isAccent: false,
      ),
    );

    _initialized = true;
  }

  /// Triggers a preloaded RAM click synchronously via SoLoud (just-in-time from
  /// our monotonic Stopwatch scheduler — safe for ultra-slow 2–5 s/beat tempos).
  Future<void> playClick({
    required bool isAccent,
    bool isSubdivision = false,
  }) async {
    if (!_initialized) {
      await init();
    }
    if (_volume <= 0.001) return;

    final soloud = SoLoud.instance;
    if (!soloud.isInitialized) return;

    final source = isSubdivision
        ? _subSource
        : (isAccent ? _accentSource : _normalSource);
    if (source == null) return;

    final gain = isSubdivision ? _volume * 0.65 : _volume;
    final handle = soloud.play(source, volume: gain);
    _activeClickHandles.add(handle);

    // Prune stale handles so the list stays bounded over hours of practice.
    if (_activeClickHandles.length > 8) {
      _activeClickHandles.removeWhere((h) => !soloud.getIsValidVoiceHandle(h));
    }
  }

  /// Cancels any active or queued click handles immediately (called on pause,
  /// stop, seek, tempo change, loop switch, or audio interruption).
  Future<void> stopAllClicks() async {
    final soloud = SoLoud.instance;
    if (!soloud.isInitialized) {
      _activeClickHandles.clear();
      return;
    }
    final handles = List<SoundHandle>.from(_activeClickHandles);
    _activeClickHandles.clear();
    for (final h in handles) {
      try {
        if (soloud.getIsValidVoiceHandle(h)) {
          await soloud.stop(h);
        }
      } catch (_) {}
    }
  }

  Future<void> playReferenceTone(double frequency, String label) async {
    if (!_initialized) {
      await init();
    }

    final soloud = SoLoud.instance;
    if (!soloud.isInitialized) return;

    await stopReferenceTone();

    final safeKey = '${label}_${frequency.toStringAsFixed(2)}'
        .replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
    var source = _toneSources[safeKey];
    if (source == null) {
      source = await soloud.loadMem(
        'fretpulse_tone_$safeKey.wav',
        WavGenerator.generateReferenceToneWav(frequency: frequency),
      );
      _toneSources[safeKey] = source;
    }

    _activeToneHandle = soloud.play(source, volume: 0.9);
  }

  Future<void> stopReferenceTone() async {
    final handle = _activeToneHandle;
    _activeToneHandle = null;
    if (handle == null) return;
    final soloud = SoLoud.instance;
    if (!soloud.isInitialized) return;
    try {
      if (soloud.getIsValidVoiceHandle(handle)) {
        await soloud.stop(handle);
      }
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stopAllClicks();
    await stopReferenceTone();
    final soloud = SoLoud.instance;
    if (soloud.isInitialized) {
      if (_accentSource != null) await soloud.disposeSource(_accentSource!);
      if (_normalSource != null) await soloud.disposeSource(_normalSource!);
      if (_subSource != null) await soloud.disposeSource(_subSource!);
      for (final s in _toneSources.values) {
        await soloud.disposeSource(s);
      }
      soloud.deinit();
    }
    _accentSource = null;
    _normalSource = null;
    _subSource = null;
    _toneSources.clear();
    _initialized = false;
  }
}
