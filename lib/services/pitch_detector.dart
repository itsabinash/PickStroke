import 'dart:math' as math;

import '../models/tuner_models.dart';

/// High-precision YIN fundamental frequency detector tailored for guitar (70 Hz – 1000 Hz).
class PitchDetector {
  final int sampleRate;
  final double minFrequency;
  final double maxFrequency;
  final double yinThreshold;
  final double minRmsThreshold;

  static const List<String> _noteNames = [
    'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'
  ];

  const PitchDetector({
    this.sampleRate = 44100,
    this.minFrequency = 68.0, // Comfortably covers Drop D (73.42 Hz)
    this.maxFrequency = 1000.0,
    this.yinThreshold = 0.14,
    this.minRmsThreshold = 0.008,
  });

  PitchResult? detect(List<double> samples) {
    final n = samples.length;
    if (n < 1024) return null;

    // 1. RMS noise gate
    double sumSq = 0.0;
    for (var i = 0; i < n; i++) {
      sumSq += samples[i] * samples[i];
    }
    final rms = math.sqrt(sumSq / n);
    if (rms < minRmsThreshold) return null;

    final maxTau = math.min((sampleRate / minFrequency).ceil(), n ~/ 2 - 1);
    final minTau = math.max((sampleRate / maxFrequency).floor(), 2);
    final halfLen = n ~/ 2;

    if (maxTau <= minTau || halfLen <= maxTau) return null;

    // 2. YIN difference function d(tau)
    final yinBuffer = List<double>.filled(maxTau + 1, 0.0);
    for (var tau = 1; tau <= maxTau; tau++) {
      double diff = 0.0;
      for (var i = 0; i < halfLen; i++) {
        final delta = samples[i] - samples[i + tau];
        diff += delta * delta;
      }
      yinBuffer[tau] = diff;
    }

    // 3. Cumulative mean normalized difference function d'(tau)
    yinBuffer[0] = 1.0;
    double runningSum = 0.0;
    for (var tau = 1; tau <= maxTau; tau++) {
      runningSum += yinBuffer[tau];
      if (runningSum == 0) {
        yinBuffer[tau] = 1.0;
      } else {
        yinBuffer[tau] = yinBuffer[tau] * tau / runningSum;
      }
    }

    // 4. Absolute threshold search
    int tauEstimate = -1;
    for (var tau = minTau; tau <= maxTau; tau++) {
      if (yinBuffer[tau] < yinThreshold) {
        while (tau + 1 <= maxTau && yinBuffer[tau + 1] < yinBuffer[tau]) {
          tau++;
        }
        tauEstimate = tau;
        break;
      }
    }

    if (tauEstimate == -1) return null;

    final confidence = (1.0 - yinBuffer[tauEstimate]).clamp(0.0, 1.0);
    if (confidence < 0.72) return null;

    // 5. Parabolic interpolation for sub-sample frequency precision
    double betterTau = tauEstimate.toDouble();
    if (tauEstimate > 1 && tauEstimate < maxTau) {
      final s0 = yinBuffer[tauEstimate - 1];
      final s1 = yinBuffer[tauEstimate];
      final s2 = yinBuffer[tauEstimate + 1];
      final denom = 2 * (2 * s1 - s2 - s0);
      if (denom.abs() > 1e-10) {
        betterTau = tauEstimate + (s2 - s0) / denom;
      }
    }

    final frequency = sampleRate / betterTau;
    if (frequency < minFrequency || frequency > maxFrequency) return null;

    return _frequencyToPitchResult(frequency, confidence);
  }

  PitchResult _frequencyToPitchResult(double frequency, double confidence) {
    final midiFloat = 69.0 + 12.0 * (math.log(frequency / 440.0) / math.ln2);
    final midiNearest = midiFloat.round();
    final cents = ((midiFloat - midiNearest) * 100.0).clamp(-50.0, 50.0);

    final noteIndex = ((midiNearest % 12) + 12) % 12;
    final octave = (midiNearest ~/ 12) - 1;
    final pitchClass = _noteNames[noteIndex];

    return PitchResult(
      frequency: frequency,
      noteName: '$pitchClass$octave',
      pitchClass: pitchClass,
      octave: octave,
      cents: cents,
      confidence: confidence,
    );
  }
}
