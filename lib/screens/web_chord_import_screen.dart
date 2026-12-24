import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/metronome_models.dart';
import '../models/strum_pattern.dart';
import '../providers/metronome_provider.dart';
import '../services/chord_chart_parser.dart';
import '../services/song_lookup_service.dart';
import '../theme/fretpulse_theme.dart';
import 'chord_practice_screen.dart';

class WebChordImportScreen extends StatefulWidget {
  final String initialQuery;

  const WebChordImportScreen({
    super.key,
    required this.initialQuery,
  });

  @override
  State<WebChordImportScreen> createState() => _WebChordImportScreenState();
}

class _WebChordImportScreenState extends State<WebChordImportScreen> {
  late final WebViewController _webController;
  bool _isLoadingPage = true;
  bool _canGoBack = false;
  bool _importBarExpanded = true;
  bool _showStepGuide = true;
  int _currentStep = 1; // 1 = Pick site, 2 = Copy chords, 3 = Paste & Save

  late final TextEditingController _titleController;
  late final TextEditingController _artistController;
  final TextEditingController _bpmController = TextEditingController(text: '100');
  TimeSignature _timeSignature = const TimeSignature(4, 4);
  late StrumPattern _selectedPattern;
  String _pastedChords = '';
  int _detectedCapo = 0;
  int _detectedChordLines = 0;
  bool _pastedLooksValid = true;

  final List<int> _tapTimestampsMs = [];

  static const List<TimeSignature> _quickMeters = [
    TimeSignature(4, 4),
    TimeSignature(3, 4),
    TimeSignature(6, 8),
    TimeSignature(7, 8),
  ];

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialQuery.trim());
    _artistController = TextEditingController();
    _selectedPattern = SongLookupService.recommendPattern(
      _timeSignature,
      100,
      isIndianContext: SongLookupService.looksIndianTrack(widget.initialQuery, ''),
    );

    final searchUrl = Uri.parse(
      'https://www.google.com/search?q='
      '${Uri.encodeComponent('${widget.initialQuery.trim()} bpm guitar chords')}',
    );

    _webController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(FretPulseColors.background)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _isLoadingPage = true);
          },
          onPageFinished: (url) async {
            final canBack = await _webController.canGoBack();
            if (!mounted) return;
            final isSearchPage = url.contains('google.com/search');
            setState(() {
              _isLoadingPage = false;
              _canGoBack = canBack;
              if (_pastedChords.isNotEmpty && _pastedLooksValid) {
                _currentStep = 3;
              } else if (!isSearchPage) {
                // User opened a chord website → guide them straight to Step 2 (Copy).
                _currentStep = 2;
              } else {
                _currentStep = 1;
              }
            });
          },
        ),
      )
      ..loadRequest(searchUrl);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    _bpmController.dispose();
    super.dispose();
  }

  int get _parsedBpm =>
      (int.tryParse(_bpmController.text.trim()) ?? 100).clamp(30, 300);

  void _autoSuggestPattern() {
    final isIndian = SongLookupService.looksIndianTrack(
      _titleController.text,
      _artistController.text,
    );
    _selectedPattern = SongLookupService.recommendPattern(
      _timeSignature,
      _parsedBpm,
      isIndianContext: isIndian,
    );
  }

  void _tapTempo() {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (_tapTimestampsMs.isNotEmpty && nowMs - _tapTimestampsMs.last > 2000) {
      _tapTimestampsMs.clear();
    }
    _tapTimestampsMs.add(nowMs);
    if (_tapTimestampsMs.length > 6) {
      _tapTimestampsMs.removeAt(0);
    }
    if (_tapTimestampsMs.length >= 2) {
      var sum = 0;
      for (var i = 1; i < _tapTimestampsMs.length; i++) {
        sum += _tapTimestampsMs[i] - _tapTimestampsMs[i - 1];
      }
      final avg = sum / (_tapTimestampsMs.length - 1);
      if (avg > 0) {
        final bpm = (60000.0 / avg).round().clamp(30, 300);
        setState(() {
          _bpmController.text = '$bpm';
          _autoSuggestPattern();
        });
      }
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData('text/plain');
    final text = data?.text ?? '';
    if (!mounted) return;
    if (text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Nothing copied yet! Long-press the chords on the page → Select All → Copy.',
          ),
        ),
      );
      return;
    }

    final parsed = ChordChartParser.parseSheet(text);
    final chordLineCount = parsed.lines.where((l) => l.hasChords).length;
    final looksValid = chordLineCount > 0;

    setState(() {
      _pastedChords = text;
      _detectedCapo = parsed.capoFret;
      _detectedChordLines = chordLineCount;
      _pastedLooksValid = looksValid;
      _currentStep = looksValid ? 3 : 2;
      _importBarExpanded = true;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          looksValid
              ? 'Found $chordLineCount chord lines'
                  '${parsed.totalRemovedLines > 0 ? ' (cleaned ${parsed.totalRemovedLines} clutter lines)' : ''}'
                  '${parsed.capoFret > 0 ? ' • Capo ${parsed.capoFret}' : ''}. Tap Save & Open!'
              : "Copied text didn't look like chords. Try Select All → Copy on the chord page.",
        ),
        backgroundColor:
            looksValid ? FretPulseColors.emeraldDim : FretPulseColors.amberDim,
      ),
    );
  }

  Future<void> _saveAndOpen() async {
    final title = _titleController.text.trim().isEmpty
        ? 'Imported Song'
        : _titleController.text.trim();
    final artist = _artistController.text.trim().isEmpty
        ? 'Web Import'
        : _artistController.text.trim();
    final bpm = _parsedBpm;

    final metro = context.read<MetronomeProvider>();
    await metro.saveCompleteSongPreset(
      title: title,
      artist: artist,
      targetBpm: bpm,
      timeSignature: _timeSignature,
      strummingPatternId: _selectedPattern.id,
      strummingPatternName: _selectedPattern.name,
      chordChartText: _pastedChords,
      transposeOffset: 0,
      bpmSource: BpmSource.userCustom,
    );
    await metro.setActiveSongSession(
      ActiveSongSession(
        title: title,
        artist: artist,
        targetBpm: bpm,
        beatsPerMeasure: _timeSignature.beats,
        beatUnit: _timeSignature.unit,
        strummingPatternId: _selectedPattern.id,
        chordChartText: _pastedChords,
        transposeOffset: 0,
        bpmSource: BpmSource.userCustom,
      ),
      switchToSongPracticeMode: true,
    );

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ChordPracticeScreen(
          title: title,
          artist: artist,
          targetBpm: bpm,
          timeSignature: _timeSignature,
          pattern: _selectedPattern,
          initialChordChart: _pastedChords,
        ),
      ),
    );
  }

  void _showHowToCopySheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: FretPulseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: FretPulseColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'How to Import Chords (Easy Steps)',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: FretPulseColors.textPrimary,
              ),
            ),
            const SizedBox(height: 14),
            _guideRow('1', 'Open a song page',
                'Tap any guitar chord website from the search results below.'),
            _guideRow('2', 'Select All → Copy (skip fighting ads!)',
                'Tap & hold any word on the song page, tap Select All, then tap Copy.'),
            _guideRow('3', 'Tap "Paste & Clean"',
                'Pickstroke automatically strips site menus, chord legends, tabs & junk — and detects Capo!'),
            _guideRow('4', 'Save & Practice!',
                'Check BPM (or tap the beat with Tap), then tap "Save & Open". Your song stays saved in Practice!'),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: FretPulseColors.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: FretPulseColors.border),
              ),
              child: const Text(
                'Fair-Use Note: To respect songwriters and websites, Pickstroke never scrapes pages automatically — you choose and copy what you need for personal practice.',
                style: TextStyle(
                  fontSize: 11,
                  color: FretPulseColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _guideRow(String num, String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: FretPulseColors.amber,
            child: Text(
              num,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: Color(0xFF1A1100),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: FretPulseColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: FretPulseColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleBackNavigation() async {
    if (await _webController.canGoBack()) {
      await _webController.goBack();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final patterns = SongLookupService.patternsForMeter(_timeSignature);
    final safePattern = patterns.any((p) => p.id == _selectedPattern.id)
        ? _selectedPattern
        : (patterns.isNotEmpty ? patterns.first : StrumPattern.builtInPatterns.first);

    final String stepHint;
    if (_currentStep == 1) {
      stepHint = 'Tap any guitar chord website below to open it';
    } else if (_currentStep == 2) {
      stepHint = 'Long-press the chords → Copy → tap "Paste Chords" below';
    } else {
      stepHint = 'Chords ready! Check BPM if needed, then tap "Save & Open"';
    }

    return Scaffold(
      backgroundColor: FretPulseColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: _handleBackNavigation,
          icon: Icon(
            _canGoBack ? Icons.arrow_back_rounded : Icons.close_rounded,
          ),
          tooltip: _canGoBack ? 'Previous page' : 'Close',
        ),
        title: const Text(
          'Import Chords',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            onPressed: _showHowToCopySheet,
            icon: const Icon(Icons.help_outline_rounded,
                color: FretPulseColors.amber),
            tooltip: 'How to copy chords',
          ),
          IconButton(
            onPressed: () => _webController.reload(),
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Reload page',
          ),
          if (_canGoBack)
            IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded),
              tooltip: 'Close browser',
            ),
        ],
        bottom: _isLoadingPage
            ? const PreferredSize(
                preferredSize: Size.fromHeight(3),
                child: LinearProgressIndicator(
                  color: FretPulseColors.amber,
                  backgroundColor: FretPulseColors.surface,
                ),
              )
            : null,
      ),
      body: Column(
        children: [
          // Guided 3-step helper banner (always easy for non-tech-savvy users)
          if (_showStepGuide)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: BoxDecoration(
                color: _currentStep == 3
                    ? FretPulseColors.emeraldDim
                    : const Color(0xFF1A1E25),
                border: Border(
                  bottom: BorderSide(
                    color: _currentStep == 3
                        ? FretPulseColors.emerald
                        : FretPulseColors.amber.withValues(alpha: 0.45),
                  ),
                ),
              ),
              child: Row(
                children: [
                  _stepPill('1', 'Open', _currentStep == 1, _currentStep > 1),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded,
                      size: 14, color: FretPulseColors.textMuted),
                  const SizedBox(width: 4),
                  _stepPill('2', 'Copy', _currentStep == 2, _currentStep > 2),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded,
                      size: 14, color: FretPulseColors.textMuted),
                  const SizedBox(width: 4),
                  _stepPill('3', 'Paste', _currentStep == 3, false),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      stepHint,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _currentStep == 3
                            ? FretPulseColors.emeraldGlow
                            : FretPulseColors.textPrimary,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() => _showStepGuide = false),
                    icon: const Icon(Icons.close_rounded,
                        size: 16, color: FretPulseColors.textSecondary),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ),

          Expanded(
            child: WebViewWidget(controller: _webController),
          ),

          // Pinned Collapsible Quick Import Bar
          Container(
            decoration: const BoxDecoration(
              color: FretPulseColors.surface,
              border: Border(
                top: BorderSide(color: FretPulseColors.amber, width: 1.5),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    onTap: () =>
                        setState(() => _importBarExpanded = !_importBarExpanded),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _pastedChords.isNotEmpty && _pastedLooksValid
                                ? Icons.check_circle_rounded
                                : Icons.download_done_rounded,
                            color: _pastedChords.isNotEmpty && _pastedLooksValid
                                ? FretPulseColors.emerald
                                : FretPulseColors.amber,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _pastedChords.isNotEmpty && _pastedLooksValid
                                  ? '$_detectedChordLines chord lines'
                                      '${_detectedCapo > 0 ? ' • Capo $_detectedCapo' : ''} ready!'
                                  : 'Quick Import Bar',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color:
                                    _pastedChords.isNotEmpty && _pastedLooksValid
                                        ? FretPulseColors.emerald
                                        : FretPulseColors.textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Icon(
                            _importBarExpanded
                                ? Icons.keyboard_arrow_down_rounded
                                : Icons.keyboard_arrow_up_rounded,
                            color: FretPulseColors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_importBarExpanded)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                      child: Column(
                        children: [
                          if (_pastedChords.isNotEmpty && !_pastedLooksValid)
                            Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: FretPulseColors.amberDim,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                "Didn't spot chords yet — try selecting the lyrics & chords section and copying again.",
                                style: TextStyle(
                                  fontSize: 11,
                                  color: FretPulseColors.amberGlow,
                                ),
                              ),
                            ),
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: TextField(
                                  controller: _titleController,
                                  onChanged: (_) => setState(_autoSuggestPattern),
                                  style: const TextStyle(fontSize: 13),
                                  decoration: const InputDecoration(
                                    labelText: 'Song Title',
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: _artistController,
                                  onChanged: (_) => setState(_autoSuggestPattern),
                                  style: const TextStyle(fontSize: 13),
                                  decoration: const InputDecoration(
                                    labelText: 'Artist',
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              SizedBox(
                                width: 80,
                                child: TextField(
                                  controller: _bpmController,
                                  keyboardType: TextInputType.number,
                                  onChanged: (_) => setState(_autoSuggestPattern),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                  decoration: const InputDecoration(
                                    labelText: 'BPM',
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              OutlinedButton(
                                onPressed: _tapTempo,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: FretPulseColors.emerald,
                                  side: const BorderSide(
                                    color: FretPulseColors.emerald,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 11,
                                  ),
                                ),
                                child: const Text(
                                  'Tap',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              DropdownButton<TimeSignature>(
                                value: _timeSignature,
                                dropdownColor: FretPulseColors.surfaceElevated,
                                items: _quickMeters
                                    .map(
                                      (m) => DropdownMenuItem(
                                        value: m,
                                        child: Text(
                                          m.label,
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() {
                                      _timeSignature = v;
                                      _autoSuggestPattern();
                                    });
                                  }
                                },
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    isExpanded: true,
                                    value: safePattern.id,
                                    dropdownColor: FretPulseColors.surfaceElevated,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: FretPulseColors.textPrimary,
                                    ),
                                    items: patterns
                                        .map(
                                          (p) => DropdownMenuItem(
                                            value: p.id,
                                            child: Text(
                                              p.name,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (id) {
                                      if (id == null) return;
                                      setState(() {
                                        _selectedPattern = patterns
                                            .firstWhere((p) => p.id == id);
                                      });
                                    },
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _pasteFromClipboard,
                                  icon: const Icon(Icons.paste_rounded, size: 16),
                                  label: Text(
                                    _pastedChords.isEmpty
                                        ? 'Paste & Clean'
                                        : 'Re-Paste & Clean',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: FretPulseColors.amber,
                                    side: const BorderSide(
                                      color: FretPulseColors.amber,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _saveAndOpen,
                                  icon: const Icon(
                                    Icons.rocket_launch_rounded,
                                    size: 16,
                                  ),
                                  label: const Text(
                                    'Save & Open',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _pastedChords.isNotEmpty &&
                                            _pastedLooksValid
                                        ? FretPulseColors.emerald
                                        : FretPulseColors.amber,
                                    foregroundColor: _pastedChords.isNotEmpty &&
                                            _pastedLooksValid
                                        ? const Color(0xFF002411)
                                        : const Color(0xFF1A1100),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepPill(String num, String label, bool isCurrent, bool isDone) {
    final bg = isDone
        ? FretPulseColors.emerald
        : (isCurrent ? FretPulseColors.amber : FretPulseColors.surfaceElevated);
    final fg = (isDone || isCurrent)
        ? const Color(0xFF111316)
        : FretPulseColors.textMuted;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        isDone ? '✓' : '$num.$label',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w900,
          color: fg,
        ),
      ),
    );
  }
}
