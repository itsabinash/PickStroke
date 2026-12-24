import 'audio_engine.dart';

/// Pure timing & speed-% math helper (unit tested with exact floating-point BPM).
class EtudeClock {
  const EtudeClock._();

  static double effectiveBpm(int targetBpm, int speedPercent) =>
      targetBpm * (speedPercent / 100.0);

  static double beatsPerSecond(num bpm) => bpm / 60.0;

  static double beatsToSeconds(double beats, num bpm) =>
      bpm <= 0 ? 0.0 : beats * (60.0 / bpm);

  static double secondsToBeats(double seconds, num bpm) =>
      seconds * (bpm / 60.0);

  static double secondsPerNote(num bpm, int notesPerBeat) =>
      (bpm <= 0 || notesPerBeat <= 0) ? 0.0 : 60.0 / (bpm * notesPerBeat);

  static double notesPerMinute(num bpm, int notesPerBeat) =>
      bpm * notesPerBeat.toDouble();
}

/// Abstract audio seam so click playback remains decoupled from the highway
/// clock and can be swapped cleanly for another backend later if needed.
abstract class EtudeAudioBackend {
  Future<void> init();
  Future<void> playClick({required bool isAccent});
  Future<void> stopClicks() async {}
  Future<void> dispose();
}

/// Default lean Phase 1 backend reusing FretPulse's synthesized [AudioEngine]
/// metronome clicks (no bundled samples, no synthesized guitar guide tones).
class FretPulseEtudeAudioBackend implements EtudeAudioBackend {
  final AudioEngine _clickEngine = AudioEngine();

  @override
  Future<void> init() async {
    try {
      await _clickEngine.init();
    } catch (_) {
      // Safe no-op in headless widget tests without platform channels.
    }
  }

  @override
  Future<void> playClick({required bool isAccent}) async {
    try {
      await _clickEngine.playClick(isAccent: isAccent);
    } catch (_) {}
  }

  // AudioEngine is a shared app-wide singleton; cancel active clicks cleanly.
  @override
  Future<void> stopClicks() async {
    try {
      await _clickEngine.stopAllClicks();
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    await stopClicks();
  }
}
