import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/tuner_models.dart';
import '../services/audio_engine.dart';
import '../services/pitch_detector.dart';

enum TunerStatus {
  idle,
  requestingPermission,
  listening,
  permissionDenied,
  permissionPermanentlyDenied,
  error,
}

class TunerProvider extends ChangeNotifier {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioEngine _audio = AudioEngine();
  final PitchDetector _detector = const PitchDetector(sampleRate: 44100);

  TunerStatus _status = TunerStatus.idle;
  String? _errorMessage;
  GuitarTuningPreset _tuningPreset = GuitarTuningPreset.standard;
  PitchResult? _currentPitch;
  double _smoothedCents = 0.0;
  double _smoothedFreq = 0.0;
  int? _playingStringNumber;

  StreamSubscription<Uint8List>? _audioSub;
  final List<double> _sampleBuffer = [];
  static const int _windowSize = 4096;
  static const int _hopSize = 2048;
  int _samplesSinceLastAnalyze = 0;
  Timer? _holdTimer;

  // Getters
  TunerStatus get status => _status;
  String? get errorMessage => _errorMessage;
  GuitarTuningPreset get tuningPreset => _tuningPreset;
  GuitarTuning get activeTuning => GuitarTuning.byPreset(_tuningPreset);
  PitchResult? get currentPitch => _currentPitch;
  double get smoothedCents => _smoothedCents;
  double get smoothedFreq => _smoothedFreq;
  int? get playingStringNumber => _playingStringNumber;
  bool get isListening => _status == TunerStatus.listening;

  GuitarString? get closestString {
    final freq = _smoothedFreq > 0 ? _smoothedFreq : _currentPitch?.frequency;
    if (freq == null || freq <= 0) return null;

    GuitarString? best;
    double bestAbsCents = double.infinity;
    for (final s in activeTuning.strings) {
      final centsDiff = (1200.0 * (math.log(freq / s.frequency) / math.ln2)).abs();
      if (centsDiff < bestAbsCents) {
        bestAbsCents = centsDiff;
        best = s;
      }
    }
    return best;
  }

  void setTuningPreset(GuitarTuningPreset preset) {
    if (_tuningPreset == preset) return;
    _tuningPreset = preset;
    notifyListeners();
  }

  Future<void> startListening() async {
    if (_status == TunerStatus.listening || _status == TunerStatus.requestingPermission) {
      return;
    }

    _status = TunerStatus.requestingPermission;
    _errorMessage = null;
    notifyListeners();

    final permStatus = await Permission.microphone.request();
    if (permStatus.isPermanentlyDenied) {
      _status = TunerStatus.permissionPermanentlyDenied;
      notifyListeners();
      return;
    }
    if (!permStatus.isGranted) {
      _status = TunerStatus.permissionDenied;
      notifyListeners();
      return;
    }

    try {
      await _audio.init();
      await WakelockPlus.enable();
      _sampleBuffer.clear();
      _samplesSinceLastAnalyze = 0;

      const config = RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 44100,
        numChannels: 1,
        autoGain: false,
        echoCancel: false,
        noiseSuppress: false,
      );

      final stream = await _recorder.startStream(config);
      _audioSub = stream.listen(
        _onAudioChunk,
        onError: (Object err) {
          _status = TunerStatus.error;
          _errorMessage = err.toString();
          notifyListeners();
        },
      );

      _status = TunerStatus.listening;
      notifyListeners();
    } catch (e) {
      _status = TunerStatus.error;
      _errorMessage = 'Could not access microphone: $e';
      notifyListeners();
    }
  }

  Future<void> stopListening() async {
    _holdTimer?.cancel();
    _holdTimer = null;
    await _audioSub?.cancel();
    _audioSub = null;
    try {
      if (await _recorder.isRecording()) {
        await _recorder.stop();
      }
    } catch (_) {
      // Safe to ignore on teardown.
    }
    _sampleBuffer.clear();
    if (_status == TunerStatus.listening || _status == TunerStatus.requestingPermission) {
      _status = TunerStatus.idle;
    }
    await WakelockPlus.disable();
    notifyListeners();
  }

  void _onAudioChunk(Uint8List bytes) {
    final byteData = ByteData.sublistView(bytes);
    final sampleCount = bytes.length ~/ 2;
    for (var i = 0; i < sampleCount; i++) {
      final intSample = byteData.getInt16(i * 2, Endian.little);
      _sampleBuffer.add(intSample / 32768.0);
    }
    _samplesSinceLastAnalyze += sampleCount;

    if (_sampleBuffer.length > _windowSize * 2) {
      _sampleBuffer.removeRange(0, _sampleBuffer.length - _windowSize);
    }

    if (_sampleBuffer.length >= _windowSize && _samplesSinceLastAnalyze >= _hopSize) {
      _samplesSinceLastAnalyze = 0;
      final window = _sampleBuffer.sublist(_sampleBuffer.length - _windowSize);
      final result = _detector.detect(window);

      if (result != null) {
        _holdTimer?.cancel();
        if (_currentPitch == null || _currentPitch!.noteName != result.noteName) {
          _smoothedCents = result.cents;
          _smoothedFreq = result.frequency;
        } else {
          // Smooth jitter for a responsive, readable needle
          _smoothedCents = _smoothedCents * 0.65 + result.cents * 0.35;
          _smoothedFreq = _smoothedFreq * 0.7 + result.frequency * 0.3;
        }
        _currentPitch = result;
        notifyListeners();

        _holdTimer = Timer(const Duration(milliseconds: 1400), () {
          _currentPitch = null;
          _smoothedCents = 0.0;
          _smoothedFreq = 0.0;
          notifyListeners();
        });
      }
    }
  }

  Future<void> playReferenceString(GuitarString string) async {
    _playingStringNumber = string.stringNumber;
    notifyListeners();
    await _audio.playReferenceTone(string.frequency, string.noteName);

    Future.delayed(const Duration(milliseconds: 1600), () {
      if (_playingStringNumber == string.stringNumber) {
        _playingStringNumber = null;
        notifyListeners();
      }
    });
  }

  Future<void> openSettings() async {
    await openAppSettings();
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _audioSub?.cancel();
    _recorder.dispose();
    super.dispose();
  }
}
