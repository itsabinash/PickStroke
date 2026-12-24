import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/api_config.dart';
import '../models/metronome_models.dart';
import '../models/song_models.dart';
import '../models/strum_pattern.dart';
import '../providers/metronome_provider.dart';
import '../services/chord_chart_parser.dart';
import '../theme/fretpulse_theme.dart';
import '../widgets/beat_one_flash_overlay.dart';
import '../widgets/strum_guide_card.dart';

class ChordPracticeScreen extends StatefulWidget {
  final String title;
  final String artist;
  final int? targetBpm;
  final int? originalBpm;
  final int? halfTimeBpm;
  final TimeSignature timeSignature;
  final String? songKey;
  final StrumPattern pattern;
  final String initialChordChart;
  final int initialTranspose;
  final BpmSource? bpmSource;
  final String? sourceTrackId;

  const ChordPracticeScreen({
    super.key,
    required this.title,
    required this.artist,
    this.targetBpm,
    this.originalBpm,
    this.halfTimeBpm,
    required this.timeSignature,
    this.songKey,
    required this.pattern,
    required this.initialChordChart,
    this.initialTranspose = 0,
    this.bpmSource,
    this.sourceTrackId,
  });

  @override
  State<ChordPracticeScreen> createState() => _ChordPracticeScreenState();
}

class _ChordPracticeScreenState extends State<ChordPracticeScreen> {
  final ScrollController _scrollController = ScrollController();
  late final MetronomeProvider _metro;
  Timer? _autoScrollTimer;
  DateTime? _userScrollPauseUntil;
  bool _didStopOnExit = false;

  late String _chordChart;
  late String _rawOriginalPaste;
  late int _transpose;
  late int? _songBpm;
  late final int? _originalSongBpm;
  bool _playConcertPitch = false;
  double _fontSize = 15.0;
  bool _autoScrollEnabled = true;
  double _scrollMultiplier = 1.0;

  @override
  void initState() {
    super.initState();
    _metro = context.read<MetronomeProvider>();
    _chordChart = widget.initialChordChart;
    _rawOriginalPaste = widget.initialChordChart;
    _transpose = widget.initialTranspose;
    _songBpm = widget.targetBpm;
    final rawOrig = widget.originalBpm ?? widget.targetBpm;
    _originalSongBpm = rawOrig?.clamp(30, 300);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _metro.setActiveSongSession(
            ActiveSongSession(
              title: widget.title,
              artist: widget.artist,
              targetBpm: _songBpm,
              originalBpm: _originalSongBpm,
              halfTimeBpm: widget.halfTimeBpm,
              beatsPerMeasure: widget.timeSignature.beats,
              beatUnit: widget.timeSignature.unit,
              songKey: widget.songKey,
              strummingPatternId: widget.pattern.id,
              chordChartText: _chordChart,
              transposeOffset: _transpose,
              bpmSource: widget.bpmSource,
              sourceTrackId: widget.sourceTrackId,
            ),
            switchToSongPracticeMode: true,
          );
    });

    _autoScrollTimer = Timer.periodic(
      const Duration(milliseconds: 33),
      _onAutoScrollTick,
    );
  }

  void _stopPlaybackOnExit() {
    if (_didStopOnExit) return;
    _didStopOnExit = true;
    _autoScrollTimer?.cancel();
    unawaited(_metro.stop());
  }

  void _onAutoScrollTick(Timer _) {
    if (!mounted || !_autoScrollEnabled || !_scrollController.hasClients) return;
    if (_userScrollPauseUntil != null &&
        DateTime.now().isBefore(_userScrollPauseUntil!)) {
      return;
    }
    final metro = context.read<MetronomeProvider>();
    // Hold Auto-Scroll until 1-bar count-in finishes so lyrics don't drift before Beat 1.
    if (!metro.isPlaying || metro.inCountIn) return;

    final maxScroll = _scrollController.position.maxScrollExtent;
    if (maxScroll <= 0) return;

    final currentOffset = _scrollController.offset;
    if (currentOffset >= maxScroll) return;

    final pxPerSecond = (metro.currentBpm / 100.0) * 28.0 * _scrollMultiplier;
    final nextOffset =
        (currentOffset + pxPerSecond * 0.033).clamp(0.0, maxScroll);
    _scrollController.jumpTo(nextOffset);
  }

  @override
  void dispose() {
    _stopPlaybackOnExit();
    _autoScrollTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _openBpmSheet(MetronomeProvider metro) async {
    double sliderVal = (_songBpm ?? metro.currentBpm).clamp(30, 300).toDouble();
    final taps = <int>[];

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: FretPulseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final currentInt = sliderVal.round();
          final half = SongDetails.computeHalfTimeBpm(currentInt);
          final dbl = SongDetails.computeDoubleTimeBpm(currentInt);

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '$currentInt BPM',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    fontFeatures: [FontFeature.tabularFigures()],
                    color: FretPulseColors.amberGlow,
                  ),
                ),
                Slider(
                  value: sliderVal,
                  min: 30,
                  max: 300,
                  divisions: 270,
                  onChanged: (v) => setSheet(() => sliderVal = v),
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () {
                        final now = DateTime.now().millisecondsSinceEpoch;
                        if (taps.isNotEmpty && now - taps.last > 2000) {
                          taps.clear();
                        }
                        taps.add(now);
                        if (taps.length >= 2) {
                          var sum = 0;
                          for (var i = 1; i < taps.length; i++) {
                            sum += taps[i] - taps[i - 1];
                          }
                          final avg = sum / (taps.length - 1);
                          if (avg > 0) {
                            setSheet(
                              () => sliderVal =
                                  (60000.0 / avg).clamp(30.0, 300.0),
                            );
                          }
                        }
                      },
                      child: const Text('TAP'),
                    ),
                    if (half != null)
                      OutlinedButton(
                        onPressed: () =>
                            setSheet(() => sliderVal = half.toDouble()),
                        child: Text('½× ($half)'),
                      ),
                    if (dbl != null)
                      OutlinedButton(
                        onPressed: () =>
                            setSheet(() => sliderVal = dbl.toDouble()),
                        child: Text('2× ($dbl)'),
                      ),
                    if (_originalSongBpm != null)
                      OutlinedButton(
                        onPressed: currentInt == _originalSongBpm
                            ? null
                            : () => setSheet(
                                  () => sliderVal = _originalSongBpm.toDouble(),
                                ),
                        child: Text('Default ($_originalSongBpm)'),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () {
                    setState(() => _songBpm = currentInt);
                    metro.updateActiveSongSession(
                      targetBpm: currentInt,
                      bpmSource: BpmSource.userCustom,
                    );
                    Navigator.of(ctx).pop();
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: FretPulseColors.amber,
                    foregroundColor: const Color(0xFF1A1100),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: const Text('Apply BPM'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openToolsSheet(MetronomeProvider metro, int capoFret) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FretPulseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Practice Tools',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: FretPulseColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                // Transpose
                Row(
                  children: [
                    const Text(
                      'Transpose',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: FretPulseColors.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () {
                        setState(() => _transpose--);
                        setSheet(() {});
                        metro.updateActiveSongSession(
                          transposeOffset: _transpose,
                        );
                      },
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                    ),
                    Text(
                      _transpose == 0
                          ? '0'
                          : (_transpose > 0 ? '+$_transpose' : '$_transpose'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: FretPulseColors.amber,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        setState(() => _transpose++);
                        setSheet(() {});
                        metro.updateActiveSongSession(
                          transposeOffset: _transpose,
                        );
                      },
                      icon: const Icon(Icons.add_circle_outline_rounded),
                    ),
                  ],
                ),
                if (capoFret > 0) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      _playConcertPitch
                          ? 'No Capo (Concert Pitch +$capoFret)'
                          : 'Play with Capo (Open Shapes)',
                      style: const TextStyle(fontSize: 13),
                    ),
                    subtitle: Text('Detected Capo: Fret $capoFret'),
                    value: _playConcertPitch,
                    activeThumbColor: FretPulseColors.emerald,
                    onChanged: (v) {
                      setState(() => _playConcertPitch = v);
                      setSheet(() {});
                    },
                  ),
                ],
                // Font Size
                Row(
                  children: [
                    const Text(
                      'Font Size',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: FretPulseColors.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    OutlinedButton(
                      onPressed: () {
                        setState(
                          () => _fontSize = (_fontSize - 1.5).clamp(11.0, 26.0),
                        );
                        setSheet(() {});
                      },
                      child: const Text('A-'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () {
                        setState(
                          () => _fontSize = (_fontSize + 1.5).clamp(11.0, 26.0),
                        );
                        setSheet(() {});
                      },
                      child: const Text('A+'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Scroll speed
                Row(
                  children: [
                    const Text(
                      'Scroll Speed',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: FretPulseColors.textSecondary,
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        value: _scrollMultiplier,
                        min: 0.4,
                        max: 3.0,
                        onChanged: (v) {
                          setState(() => _scrollMultiplier = v);
                          setSheet(() {});
                        },
                      ),
                    ),
                    Text(
                      '${_scrollMultiplier.toStringAsFixed(1)}×',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Strum On/Off + Pattern Picker (NO duplicate live pulsing grid inside Tools!)
                Consumer<MetronomeProvider>(
                  builder: (ctx, m, _) {
                    final patterns = m.patternsForCurrentTimeSignature;
                    final currentId = m.selectedStrumPattern?.id;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Strum Visualizer Strip',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                          value: m.strumGuideEnabled,
                          activeThumbColor: FretPulseColors.amber,
                          onChanged: (v) {
                            m.setStrumGuideEnabled(v);
                            setSheet(() {});
                          },
                        ),
                        if (patterns.isNotEmpty)
                          DropdownButtonFormField<String>(
                            initialValue: patterns.any((p) => p.id == currentId)
                                ? currentId
                                : patterns.first.id,
                            isExpanded: true,
                            dropdownColor: FretPulseColors.surfaceElevated,
                            decoration: const InputDecoration(
                              labelText: 'Strumming Pattern',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            items: patterns
                                .map(
                                  (p) => DropdownMenuItem(
                                    value: p.id,
                                    child: Text(
                                      StrumPattern.nameById(p.id) ?? p.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (id) {
                              if (id != null) {
                                m.selectStrumPattern(id);
                                m.setStrumGuideEnabled(true);
                                setSheet(() {});
                              }
                            },
                          ),
                        const SizedBox(height: 10),
                        const Divider(color: FretPulseColors.border, height: 1),
                        const SizedBox(height: 6),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text(
                            '1-Bar Count-In on Start',
                            style: TextStyle(fontSize: 13),
                          ),
                          value: m.countInOnStart,
                          activeThumbColor: FretPulseColors.amber,
                          onChanged: m.setCountInOnStart,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text(
                            'Beat-1 Screen Flash',
                            style: TextStyle(fontSize: 13),
                          ),
                          value: m.beatOneFlashEnabled,
                          activeThumbColor: FretPulseColors.amber,
                          onChanged: m.setBeatOneFlashEnabled,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _editChordChart();
                        },
                        icon: const Icon(Icons.edit_note_rounded),
                        label: const Text('Edit Chords'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _savePreset(metro);
                        },
                        icon: const Icon(Icons.bookmark_add_rounded),
                        label: const Text('Save Preset'),
                        style: FilledButton.styleFrom(
                          backgroundColor: FretPulseColors.emerald,
                          foregroundColor: const Color(0xFF002411),
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.bpmSource == BpmSource.getSongBpm) ...[
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () => launchUrl(
                      Uri.parse(ApiConfig.getSongBpmAttributionUrl),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: const Text(
                      'Tempo & Key data by GetSongBPM.com',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: FretPulseColors.amber,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editChordChart() async {
    final controller = TextEditingController(text: _chordChart);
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
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                maxLines: 10,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  color: FretPulseColors.textPrimary,
                ),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: FretPulseColors.background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (controller.text != _rawOriginalPaste &&
                      _rawOriginalPaste.isNotEmpty)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          controller.text = _rawOriginalPaste;
                        },
                        icon: const Icon(Icons.restore_rounded, size: 16),
                        label: const Text('Restore Original'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: FretPulseColors.emerald,
                          side: const BorderSide(color: FretPulseColors.emerald),
                          minimumSize: const Size.fromHeight(48),
                        ),
                      ),
                    ),
                  if (controller.text != _rawOriginalPaste &&
                      _rawOriginalPaste.isNotEmpty)
                    const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => Navigator.of(ctx).pop(controller.text),
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('Update Sheet'),
                      style: FilledButton.styleFrom(
                        backgroundColor: FretPulseColors.amber,
                        foregroundColor: const Color(0xFF1A1100),
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
    controller.dispose();
    if (updated != null && mounted) {
      setState(() {
        _chordChart = updated;
        if (_rawOriginalPaste.isEmpty) _rawOriginalPaste = updated;
      });
      context.read<MetronomeProvider>().updateActiveSongSession(
            chordChartText: updated,
          );
    }
  }

  Future<void> _savePreset(MetronomeProvider metro) async {
    final activePattern = metro.selectedStrumPattern ?? widget.pattern;
    await metro.saveCompleteSongPreset(
      title: widget.title,
      artist: widget.artist,
      targetBpm: _songBpm ?? metro.currentBpm,
      halfTimeBpm: widget.halfTimeBpm,
      timeSignature: widget.timeSignature,
      strummingPatternId: activePattern.id,
      strummingPatternName:
          StrumPattern.nameById(activePattern.id) ?? activePattern.name,
      songKey: widget.songKey,
      chordChartText: _chordChart,
      transposeOffset: _transpose,
      bpmSource: _songBpm != null
          ? (widget.bpmSource ?? BpmSource.userCustom)
          : BpmSource.userCustom,
      sourceTrackId: widget.sourceTrackId,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Saved "${widget.title}" complete song preset!'),
        backgroundColor: FretPulseColors.emeraldDim,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final metro = context.watch<MetronomeProvider>();
    final capoFret = ChordChartParser.detectCapoFret(_chordChart);
    final effectiveTranspose = _transpose + (_playConcertPitch ? capoFret : 0);
    final parsedSheet = ChordChartParser.parseSheet(
      _chordChart,
      transposeSemitones: effectiveTranspose,
    );
    final parsedLines = parsedSheet.lines;

    final keyCapoLabel = capoFret > 0
        ? (_playConcertPitch ? 'Capo Off' : 'Capo $capoFret')
        : (_transpose == 0
            ? (widget.songKey ?? 'Key')
            : '${_transpose > 0 ? '+' : ''}$_transpose');

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _stopPlaybackOnExit();
        }
      },
      child: Scaffold(
      backgroundColor: FretPulseColors.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              overflow: TextOverflow.ellipsis,
            ),
            if (widget.artist.isNotEmpty)
              Text(
                widget.artist,
                style: const TextStyle(
                  fontSize: 11,
                  color: FretPulseColors.textSecondary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () => _openToolsSheet(metro, capoFret),
            icon: const Icon(Icons.more_vert_rounded),
            tooltip: 'Practice Tools',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
          // Single uncrowded Sticky Control Bar + slim fixed-size beat pulse dots
          Container(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            decoration: const BoxDecoration(
              color: FretPulseColors.surface,
              border: Border(bottom: BorderSide(color: FretPulseColors.border)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    SizedBox(
                      height: 44,
                      child: FilledButton(
                        onPressed: metro.togglePlay,
                        style: FilledButton.styleFrom(
                          backgroundColor: metro.isPlaying
                              ? FretPulseColors.amber
                              : FretPulseColors.emerald,
                          foregroundColor: const Color(0xFF121417),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Icon(
                          metro.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          size: 22,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _openBpmSheet(metro),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.symmetric(horizontal: 9),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: FretPulseColors.background,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _songBpm == null
                                ? FretPulseColors.sharpRed
                                : FretPulseColors.border,
                          ),
                        ),
                        child: Text(
                          _songBpm != null ? '$_songBpm BPM' : 'Set BPM',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: _songBpm != null
                                ? FretPulseColors.amberGlow
                                : FretPulseColors.sharpRed,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(
                        () => _autoScrollEnabled = !_autoScrollEnabled,
                      ),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _autoScrollEnabled
                              ? FretPulseColors.emeraldDim
                              : FretPulseColors.background,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _autoScrollEnabled
                                ? FretPulseColors.emerald
                                : FretPulseColors.border,
                          ),
                        ),
                        child: Text(
                          _autoScrollEnabled ? 'Scroll' : 'Manual',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: _autoScrollEnabled
                                ? FretPulseColors.emerald
                                : FretPulseColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: metro.strumGuideEnabled
                          ? 'Hide strum pattern'
                          : 'Show strum pattern',
                      child: Semantics(
                        button: true,
                        toggled: metro.strumGuideEnabled,
                        label: metro.strumGuideEnabled
                            ? 'Hide strum pattern'
                            : 'Show strum pattern',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => metro.setStrumGuideEnabled(
                            !metro.strumGuideEnabled,
                          ),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 44),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: metro.strumGuideEnabled
                                  ? FretPulseColors.amberDim
                                  : FretPulseColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: metro.strumGuideEnabled
                                    ? FretPulseColors.amber
                                    : FretPulseColors.border,
                              ),
                            ),
                            child: Icon(
                              metro.strumGuideEnabled
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                              size: 18,
                              color: metro.strumGuideEnabled
                                  ? FretPulseColors.amber
                                  : FretPulseColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => _openToolsSheet(metro, capoFret),
                        child: Container(
                          constraints: const BoxConstraints(
                            minHeight: 44,
                            minWidth: 48,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: FretPulseColors.surfaceElevated,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: FretPulseColors.border),
                          ),
                          child: Text(
                            keyCapoLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: FretPulseColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                // Minimal fixed-size visual beat pulse dots (zero layout shift)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(metro.beatAccents.length, (i) {
                    final active = metro.isPlaying && metro.currentBeat == i;
                    final isDownbeat = i == 0;
                    final c = isDownbeat
                        ? FretPulseColors.amber
                        : FretPulseColors.emerald;
                    return Container(
                      width: 10,
                      height: 10,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: active ? c : FretPulseColors.border,
                        boxShadow: active
                            ? [
                                BoxShadow(
                                  color: c.withValues(alpha: 0.7),
                                  blurRadius: 8,
                                ),
                              ]
                            : null,
                      ),
                    );
                  }),
                ),
                // Pinned Compact Strumming Visualizer Strip (single source of truth!)
                if (metro.strumGuideEnabled) ...[
                  const SizedBox(height: 6),
                  const StrumGuideCard(compact: true),
                ],
                if (parsedSheet.totalRemovedLines > 0) ...[
                  const SizedBox(height: 4),
                  InkWell(
                    onTap: _editChordChart,
                    child: Text(
                      'Cleaned ${parsedSheet.totalRemovedLines} clutter lines · Edit / View raw',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: FretPulseColors.textMuted,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // 80%+ Viewport Chord & Lyric Teleprompter (yields politely to finger drag)
          Expanded(
            child: parsedLines.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.queue_music_rounded,
                            size: 46,
                            color: FretPulseColors.textMuted,
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'No chord sheet pasted yet',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: FretPulseColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: _editChordChart,
                            icon: const Icon(Icons.paste_rounded),
                            label: const Text('Paste Chord Sheet'),
                            style: FilledButton.styleFrom(
                              backgroundColor: FretPulseColors.amber,
                              foregroundColor: const Color(0xFF1A1100),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : NotificationListener<ScrollStartNotification>(
                    onNotification: (notification) {
                      // Manual user drag politely yields auto-scroll for 2.5s.
                      if (notification.dragDetails != null) {
                        _userScrollPauseUntil = DateTime.now()
                            .add(const Duration(milliseconds: 2500));
                      }
                      return false;
                    },
                    child: SingleChildScrollView(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: parsedLines.map((line) {
                            if (line.isEmpty) {
                              return const SizedBox(height: 14);
                            }
                            if (line.isSectionHeader) {
                              return Padding(
                                padding:
                                    const EdgeInsets.only(top: 10, bottom: 4),
                                child: Text(
                                  line.lyricsLine.toUpperCase(),
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: _fontSize - 1,
                                    fontWeight: FontWeight.w900,
                                    color: FretPulseColors.emerald,
                                  ),
                                ),
                              );
                            }
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 7),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (line.hasChords)
                                    Text(
                                      line.chordsLine,
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: _fontSize,
                                        fontWeight: FontWeight.w800,
                                        color: const Color(0xFFFFB300),
                                        height: 1.15,
                                      ),
                                    ),
                                  if (line.lyricsLine.isNotEmpty)
                                    Text(
                                      line.lyricsLine,
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: _fontSize,
                                        color: FretPulseColors.textPrimary,
                                        height: 1.35,
                                      ),
                                    ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
          const BeatOneFlashOverlay(),
        ],
      ),
      ),
    );
  }
}
