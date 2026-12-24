import 'dart:convert';

class ChordLyricLine {
  final String chordsLine;
  final String lyricsLine;
  final bool isSectionHeader;

  const ChordLyricLine({
    required this.chordsLine,
    required this.lyricsLine,
    this.isSectionHeader = false,
  });

  bool get isEmpty => chordsLine.trim().isEmpty && lyricsLine.trim().isEmpty;
  bool get hasChords => chordsLine.trim().isNotEmpty;
}

class ParsedChordSheet {
  final int capoFret;
  final List<ChordLyricLine> lines;
  final int removedHeaderLines;
  final int removedFooterLines;
  final int removedClutterLines;
  final String rawText;

  const ParsedChordSheet({
    required this.capoFret,
    required this.lines,
    this.removedHeaderLines = 0,
    this.removedFooterLines = 0,
    this.removedClutterLines = 0,
    this.rawText = '',
  });

  int get totalRemovedLines =>
      removedHeaderLines + removedFooterLines + removedClutterLines;
}

/// Alias matching ChordSheetParser naming cleanly.
typedef ChordSheetParser = ChordChartParser;

/// Smart parser & transposer designed for effortless "Select All → Copy"
/// pasting from standard chord sheets and community blogs (zero scraping).
class ChordChartParser {
  static const List<String> _chromaticSharp = [
    'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'
  ];

  static const Map<String, int> _noteToSemitone = {
    'C': 0,
    'B#': 0,
    'C#': 1,
    'Db': 1,
    'D': 2,
    'D#': 3,
    'Eb': 3,
    'E': 4,
    'Fb': 4,
    'F': 5,
    'E#': 5,
    'F#': 6,
    'Gb': 6,
    'G': 7,
    'G#': 8,
    'Ab': 8,
    'A': 9,
    'A#': 10,
    'Bb': 10,
    'B': 11,
    'Cb': 11,
  };

  static final RegExp _chordTokenRegex = RegExp(
    r'^([A-G][#b]?)(m|maj|min|dim|aug|sus|add)?([0-9#b+\-]*)(?:/([A-G][#b]?))?$',
  );

  static final RegExp _chordProInlineRegex = RegExp(r'\[([^\]]+)\]');

  static final RegExp _capoRegex = RegExp(
    r'\bcapo\b\s*(?:on\s+|at\s+|:\s*|-\s*|\s+)?(\d{1,2})(?:st|nd|rd|th)?(?:\s*fret)?\b',
    caseSensitive: false,
  );

  static final RegExp _noiseLineRegex = RegExp(
    r'^\s*(search|views|[\d,\.]+\s*views|added\s+to\s+favorites?|[\d,\.]+\s*favorites?|rating\s*:|last\s+edit\s*:|author\s*:?|contributors?\s*:?|chords?\s+by\b|tabbed\s+by\b|arranged\s+by\b|difficulty\s*:|tuning\s*:|key\s*:|tone\b|autoscroll|listen\b|pdf\b|print\b|transpose\b|font\b|report\b|download\b|sign\s+in\b|log\s+in\b|subscribe\b|share\b|x-?ray\b|simplify\b|comments?\b|related\b|rate\s+this|official\s+tab|submitted\s+by|album\s*:|movie\s*:|artist\s*:|song\s*:|tempo\s*:|bpm\s*:)',
    caseSensitive: false,
  );

  static final RegExp _ratingStarsRegex = RegExp(
    r'^[★☆⭐\s\d\./()]+$',
  );

  static final RegExp _footerStartRegex = RegExp(
    r'^\s*(comments?|leave\s+a\s+comment|related\s+(songs|chords|tabs)|more\s+from|you\s+may\s+also\s+like|report\s+bad|contributors?|about\s+this\s+tab)\b',
    caseSensitive: false,
  );

  static final RegExp _asciiTabLineRegex = RegExp(
    r'^\s*[eEBGDAa]\s*\|[\-0-9hpbr/\\~xX| ]{4,}',
  );

  static final RegExp _sectionHeaderRegex = RegExp(
    r'^\s*[\[\(]?\s*(Verse|Chorus|Bridge|Intro|Outro|Pre-Chorus|Pre Chorus|Interlude|Solo|Hook|Refrain|Mukhda|Antara|Instrumental|Ending)[^\]\)]*[\]\)]?\s*:?\s*$',
    caseSensitive: false,
  );

  static final RegExp _strumTokenRegex = RegExp(
    r'^(?:[1-9]|10|[&eaDUxX↓↑\-·\|]+)$',
  );

  static final RegExp _singleChordLineRegex = RegExp(
    r'^\s*([A-G][#b]?)(m|maj|min|dim|aug|sus|add)?([0-9#b+\-]*)(?:/([A-G][#b]?))?\s*$',
  );

  /// Detects Capo fret (e.g., `Capo: 3`, `Capo 3rd fret`, `Capo on 2nd`).
  static int detectCapoFret(String rawText) {
    final match = _capoRegex.firstMatch(rawText);
    if (match == null) return 0;
    final fret = int.tryParse(match.group(1) ?? '');
    if (fret == null || fret < 0 || fret > 11) return 0;
    return fret;
  }

  /// Parses full chord sheet, returning detected [capoFret], cleaning stats,
  /// original [rawText], and cleaned/aligned lines.
  static ParsedChordSheet parseSheet(
    String rawText, {
    int transposeSemitones = 0,
  }) {
    final capoFret = detectCapoFret(rawText);
    if (rawText.trim().isEmpty) {
      return ParsedChordSheet(
        capoFret: capoFret,
        lines: const [],
        rawText: rawText,
      );
    }

    final rawLines = const LineSplitter().convert(rawText);
    var removedClutter = 0;

    // Step 1: Strip webpage UI clutter, ASCII tabs, vertical Chords/Strumming legend blocks, and Capo directive lines.
    final preCleaned = <String>[];
    var i = 0;
    while (i < rawLines.length) {
      final raw = rawLines[i].replaceAll('[]', '').replaceAll('\t', '    ');
      final trimmed = raw.trim();

      if (trimmed.isEmpty) {
        preCleaned.add('');
        i++;
        continue;
      }

      // Skip vertical `Chords` legend header + consecutive standalone single-chord lines
      if (RegExp(r'^chords?\s*:?$', caseSensitive: false).hasMatch(trimmed)) {
        removedClutter++;
        i++;
        while (i < rawLines.length) {
          final next = rawLines[i].trim();
          if (next.isEmpty) {
            i++;
            continue;
          }
          if (_singleChordLineRegex.hasMatch(next)) {
            removedClutter++;
            i++;
            continue;
          }
          break;
        }
        continue;
      }

      // Skip vertical `Strumming` legend header + consecutive beat-token lines
      if (RegExp(r'^strumming(\s+pattern)?\s*:?$', caseSensitive: false)
          .hasMatch(trimmed)) {
        removedClutter++;
        i++;
        while (i < rawLines.length) {
          final next = rawLines[i].trim();
          if (next.isEmpty) {
            i++;
            continue;
          }
          final tokens = next.split(RegExp(r'\s+'));
          if (tokens.isNotEmpty &&
              tokens.every((t) => _strumTokenRegex.hasMatch(t))) {
            removedClutter++;
            i++;
            continue;
          }
          break;
        }
        continue;
      }

      if (_noiseLineRegex.hasMatch(trimmed) ||
          _asciiTabLineRegex.hasMatch(trimmed) ||
          _ratingStarsRegex.hasMatch(trimmed) ||
          (_capoRegex.hasMatch(trimmed) && trimmed.length < 36)) {
        removedClutter++;
        i++;
        continue;
      }

      // Skip trailing single-chord-only standalone legend clusters near top if preceded by noise
      preCleaned.add(raw);
      i++;
    }

    // Step 2: Song-boundary trimming — start at first genuine section header
    // or first genuine chord-progression / chord-over-lyric line.
    var startIdx = 0;
    for (var k = 0; k < preCleaned.length; k++) {
      final line = preCleaned[k];
      final t = line.trim();
      if (t.isEmpty) continue;
      final isGenuineStart = _sectionHeaderRegex.hasMatch(t) ||
          _containsChordPro(t) ||
          (isChordLine(t) && t.split(RegExp(r'\s+')).length >= 2);
      if (isGenuineStart) {
        startIdx = k;
        break;
      }
    }
    final removedHeader = preCleaned
        .sublist(0, startIdx)
        .where((l) => l.trim().isNotEmpty)
        .length;

    // Step 3: Trim trailing footer/comments/related blocks.
    var endIdx = preCleaned.length;
    for (var k = startIdx; k < preCleaned.length; k++) {
      final t = preCleaned[k].trim();
      if (_footerStartRegex.hasMatch(t)) {
        endIdx = k;
        break;
      }
    }
    final removedFooter = preCleaned
        .sublist(endIdx)
        .where((l) => l.trim().isNotEmpty)
        .length;

    final bounded = preCleaned.sublist(startIdx, endIdx);

    // Collapse excessive blank lines.
    final cleanedLines = <String>[];
    var lastWasBlank = true;
    for (final line in bounded) {
      if (line.trim().isEmpty) {
        if (!lastWasBlank) {
          cleanedLines.add('');
          lastWasBlank = true;
        }
      } else {
        cleanedLines.add(line);
        lastWasBlank = false;
      }
    }
    while (cleanedLines.isNotEmpty && cleanedLines.last.trim().isEmpty) {
      cleanedLines.removeLast();
    }

    // Step 4: Parse cleaned lines into aligned chord-over-lyric pairs.
    final result = <ChordLyricLine>[];
    i = 0;
    while (i < cleanedLines.length) {
      final line = cleanedLines[i];

      if (line.trim().isEmpty) {
        result.add(const ChordLyricLine(chordsLine: '', lyricsLine: ''));
        i++;
        continue;
      }

      if (_sectionHeaderRegex.hasMatch(line)) {
        result.add(ChordLyricLine(
          chordsLine: '',
          lyricsLine: line.trim(),
          isSectionHeader: true,
        ));
        i++;
        continue;
      }

      if (_containsChordPro(line)) {
        result.add(_parseChordProLine(line, transposeSemitones));
        i++;
        continue;
      }

      if (isChordLine(line)) {
        final transposedChords = transposeChordLine(line, transposeSemitones);
        if (i + 1 < cleanedLines.length &&
            cleanedLines[i + 1].trim().isNotEmpty &&
            !isChordLine(cleanedLines[i + 1]) &&
            !_containsChordPro(cleanedLines[i + 1]) &&
            !_sectionHeaderRegex.hasMatch(cleanedLines[i + 1])) {
          result.add(ChordLyricLine(
            chordsLine: transposedChords,
            lyricsLine: cleanedLines[i + 1],
          ));
          i += 2;
        } else {
          result.add(ChordLyricLine(
            chordsLine: transposedChords,
            lyricsLine: '',
          ));
          i++;
        }
        continue;
      }

      result.add(ChordLyricLine(chordsLine: '', lyricsLine: line));
      i++;
    }

    return ParsedChordSheet(
      capoFret: capoFret,
      lines: result,
      removedHeaderLines: removedHeader,
      removedFooterLines: removedFooter,
      removedClutterLines: removedClutter,
      rawText: rawText,
    );
  }

  /// Convenience wrapper returning only parsed lines.
  static List<ChordLyricLine> parse(
    String rawText, {
    int transposeSemitones = 0,
  }) =>
      parseSheet(rawText, transposeSemitones: transposeSemitones).lines;

  static bool _containsChordPro(String line) {
    final matches = _chordProInlineRegex.allMatches(line);
    for (final m in matches) {
      final token = (m.group(1) ?? '').trim();
      if (_chordTokenRegex.hasMatch(token)) return true;
    }
    return false;
  }

  static ChordLyricLine _parseChordProLine(String line, int semitones) {
    final lyricBuf = StringBuffer();
    final chordBuf = StringBuffer();
    var cursor = 0;

    for (final match in _chordProInlineRegex.allMatches(line)) {
      final textBefore = line.substring(cursor, match.start);
      lyricBuf.write(textBefore);

      final rawToken = (match.group(1) ?? '').trim();
      if (_chordTokenRegex.hasMatch(rawToken)) {
        final transposed = transposeChord(rawToken, semitones);
        final targetCol = lyricBuf.length;

        while (chordBuf.length < targetCol) {
          chordBuf.write(' ');
        }
        if (chordBuf.length > targetCol && chordBuf.isNotEmpty) {
          chordBuf.write(' ');
        }
        chordBuf.write(transposed);
      }

      cursor = match.end;
    }

    if (cursor < line.length) {
      lyricBuf.write(line.substring(cursor));
    }

    return ChordLyricLine(
      chordsLine: chordBuf.toString(),
      lyricsLine: lyricBuf.toString(),
    );
  }

  static bool isChordLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return false;
    final tokens = trimmed
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty && t != '|' && t != '-' && t != '/')
        .toList();
    if (tokens.isEmpty) return false;

    var validCount = 0;
    for (final t in tokens) {
      if (_chordTokenRegex.hasMatch(t)) validCount++;
    }
    return validCount > 0 && validCount / tokens.length >= 0.6;
  }

  static String transposeChordLine(String line, int semitones) {
    if (semitones == 0) return line;
    final normalized = ((semitones % 12) + 12) % 12;
    if (normalized == 0) return line;

    final out = StringBuffer();
    final tokenRegex = RegExp(r'\S+');
    var lastEnd = 0;

    for (final m in tokenRegex.allMatches(line)) {
      final spaces = line.substring(lastEnd, m.start);
      out.write(spaces);
      final token = m.group(0)!;
      if (_chordTokenRegex.hasMatch(token)) {
        out.write(transposeChord(token, normalized));
      } else {
        out.write(token);
      }
      lastEnd = m.end;
    }
    if (lastEnd < line.length) {
      out.write(line.substring(lastEnd));
    }
    return out.toString();
  }

  static String transposeChord(String chord, int semitones) {
    final match = _chordTokenRegex.firstMatch(chord.trim());
    if (match == null) return chord;

    final root = match.group(1)!;
    final quality = match.group(2) ?? '';
    final extension = match.group(3) ?? '';
    final bass = match.group(4);

    final newRoot = _shiftNote(root, semitones);
    final newBass = bass != null ? '/${_shiftNote(bass, semitones)}' : '';
    return '$newRoot$quality$extension$newBass';
  }

  static String _shiftNote(String note, int semitones) {
    final base = _noteToSemitone[note];
    if (base == null) return note;
    final shifted = ((base + semitones) % 12 + 12) % 12;
    return _chromaticSharp[shifted];
  }
}
