import 'metronome_models.dart';
import 'practice_preset.dart';

enum SongSource {
  preset('Preset'),
  deezer('Deezer'),
  itunes('iTunes'),
  getSongBpm('GetSongBPM'),
  manual('Manual');

  final String label;
  const SongSource(this.label);

  BpmSource toBpmSource({bool hasKnownBpm = true}) {
    switch (this) {
      case SongSource.preset:
        return BpmSource.curatedUnverified;
      case SongSource.deezer:
        return hasKnownBpm ? BpmSource.deezer : BpmSource.itunesUnknown;
      case SongSource.itunes:
        return BpmSource.itunesUnknown;
      case SongSource.getSongBpm:
        return BpmSource.getSongBpm;
      case SongSource.manual:
        return BpmSource.userCustom;
    }
  }
}

/// Normalizes a song title or artist for deduplication:
/// - lowercases
/// - folds Latin diacritics (e.g. `é -> e`, `ñ -> n`)
/// - strips common noise tags (`Remastered`, `Acoustic`, `Live`, `From "..."`, `feat.`)
/// - preserves Indic / Devanagari characters & combining marks (`U+0900–U+097F`).
String normalizeSongToken(String input) {
  var s = input.toLowerCase().trim();

  // Fold common Latin diacritics without touching Indic combining marks.
  const latinFold = <String, String>{
    'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a',
    'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ĕ': 'e', 'ė': 'e',
    'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i',
    'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o', 'ō': 'o',
    'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u',
    'ñ': 'n', 'ç': 'c', 'ÿ': 'y', 'ý': 'y', 'ß': 'ss', 'æ': 'ae', 'œ': 'oe',
  };
  final buf = StringBuffer();
  for (final rune in s.runes) {
    final ch = String.fromCharCode(rune);
    buf.write(latinFold[ch] ?? ch);
  }
  s = buf.toString();

  // Strip targeted release/noise tags inside parentheses/brackets or after hyphen.
  s = s.replaceAll(
    RegExp(
      r'[\(\[]\s*(?:from\s+["\x27]?[^)\]]*|\d{4}\s+remaster(?:ed)?|remaster(?:ed)?(?:\s+\d{4})?|acoustic(?:\s+version)?|live(?:\s+at\s+[^)\]]*)?|radio\s+edit|feat\.?[^)\]]*|ft\.?[^)\]]*|original\s+motion\s+picture\s+soundtrack|deluxe(?:\s+edition)?)\s*[\)\]]',
    ),
    ' ',
  );
  s = s.replaceAll(
    RegExp(r'\s*-\s*(?:remaster(?:ed)?(?:\s+\d{4})?|\d{4}\s+remaster(?:ed)?|acoustic|live|radio\s+edit|single\s+version)\b.*$'),
    ' ',
  );
  s = s.replaceAll(RegExp(r'\b(?:feat\.?|ft\.?)\s+.*$'), ' ');

  // Keep ASCII alphanumerics and Devanagari block (U+0900–U+097F).
  s = s.replaceAll(RegExp(r'[^a-z0-9\u0900-\u097F]+'), ' ').trim();
  return s;
}

class SongSearchResult {
  final String id;
  final String title;
  final String artist;
  final int? bpm;
  final SongSource source;
  final PracticePreset? preset;
  final String? language;
  final bool isIndianContext;

  const SongSearchResult({
    required this.id,
    required this.title,
    required this.artist,
    this.bpm,
    this.source = SongSource.getSongBpm,
    this.preset,
    this.language,
    this.isIndianContext = false,
  });

  factory SongSearchResult.fromGetSongBpmJson(Map<String, dynamic> json) {
    final artistObj = json['artist'];
    final artistName = artistObj is Map<String, dynamic>
        ? (artistObj['name'] as String? ?? 'Unknown Artist')
        : 'Unknown Artist';
    final rawTempo = json['tempo'];
    final parsed = rawTempo is num
        ? rawTempo.round()
        : int.tryParse(rawTempo?.toString() ?? '');
    return SongSearchResult(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] as String?) ?? 'Untitled',
      artist: artistName,
      bpm: (parsed != null && parsed > 0) ? parsed.clamp(30, 300) : null,
      source: SongSource.getSongBpm,
      isIndianContext: false,
    );
  }

  factory SongSearchResult.fromDeezerJson(Map<String, dynamic> json) {
    final artistObj = json['artist'];
    final artistName = artistObj is Map<String, dynamic>
        ? (artistObj['name'] as String? ?? 'Unknown Artist')
        : 'Unknown Artist';
    final rawBpm = json['bpm'];
    final parsed = rawBpm is num ? rawBpm.round() : null;
    return SongSearchResult(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] as String?) ?? 'Untitled',
      artist: artistName,
      bpm: (parsed != null && parsed > 0) ? parsed.clamp(30, 300) : null,
      source: SongSource.deezer,
      isIndianContext: false,
    );
  }

  factory SongSearchResult.fromItunesJson(Map<String, dynamic> json) {
    return SongSearchResult(
      id: (json['trackId'] ?? '').toString(),
      title: (json['trackName'] as String?) ?? 'Untitled',
      artist: (json['artistName'] as String?) ?? 'Unknown Artist',
      bpm: null, // iTunes Search API does not provide BPM.
      source: SongSource.itunes,
      isIndianContext: false,
    );
  }

  factory SongSearchResult.fromPreset(PracticePreset preset) {
    final artistOrMovie = (preset.artist != null && preset.artist!.isNotEmpty)
        ? preset.artist!
        : (preset.movie ?? 'Pickstroke Library');
    return SongSearchResult(
      id: preset.id,
      title: preset.name,
      artist: artistOrMovie,
      bpm: preset.targetBpm,
      source: SongSource.preset,
      preset: preset,
      language: preset.language,
      isIndianContext:
          preset.language == 'hi' || preset.regionTags.contains('bollywood'),
    );
  }

  /// Devanagari-safe deduplication key combining normalized title & artist.
  String get normalizedKey {
    final t = normalizeSongToken(title);
    final a = normalizeSongToken(artist);
    return '$t|$a';
  }
}

class SongDetails {
  final String id;
  final String title;
  final String artist;
  final int? tempo; // Null when authoritative BPM is unavailable.
  final int? halfTimeBpm;
  final TimeSignature timeSignature;
  final String? keyOf;
  final SongSource source;
  final BpmSource bpmSource;
  final bool bpmNeedsAdjustment;
  final bool isIndianContext;
  final String? language;
  final String? presetStrummingPatternId;
  final String? chordChartText;
  final int transposeOffset;

  const SongDetails({
    required this.id,
    required this.title,
    required this.artist,
    this.tempo,
    this.halfTimeBpm,
    required this.timeSignature,
    this.keyOf,
    this.source = SongSource.manual,
    this.bpmSource = BpmSource.userCustom,
    this.bpmNeedsAdjustment = false,
    this.isIndianContext = false,
    this.language,
    this.presetStrummingPatternId,
    this.chordChartText,
    this.transposeOffset = 0,
  });

  /// Suggested half-time BPM within 30–300 bounds (or null if out of range / unknown).
  int? get suggestedHalfTimeBpm {
    if (halfTimeBpm != null && halfTimeBpm! >= 30 && halfTimeBpm! <= 300) {
      return halfTimeBpm;
    }
    return computeHalfTimeBpm(tempo);
  }

  /// Suggested double-time BPM within 30–300 bounds (or null if out of range / unknown).
  int? get suggestedDoubleTimeBpm => computeDoubleTimeBpm(tempo);

  static int? computeHalfTimeBpm(int? bpm) {
    if (bpm == null || bpm <= 0) return null;
    final half = (bpm / 2.0).round();
    return (half >= 30 && half <= 300) ? half : null;
  }

  static int? computeDoubleTimeBpm(int? bpm) {
    if (bpm == null || bpm <= 0) return null;
    final doubled = bpm * 2;
    return (doubled >= 30 && doubled <= 300) ? doubled : null;
  }

  factory SongDetails.fromGetSongBpmJson(
    Map<String, dynamic> json, {
    String fallbackTitle = 'Untitled',
    String fallbackArtist = 'Unknown Artist',
  }) {
    final artistObj = json['artist'];
    final artistName = artistObj is Map<String, dynamic>
        ? (artistObj['name'] as String? ?? fallbackArtist)
        : fallbackArtist;

    final rawTempo = json['tempo'];
    final parsedTempo = rawTempo is num
        ? rawTempo.round()
        : int.tryParse(rawTempo?.toString() ?? '') ?? 0;
    final hasTempo = parsedTempo > 0;

    final rawSig = (json['time_sig'] as String?)?.trim() ?? '4/4';
    final timeSignature = _parseTimeSignature(rawSig);

    final rawKey = (json['key_of'] as String?)?.trim();
    return SongDetails(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] as String?) ?? fallbackTitle,
      artist: artistName,
      tempo: hasTempo ? parsedTempo.clamp(30, 300) : null,
      timeSignature: timeSignature,
      keyOf: (rawKey != null && rawKey.isNotEmpty) ? rawKey : null,
      source: SongSource.getSongBpm,
      bpmSource: BpmSource.getSongBpm,
      bpmNeedsAdjustment: !hasTempo,
      isIndianContext: false,
    );
  }

  factory SongDetails.fromPreset(PracticePreset preset) {
    final artistOrMovie = (preset.artist != null && preset.artist!.isNotEmpty)
        ? preset.artist!
        : (preset.movie ?? 'Pickstroke Library');
    return SongDetails(
      id: preset.id,
      title: preset.name,
      artist: artistOrMovie,
      tempo: preset.targetBpm.clamp(30, 300),
      halfTimeBpm: preset.halfTimeBpm,
      timeSignature: preset.timeSignature,
      keyOf: preset.songKey,
      source: SongSource.preset,
      bpmSource: preset.bpmSource,
      bpmNeedsAdjustment: false,
      isIndianContext:
          preset.language == 'hi' || preset.regionTags.contains('bollywood'),
      language: preset.language,
      presetStrummingPatternId:
          preset.isStrummingEnabled ? preset.strummingPatternId : null,
      chordChartText: preset.chordChartText,
      transposeOffset: preset.transposeOffset,
    );
  }

  static TimeSignature _parseTimeSignature(String raw) {
    final parts = raw.split('/');
    if (parts.length == 2) {
      final beats = int.tryParse(parts[0].trim());
      final unit = int.tryParse(parts[1].trim());
      if (beats != null && unit != null) {
        final candidate = TimeSignature(beats, unit);
        if (TimeSignature.all.contains(candidate)) {
          return candidate;
        }
      }
    }
    return const TimeSignature(4, 4);
  }
}
