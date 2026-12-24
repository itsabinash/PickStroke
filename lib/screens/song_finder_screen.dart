import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/api_config.dart';
import '../models/metronome_models.dart';
import '../models/practice_preset.dart';
import '../models/song_models.dart';
import '../models/strum_pattern.dart';
import '../providers/metronome_provider.dart';
import '../services/song_lookup_service.dart';
import '../theme/fretpulse_theme.dart';
import '../widgets/about_dialog.dart';
import '../widgets/preset_library_view.dart';
import 'chord_practice_screen.dart';
import 'web_chord_import_screen.dart';

class SongFinderScreen extends StatefulWidget {
  const SongFinderScreen({super.key});

  @override
  State<SongFinderScreen> createState() => _SongFinderScreenState();
}

class _SongFinderScreenState extends State<SongFinderScreen> {
  final SongLookupService _lookupService = SongLookupService();
  final TextEditingController _searchController = TextEditingController();

  String _liveQuery = '';
  bool _isSearching = false;
  bool _hasSearchedOnline = false;
  bool _isLoadingDetails = false;
  String? _errorMessage;
  List<SongSearchResult> _onlineResults = const [];

  SongDetails? _selectedSong;
  StrumPattern? _selectedPattern;
  bool _patternIsAutoSuggested = false;
  String _chordChartText = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _searchOnline() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _isSearching = true;
      _hasSearchedOnline = true;
      _errorMessage = null;
    });

    try {
      final localPresets = context.read<MetronomeProvider>().presets;
      final hits = await _lookupService.searchAllTiers(
        query,
        localPresets: localPresets,
      );
      if (!mounted) return;
      setState(() {
        _onlineResults =
            hits.where((h) => h.source != SongSource.preset).toList();
        if (hits.isEmpty) {
          _errorMessage =
              'No matches found online. Try Web Import below.';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Could not reach online sources right now. Try Web Import.';
      });
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  Future<void> _selectOnlineResult(SongSearchResult result) async {
    setState(() {
      _isLoadingDetails = true;
      _errorMessage = null;
    });

    try {
      final details = await _lookupService.getSongDetailsForResult(result);
      if (!mounted) return;
      final matched = SongLookupService.recommendPattern(
        details.timeSignature,
        details.tempo,
        language: details.language,
        isIndianContext: details.isIndianContext,
      );
      setState(() {
        _selectedSong = details;
        _selectedPattern = matched;
        _patternIsAutoSuggested = true;
        _chordChartText = details.chordChartText ?? '';
      });
      await context.read<MetronomeProvider>().setActiveSongSession(
            ActiveSongSession(
              title: details.title,
              artist: details.artist,
              targetBpm: details.tempo, // Nullable when API omits BPM.
              halfTimeBpm: details.halfTimeBpm,
              beatsPerMeasure: details.timeSignature.beats,
              beatUnit: details.timeSignature.unit,
              songKey: details.keyOf,
              strummingPatternId: matched.id,
              chordChartText: details.chordChartText ?? '',
              transposeOffset: details.transposeOffset,
              bpmSource: details.bpmSource,
              sourceTrackId: details.id,
            ),
          );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not load song details. Try Web Import.';
      });
    } finally {
      if (mounted) setState(() => _isLoadingDetails = false);
    }
  }

  void _openPreset(PracticePreset preset) {
    final metro = context.read<MetronomeProvider>();
    metro.applyPreset(preset);
    final matchedPattern = StrumPattern.builtInPatterns.firstWhere(
      (p) => p.id == preset.strummingPatternId,
      orElse: () => StrumPattern.builtInPatterns.first,
    );
    metro.setActiveSongSession(
      ActiveSongSession(
        title: preset.name,
        artist: preset.artist ?? preset.movie ?? '',
        targetBpm: preset.targetBpm,
        halfTimeBpm: preset.halfTimeBpm,
        beatsPerMeasure: preset.timeSignature.beats,
        beatUnit: preset.timeSignature.unit,
        songKey: preset.songKey,
        strummingPatternId: matchedPattern.id,
        chordChartText: preset.chordChartText ?? '',
        transposeOffset: preset.transposeOffset,
        bpmSource: preset.bpmSource,
        sourceTrackId: preset.sourceTrackId,
      ),
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChordPracticeScreen(
          title: preset.name,
          artist: preset.artist ?? preset.movie ?? '',
          targetBpm: preset.targetBpm,
          halfTimeBpm: preset.halfTimeBpm,
          timeSignature: preset.timeSignature,
          songKey: preset.songKey,
          pattern: matchedPattern,
          initialChordChart: preset.chordChartText ?? '',
          initialTranspose: preset.transposeOffset,
          bpmSource: preset.bpmSource,
          sourceTrackId: preset.sourceTrackId,
        ),
      ),
    );
  }

  Future<void> _openWebImport({String? customQuery}) async {
    final q = customQuery?.trim().isNotEmpty == true
        ? customQuery!.trim()
        : (_searchController.text.trim().isNotEmpty
            ? _searchController.text.trim()
            : (_selectedSong?.title ?? ''));
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WebChordImportScreen(initialQuery: q),
      ),
    );
  }

  Future<void> _pasteChordSheet() async {
    final controller = TextEditingController(text: _chordChartText);
    final updated = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FretPulseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + bottomInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Paste / Edit Chord Sheet',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: FretPulseColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Auto-detects Capo, cleans webpage clutter, supports ChordPro & 2-line',
                style: TextStyle(
                  fontSize: 12,
                  color: FretPulseColors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 9,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  color: FretPulseColors.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: 'Capo: 3\nEm        C\nTu tu hai wohi',
                  filled: true,
                  fillColor: FretPulseColors.background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => Navigator.of(ctx).pop(controller.text),
                icon: const Icon(Icons.check_rounded),
                label: const Text('Save Chord Sheet'),
                style: FilledButton.styleFrom(
                  backgroundColor: FretPulseColors.amber,
                  foregroundColor: const Color(0xFF1A1100),
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
            ],
          ),
        );
      },
    );
    controller.dispose();
    if (updated != null && mounted) {
      setState(() => _chordChartText = updated);
    }
  }

  Future<void> _saveCompletePreset() async {
    final song = _selectedSong;
    final pattern = _selectedPattern;
    if (song == null || pattern == null) return;

    await context.read<MetronomeProvider>().saveCompleteSongPreset(
          title: song.title,
          artist: song.artist,
          targetBpm: song.tempo ?? 100,
          halfTimeBpm: song.halfTimeBpm,
          timeSignature: song.timeSignature,
          strummingPatternId: pattern.id,
          strummingPatternName: StrumPattern.nameById(pattern.id) ?? pattern.name,
          songKey: song.keyOf,
          chordChartText: _chordChartText,
          transposeOffset: song.transposeOffset,
          bpmSource:
              song.tempo != null ? song.bpmSource : BpmSource.itunesUnknown,
          sourceTrackId: song.id,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Saved "${song.title}" to My Routines!'),
        backgroundColor: FretPulseColors.emeraldDim,
      ),
    );
  }

  void _openPracticeView() {
    final song = _selectedSong;
    final pattern = _selectedPattern;
    if (song == null || pattern == null) return;

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChordPracticeScreen(
          title: song.title,
          artist: song.artist,
          targetBpm: song.tempo,
          halfTimeBpm: song.halfTimeBpm,
          timeSignature: song.timeSignature,
          songKey: song.keyOf,
          pattern: pattern,
          initialChordChart: _chordChartText,
          initialTranspose: song.transposeOffset,
          bpmSource: song.bpmSource,
          sourceTrackId: song.id,
        ),
      ),
    );
  }

  Color _sourceColor(SongSource source) {
    switch (source) {
      case SongSource.preset:
        return FretPulseColors.emerald;
      case SongSource.deezer:
        return const Color(0xFFAB47BC);
      case SongSource.itunes:
        return FretPulseColors.flatBlue;
      case SongSource.getSongBpm:
        return FretPulseColors.amber;
      case SongSource.manual:
        return FretPulseColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final song = _selectedSong;
    final meterPatterns = song != null
        ? SongLookupService.patternsForMeter(song.timeSignature)
        : const <StrumPattern>[];
    final showGetSongAttribution =
        song?.bpmSource == BpmSource.getSongBpm ||
            _onlineResults.any((r) => r.source == SongSource.getSongBpm);

    return SafeArea(
      child: Column(
        children: [
          // Clean non-truncating Header (title + Info icon only)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Songs & Chords',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      color: FretPulseColors.textPrimary,
                    ),
                    maxLines: 1,
                  ),
                ),
                IconButton(
                  onPressed: () => showFretPulseAboutDialog(context),
                  icon: const Icon(
                    Icons.info_outline_rounded,
                    color: FretPulseColors.textSecondary,
                  ),
                  tooltip: 'About & Legal',
                  constraints:
                      const BoxConstraints(minWidth: 48, minHeight: 48),
                ),
              ],
            ),
          ),

          // Single unified search bar for both local presets and online lookup
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onChanged: (v) => setState(() => _liveQuery = v),
                    onSubmitted: (_) => _searchOnline(),
                    style: const TextStyle(color: FretPulseColors.textPrimary),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: FretPulseColors.textSecondary,
                      ),
                      suffixIcon: _liveQuery.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchController.clear();
                                setState(() {
                                  _liveQuery = '';
                                  _onlineResults = const [];
                                  _hasSearchedOnline = false;
                                  _errorMessage = null;
                                });
                              },
                              icon: const Icon(Icons.close_rounded, size: 18),
                            )
                          : null,
                      hintText: 'Search presets or online songs...',
                      hintStyle:
                          const TextStyle(color: FretPulseColors.textMuted),
                      filled: true,
                      fillColor: FretPulseColors.surface,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide:
                            const BorderSide(color: FretPulseColors.border),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _isSearching ? null : _searchOnline,
                  style: FilledButton.styleFrom(
                    backgroundColor: FretPulseColors.amber,
                    foregroundColor: const Color(0xFF1A1100),
                    minimumSize: const Size(50, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _isSearching
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.travel_explore_rounded),
                ),
              ],
            ),
          ),

          // Obvious lightweight Web Chord Search button below search bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _openWebImport,
                icon: const Icon(Icons.public_rounded, size: 16),
                label: const Text(
                  'Search Web for Chords & Lyrics',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: FretPulseColors.amber,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                ),
              ),
            ),
          ),

          if (_errorMessage != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                _errorMessage!,
                style: const TextStyle(
                  fontSize: 12,
                  color: FretPulseColors.amberGlow,
                ),
              ),
            ),

          if (_isLoadingDetails)
            const Padding(
              padding: EdgeInsets.all(10),
              child: LinearProgressIndicator(color: FretPulseColors.amber),
            ),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              children: [
                if (song != null && _selectedPattern != null) ...[
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: FretPulseColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: FretPulseColors.amber.withValues(alpha: 0.6),
                        width: 1.3,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                song.title,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  color: FretPulseColors.textPrimary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            _sourceBadge(song.source),
                          ],
                        ),
                        Text(
                          song.artist,
                          style: const TextStyle(
                            fontSize: 12,
                            color: FretPulseColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _infoChip(
                              song.tempo != null
                                  ? '${song.tempo} BPM'
                                  : 'BPM unknown — Tap / Set',
                              song.tempo != null
                                  ? FretPulseColors.emerald
                                  : FretPulseColors.sharpRed,
                            ),
                            _infoChip(
                              song.timeSignature.label,
                              FretPulseColors.amber,
                            ),
                            if (song.keyOf != null)
                              _infoChip(
                                'Key: ${song.keyOf}',
                                FretPulseColors.flatBlue,
                              ),
                            if (_patternIsAutoSuggested)
                              _infoChip(
                                'Suggested: ${StrumPattern.nameById(_selectedPattern!.id) ?? _selectedPattern!.name}',
                                FretPulseColors.emerald,
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: meterPatterns.map((p) {
                              final selected = p.id == _selectedPattern?.id;
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text(
                                    StrumPattern.nameById(p.id) ?? p.name,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: selected
                                          ? const Color(0xFF1A1100)
                                          : FretPulseColors.textSecondary,
                                    ),
                                  ),
                                  selected: selected,
                                  selectedColor: FretPulseColors.amber,
                                  backgroundColor:
                                      FretPulseColors.surfaceElevated,
                                  showCheckmark: false,
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (_) => setState(() {
                                    _selectedPattern = p;
                                    _patternIsAutoSuggested = false;
                                  }),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: FilledButton.icon(
                                onPressed: _openPracticeView,
                                icon: const Icon(
                                  Icons.play_circle_rounded,
                                  size: 18,
                                ),
                                label: const Text('Practice'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: FretPulseColors.amber,
                                  foregroundColor: const Color(0xFF1A1100),
                                  minimumSize: const Size.fromHeight(46),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              flex: 2,
                              child: OutlinedButton(
                                onPressed: _chordChartText.trim().isNotEmpty
                                    ? _openPracticeView
                                    : () => _openWebImport(
                                          customQuery:
                                              '${song.title} ${song.artist} chords lyrics',
                                        ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: FretPulseColors.amber,
                                  side: const BorderSide(
                                    color: FretPulseColors.amber,
                                  ),
                                  minimumSize: const Size.fromHeight(44),
                                  padding: const EdgeInsets.symmetric(horizontal: 8),
                                ),
                                child: Text(
                                  _chordChartText.trim().isNotEmpty
                                      ? 'Open Chords'
                                      : 'Find Chords',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              onPressed: _pasteChordSheet,
                              icon: const Icon(
                                Icons.paste_rounded,
                                size: 19,
                                color: FretPulseColors.textSecondary,
                              ),
                              tooltip: 'Paste / Edit Chords',
                              constraints: const BoxConstraints(
                                minWidth: 42,
                                minHeight: 42,
                              ),
                            ),
                            IconButton(
                              onPressed: _saveCompletePreset,
                              icon: const Icon(
                                Icons.bookmark_add_rounded,
                                size: 20,
                                color: FretPulseColors.emerald,
                              ),
                              tooltip: 'Save Song Preset',
                              constraints: const BoxConstraints(
                                minWidth: 42,
                                minHeight: 42,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                if (_onlineResults.any(
                  (r) => r.id != song?.id || r.source != song?.source,
                )) ...[
                  const Text(
                    'ONLINE RESULTS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.7,
                      color: FretPulseColors.amber,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ..._onlineResults
                      .where(
                        (r) => r.id != song?.id || r.source != song?.source,
                      )
                      .map(
                    (r) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: const BorderSide(color: FretPulseColors.border),
                        ),
                        tileColor: FretPulseColors.surface,
                        title: Text(
                          r.title,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: FretPulseColors.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          r.artist,
                          style: const TextStyle(
                            fontSize: 12,
                            color: FretPulseColors.textSecondary,
                          ),
                        ),
                        trailing: _sourceBadge(r.source),
                        onTap: () => _selectOnlineResult(r),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // Shared Preset Library (unified search — showSearchBar: false)
                PresetLibraryView(
                  showSearchBar: false,
                  externalSearchQuery: _liveQuery,
                  shrinkWrap: true,
                  onSelectPreset: _openPreset,
                ),

                if (_hasSearchedOnline && _onlineResults.isEmpty) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _openWebImport,
                    icon: const Icon(Icons.public_rounded),
                    label: const Text("Can't find it? Search Web & Paste"),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: FretPulseColors.amber,
                      side: const BorderSide(color: FretPulseColors.amber),
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                ],
              ],
            ),
          ),

          if (showGetSongAttribution)
            Padding(
              padding: const EdgeInsets.only(bottom: 8, top: 2),
              child: InkWell(
                onTap: () => launchUrl(
                  Uri.parse(ApiConfig.getSongBpmAttributionUrl),
                  mode: LaunchMode.externalApplication,
                ),
                child: const Text(
                  'Tempo & Key data by GetSongBPM.com',
                  style: TextStyle(
                    fontSize: 11,
                    color: FretPulseColors.textMuted,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sourceBadge(SongSource source) {
    final color = _sourceColor(source);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        source.label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  Widget _infoChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
