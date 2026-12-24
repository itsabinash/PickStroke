import 'dart:math' as math;
import 'dart:typed_data';

class WavGenerator {
  static const int sampleRate = 44100;

  /// Synthesizes a crisp, punchy metronome click WAV.
  /// [frequency] e.g., 1200 Hz for accent beat, 800 Hz for normal beats.
  static Uint8List generateClickWav({
    required double frequency,
    double durationSeconds = 0.045,
    double volume = 0.92,
    bool isAccent = false,
  }) {
    final numSamples = (sampleRate * durationSeconds).round();
    final samples = Int16List(numSamples);

    for (var i = 0; i < numSamples; i++) {
      final t = i / sampleRate;
      // Ultra-fast attack (1ms) and crisp exponential decay
      final attack = t < 0.001 ? t / 0.001 : 1.0;
      final decayRate = isAccent ? 95.0 : 115.0;
      final env = attack * math.exp(-decayRate * t);

      // Slight pitch drop at attack gives a snappy woodblock/percussive click
      final instFreq = frequency * (1.0 + (isAccent ? 0.35 : 0.25) * math.exp(-220.0 * t));
      final phase = 2.0 * math.pi * instFreq * t;
      final fundamental = math.sin(phase);
      final harmonic = (isAccent ? 0.32 : 0.18) * math.sin(2.0 * phase);

      final value = ((fundamental + harmonic) * env * volume).clamp(-1.0, 1.0);
      samples[i] = (value * 32767).round();
    }

    return _encodePcm16Wav(samples, sampleRate);
  }

  /// Synthesizes a warm guitar-like reference tone WAV for tuning by ear.
  static Uint8List generateReferenceToneWav({
    required double frequency,
    double durationSeconds = 1.8,
    double volume = 0.78,
  }) {
    final numSamples = (sampleRate * durationSeconds).round();
    final samples = Int16List(numSamples);

    for (var i = 0; i < numSamples; i++) {
      final t = i / sampleRate;
      final attack = t < 0.008 ? t / 0.008 : 1.0;
      final env = attack * math.exp(-1.9 * t);
      final releaseFade = t > durationSeconds - 0.12
          ? ((durationSeconds - t) / 0.12).clamp(0.0, 1.0)
          : 1.0;

      final w = 2.0 * math.pi * frequency * t;
      // Plucked string harmonic blend (higher harmonics decay faster)
      final s1 = 1.00 * math.sin(w);
      final s2 = 0.45 * math.exp(-2.8 * t) * math.sin(2 * w);
      final s3 = 0.22 * math.exp(-4.5 * t) * math.sin(3 * w);
      final s4 = 0.10 * math.exp(-6.5 * t) * math.sin(4 * w);

      final raw = (s1 + s2 + s3 + s4) / 1.55;
      final value = (raw * env * releaseFade * volume).clamp(-1.0, 1.0);
      samples[i] = (value * 32767).round();
    }

    return _encodePcm16Wav(samples, sampleRate);
  }

  static Uint8List _encodePcm16Wav(Int16List samples, int sampleRate) {
    final dataSize = samples.length * 2;
    final byteData = ByteData(44 + dataSize);

    // RIFF header
    _writeAscii(byteData, 0, 'RIFF');
    byteData.setUint32(4, 36 + dataSize, Endian.little);
    _writeAscii(byteData, 8, 'WAVE');

    // fmt chunk
    _writeAscii(byteData, 12, 'fmt ');
    byteData.setUint32(16, 16, Endian.little); // PCM chunk size
    byteData.setUint16(20, 1, Endian.little); // PCM format
    byteData.setUint16(22, 1, Endian.little); // Mono
    byteData.setUint32(24, sampleRate, Endian.little);
    byteData.setUint32(28, sampleRate * 2, Endian.little); // Byte rate
    byteData.setUint16(32, 2, Endian.little); // Block align
    byteData.setUint16(34, 16, Endian.little); // Bits per sample

    // data chunk
    _writeAscii(byteData, 36, 'data');
    byteData.setUint32(40, dataSize, Endian.little);

    for (var i = 0; i < samples.length; i++) {
      byteData.setInt16(44 + i * 2, samples[i], Endian.little);
    }

    return byteData.buffer.asUint8List();
  }

  static void _writeAscii(ByteData data, int offset, String text) {
    for (var i = 0; i < text.length; i++) {
      data.setUint8(offset + i, text.codeUnitAt(i));
    }
  }
}
