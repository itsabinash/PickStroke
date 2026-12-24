import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/metronome_models.dart';
import '../models/practice_preset.dart';
import '../models/song_models.dart';
import '../models/strum_pattern.dart';

class SongLookupService {
  final http.Client _client;
  final String _storefrontCode;

  // In-memory session cache for lazy GetSongBPM enrichment (never persisted to bundled JSON).
  final Map<String, SongDetails> _enrichmentCache = {};

  SongLookupService({http.Client? client, String? storefrontCode})
      : _client = client ?? http.Client(),
        _storefrontCode = resolveStorefrontCountry(
          storefrontCode ?? PlatformDispatcher.instance.locale.countryCode,
        );

  /// Validates a 2-letter ISO country code for iTunes Search API; falls back to `US`.
  static String resolveStorefrontCountry(String? rawCode) {
    if (rawCode == null) return 'US';
    final upper = rawCode.trim().toUpperCase();
    if (RegExp(r'^[A-Z]{2}$').hasMatch(upper)) return upper;
    return 'US';
  }

  String get storefrontCode => _storefrontCode;

  /// Multi-tier search:
  /// Tier 1: Local bundled JSON presets (en_global + hi_in + user custom)
  /// Tier 2: Deezer Public API (free, no key)
  /// Tier 3: iTunes Search API (device-locale storefront, free, no key)
  /// Tier 4: GetSongBPM API (Western tracks with BPM/key/time sig)
  /// Deduplicates by Devanagari-safe normalized "title|artist".
  Future<List<SongSearchResult>> searchAllTiers(
    String query, {
    List<PracticePreset> localPresets = const [],
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    // Tier 1: Instant local preset matches
    final lower = trimmed.toLowerCase();
    final localHits = localPresets
        .where(
          (p) =>
              p.name.toLowerCase().contains(lower) ||
              (p.artist?.toLowerCase().contains(lower) ?? false) ||
              (p.movie?.toLowerCase().contains(lower) ?? false),
        )
        .take(10)
        .map(SongSearchResult.fromPreset)
        .toList();

    // Tiers 2, 3, and 4 run in parallel with independent error isolation.
    final remoteResults = await Future.wait<List<SongSearchResult>>([
      _searchDeezer(trimmed).catchError((_) => const <SongSearchResult>[]),
      _searchItunesLocale(trimmed).catchError((_) => const <SongSearchResult>[]),
      searchGetSongBpm(trimmed).catchError((_) => const <SongSearchResult>[]),
    ]);

    final combined = <SongSearchResult>[
      ...localHits,
      ...remoteResults[0], // Deezer
      ...remoteResults[2], // GetSongBPM
      ...remoteResults[1], // iTunes (locale storefront)
    ];

    return deduplicateResults(combined);
  }

  static List<SongSearchResult> deduplicateResults(
    List<SongSearchResult> results,
  ) {
    final seen = <String>{};
    final deduped = <SongSearchResult>[];
    for (final item in results) {
      final key = item.normalizedKey;
      if (seen.add(key)) {
        deduped.add(item);
      }
    }
    return deduped;
  }

  /// Tier 2: Deezer Public API search (free, no API key).
  Future<List<SongSearchResult>> _searchDeezer(String query) async {
    final uri = Uri.parse(
      'https://api.deezer.com/search?q=${Uri.encodeComponent(query)}&limit=10',
    );
    final response = await _client.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return const [];

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return const [];
    final data = decoded['data'];
    if (data is! List<dynamic>) return const [];

    return data
        .whereType<Map<String, dynamic>>()
        .map(SongSearchResult.fromDeezerJson)
        .where((s) => s.id.isNotEmpty)
        .toList();
  }

  /// Tier 2 detail fetch: Deezer track BPM (nullable if omitted/0).
  Future<SongDetails> _getDeezerDetails(SongSearchResult result) async {
    int? bpm;
    try {
      final uri = Uri.parse(
        'https://api.deezer.com/track/${Uri.encodeComponent(result.id)}',
      );
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final rawBpm = decoded is Map<String, dynamic> ? decoded['bpm'] : null;
        final parsed = rawBpm is num ? rawBpm.round() : 0;
        if (parsed > 0) bpm = parsed.clamp(30, 300);
      }
    } catch (_) {
      bpm = null;
    }

    final isIndian = looksIndianTrack(result.title, result.artist);
    if (bpm != null) {
      return SongDetails(
        id: result.id,
        title: result.title,
        artist: result.artist,
        tempo: bpm,
        timeSignature: const TimeSignature(4, 4),
        source: SongSource.deezer,
        bpmSource: BpmSource.deezer,
        bpmNeedsAdjustment: false,
        isIndianContext: isIndian,
      );
    }

    // Lazy on-demand enrichment via GetSongBPM only when user selects this track.
    final enriched = await _tryEnrichWithGetSongBpm(
      result.title,
      result.artist,
    );
    if (enriched != null) {
      return SongDetails(
        id: result.id,
        title: result.title,
        artist: result.artist,
        tempo: enriched.tempo,
        timeSignature: enriched.timeSignature,
        keyOf: enriched.keyOf,
        source: SongSource.getSongBpm,
        bpmSource: BpmSource.getSongBpm,
        bpmNeedsAdjustment: enriched.tempo == null,
        isIndianContext: isIndian,
      );
    }

    return SongDetails(
      id: result.id,
      title: result.title,
      artist: result.artist,
      tempo: null,
      timeSignature: const TimeSignature(4, 4),
      source: SongSource.deezer,
      bpmSource: BpmSource.itunesUnknown,
      bpmNeedsAdjustment: true,
      isIndianContext: isIndian,
    );
  }

  /// Tier 3: iTunes Search API using device-locale storefront (free, no API key).
  Future<List<SongSearchResult>> _searchItunesLocale(String query) async {
    final uri = Uri.parse(
      'https://itunes.apple.com/search'
      '?term=${Uri.encodeComponent(query)}'
      '&entity=song'
      '&country=$_storefrontCode'
      '&limit=10',
    );
    final response = await _client.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return const [];

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return const [];
    final results = decoded['results'];
    if (results is! List<dynamic>) return const [];

    return results
        .whereType<Map<String, dynamic>>()
        .map(SongSearchResult.fromItunesJson)
        .where((s) => s.id.isNotEmpty)
        .toList();
  }

  /// Tier 4: GetSongBPM API search (Western tracks with BPM, key & time signature).
  Future<List<SongSearchResult>> searchGetSongBpm(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty || ApiConfig.getSongBpmApiKey.isEmpty) return const [];

    final uri = Uri.parse(
      '${ApiConfig.getSongBpmBaseUrl}/search/'
      '?api_key=${ApiConfig.getSongBpmApiKey}'
      '&type=song'
      '&lookup=${Uri.encodeComponent(trimmed)}'
      '&limit=10',
    );

    final response = await _client.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return const [];

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return const [];
    final searchList = decoded['search'];
    if (searchList is! List<dynamic>) return const [];

    return searchList
        .whereType<Map<String, dynamic>>()
        .map(SongSearchResult.fromGetSongBpmJson)
        .where((s) => s.id.isNotEmpty)
        .toList();
  }

  /// Lazy on-demand enrichment for tracks missing BPM (in-memory cache, short timeout).
  /// Never logs API keys or full request URLs.
  Future<SongDetails?> _tryEnrichWithGetSongBpm(
    String title,
    String artist,
  ) async {
    final cacheKey =
        '${normalizeSongToken(title)}|${normalizeSongToken(artist)}';
    if (_enrichmentCache.containsKey(cacheKey)) {
      return _enrichmentCache[cacheKey];
    }

    try {
      final lookupQuery = '$title $artist'.trim();
      final matches = await searchGetSongBpm(lookupQuery)
          .timeout(const Duration(seconds: 5));
      if (matches.isEmpty) return null;

      final best = matches.first;
      final details = await getSongDetails(
        best.id,
        fallbackTitle: title,
        fallbackArtist: artist,
      ).timeout(const Duration(seconds: 5));
      if (details.tempo != null) {
        _enrichmentCache[cacheKey] = details;
        return details;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Unified detail resolver for any tier.
  Future<SongDetails> getSongDetailsForResult(SongSearchResult result) async {
    switch (result.source) {
      case SongSource.preset:
        return SongDetails.fromPreset(result.preset!);
      case SongSource.deezer:
        return _getDeezerDetails(result);
      case SongSource.itunes:
        final isIndian = looksIndianTrack(result.title, result.artist);
        final enriched = await _tryEnrichWithGetSongBpm(
          result.title,
          result.artist,
        );
        if (enriched != null) {
          return SongDetails(
            id: result.id,
            title: result.title,
            artist: result.artist,
            tempo: enriched.tempo,
            timeSignature: enriched.timeSignature,
            keyOf: enriched.keyOf,
            source: SongSource.getSongBpm,
            bpmSource: BpmSource.getSongBpm,
            bpmNeedsAdjustment: enriched.tempo == null,
            isIndianContext: isIndian,
          );
        }
        return SongDetails(
          id: result.id,
          title: result.title,
          artist: result.artist,
          tempo: null,
          timeSignature: const TimeSignature(4, 4),
          source: SongSource.itunes,
          bpmSource: BpmSource.itunesUnknown,
          bpmNeedsAdjustment: true,
          isIndianContext: isIndian,
        );
      case SongSource.getSongBpm:
        return getSongDetails(
          result.id,
          fallbackTitle: result.title,
          fallbackArtist: result.artist,
        );
      case SongSource.manual:
        return SongDetails(
          id: result.id,
          title: result.title,
          artist: result.artist,
          tempo: null,
          timeSignature: const TimeSignature(4, 4),
          source: SongSource.manual,
          bpmSource: BpmSource.userCustom,
          bpmNeedsAdjustment: true,
        );
    }
  }

  Future<SongDetails> getSongDetails(
    String songId, {
    String fallbackTitle = 'Untitled',
    String fallbackArtist = 'Unknown Artist',
  }) async {
    if (ApiConfig.getSongBpmApiKey.isEmpty) {
      throw Exception('GetSongBPM API key is not configured.');
    }
    final uri = Uri.parse(
      '${ApiConfig.getSongBpmBaseUrl}/song/'
      '?api_key=${ApiConfig.getSongBpmApiKey}'
      '&id=${Uri.encodeComponent(songId)}',
    );

    final response = await _client.get(uri).timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw Exception('Song details lookup failed (${response.statusCode})');
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Unexpected response format from song details provider');
    }

    final songJson = decoded['song'];
    if (songJson is! Map<String, dynamic>) {
      throw Exception('Song details not found');
    }

    return SongDetails.fromGetSongBpmJson(
      songJson,
      fallbackTitle: fallbackTitle,
      fallbackArtist: fallbackArtist,
    );
  }

  /// Explicit keyword/pack cue heuristic for Indian Taal suggestions.
  /// Never triggered solely by device locale or iTunes storefront.
  static bool looksIndianTrack(String title, String artist) {
    final text = '$title $artist'.toLowerCase();
    const keywords = [
      'arijit', 'shreya', 'sonu', 'atif', 'rahaman', 'rahman', 'pritam',
      'kishore', 'lata', 'rafi', 'asha bhosle', 'udit narayan', 'alka yagnik',
      'jubin', 'darshan raval', 'armaan malik', 'shankar mahadevan',
      'amit trivedi', 'mohit chauhan', 'sunidhi', 'vishal-shekhar', 'jagjit',
      'ghazal', 'bhajan', 'qawwali', 'bollywood', 'hindi', 'desi', 'punjabi',
      'sufi', 'kun faya', 'hoshwalon', 'albela sajan',
    ];
    return keywords.any(text.contains) ||
        RegExp(r'[\u0900-\u097F]').hasMatch(text);
  }

  /// Unbiased strumming pattern recommendation driven by time signature, tempo,
  /// and explicit language/pack/genre cues (`language == 'hi'` or `isIndianContext`).
  static StrumPattern recommendPattern(
    TimeSignature timeSignature,
    int? tempo, {
    String? language,
    bool isIndianContext = false,
  }) {
    final useIndian = isIndianContext || language == 'hi';
    final effectiveTempo = tempo ?? 100;

    if (timeSignature == const TimeSignature(3, 4)) {
      return _byId(useIndian ? 'builtin_dadra_34' : 'builtin_waltz_34');
    }
    if (timeSignature == const TimeSignature(6, 8)) {
      return _byId('builtin_rolling_ballad_68');
    }
    if (timeSignature == const TimeSignature(7, 8)) {
      return _byId('builtin_rupak_78');
    }
    if (timeSignature == const TimeSignature(10, 8)) {
      return _byId('builtin_jhaptaal_108');
    }

    // 4/4 (or fallback) BPM-based smart selection
    if (effectiveTempo < 80) {
      return _byId('builtin_slow_ballad_16');
    } else if (effectiveTempo <= 105) {
      return _byId(useIndian ? 'builtin_keherwa_44' : 'builtin_island_strum');
    } else if (effectiveTempo <= 130) {
      return _byId(useIndian ? 'builtin_syncopated_a' : 'builtin_syncopated_b');
    } else {
      return _byId(useIndian ? 'builtin_syncopated_c' : 'builtin_driving_rock');
    }
  }

  static StrumPattern _byId(String id) {
    return StrumPattern.builtInPatterns.firstWhere(
      (p) => p.id == id,
      orElse: () => StrumPattern.builtInPatterns.first,
    );
  }

  static List<StrumPattern> patternsForMeter(TimeSignature timeSignature) {
    return StrumPattern.builtInPatterns
        .where((p) => p.timeSignature == timeSignature)
        .toList();
  }
}
