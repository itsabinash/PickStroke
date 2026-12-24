import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/daily_routine.dart';
import '../models/etude_models.dart';
import '../models/scale_definition.dart';
import '../services/daily_routine_builder.dart';
import '../services/etude_engine.dart';
import '../services/etude_generator.dart';
import '../theme/fretpulse_theme.dart';
import 'daily_session_sheets.dart';

class ScalesHubLaunchConfig {
  final Etude etude;
  final DailyRoutinePlan? routinePlan;
  final int? initialRoutineBlockIndex;
  final int? initialRoutineBlockElapsedSec;
  final int speedPercent;
  final bool autoRamp;
  final bool showNoteNames;

  const ScalesHubLaunchConfig({
    required this.etude,
    this.routinePlan,
    this.initialRoutineBlockIndex,
    this.initialRoutineBlockElapsedSec,
    required this.speedPercent,
    required this.autoRamp,
    required this.showNoteNames,
  });
}

/// Portrait hub inside Tab 1 (`Practice` -> `Scales` sub-tab).
/// Houses the 17-scale / 10-Thaat picker, 12-key row, L1/L2/L3 selector,
/// 15/20/22/24 fret ceiling, 10/20/30-min Daily Routine strip, and Finger Key.
class ScalesHubView extends StatefulWidget {
  final ValueChanged<ScalesHubLaunchConfig> onStartOdyssey;

  const ScalesHubView({
    super.key,
    required this.onStartOdyssey,
  });

  @override
  State<ScalesHubView> createState() => _ScalesHubViewState();
}

class _ScalesHubViewState extends State<ScalesHubView> {
  static const String _kShowNoteNames = 'etude_showNoteNames';
  static const String _kSpeedPercent = 'etude_speedPercent';
  static const String _kAutoRamp = 'etude_autoRampEnabled';
  static const String _kMaxFret = 'etude_guitarMaxFret';

  int _rootPitchClass = 0; // C
  String _scaleId = 'major_bilawal';
  int _level = 3; // Default flagship L3 Odyssey
  int _maxFret = 20;
  ScaleLabelMode _labelMode = ScaleLabelMode.both;
  bool _showNoteNames = true;
  bool _autoRamp = false;
  int _speedPercent = 25;
  Etude? _curatedCMajorOdyssey;
  ActiveDailySessionSnapshot? _savedSession;
  bool _hideResumeBanner = false;
  List<DailySessionHistoryEntry> _sessionHistory = const [];

  ScaleDefinition get _selectedScale => ScaleDefinition.byId(_scaleId);
  RootKey get _selectedKey => RootKey.byPitchClass(_rootPitchClass);

  @override
  void initState() {
    super.initState();
    _loadPrefs();
    _loadCuratedOdyssey();
    _loadSessionData();
  }

  Future<void> _loadSessionData() async {
    final history = await DailyRoutineBuilder.loadHistory();
    final active = await DailyRoutineBuilder.loadActiveSession(
      curatedCMajorOdyssey: _curatedCMajorOdyssey,
    );
    if (!mounted) return;
    setState(() {
      _sessionHistory = history;
      _savedSession = active;
    });
  }

  Future<void> _loadCuratedOdyssey() async {
    try {
      final raw =
          await rootBundle.loadString('assets/data/etudes/c_major_odyssey.json');
      final etude = Etude.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      if (mounted) {
        setState(() => _curatedCMajorOdyssey = etude);
      }
    } catch (_) {}
  }

  Future<void> _loadPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final names = prefs.getBool(_kShowNoteNames);
      final ramp = prefs.getBool(_kAutoRamp);
      final pct = prefs.getInt(_kSpeedPercent);
      final maxF = prefs.getInt(_kMaxFret);
      if (!mounted) return;
      setState(() {
        if (names != null) _showNoteNames = names;
        if (ramp != null) _autoRamp = ramp;
        if (pct != null) _speedPercent = pct.clamp(10, 125);
        if (maxF != null && EtudeGenerator.supportedMaxFrets.contains(maxF)) {
          _maxFret = maxF;
        }
      });
    } catch (_) {}
  }

  Future<void> _saveBool(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {}
  }

  Future<void> _saveInt(String key, int value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(key, value);
    } catch (_) {}
  }

  Etude _buildCurrentEtude() {
    return EtudeGenerator.generate(
      rootPitchClass: _rootPitchClass,
      scale: _selectedScale,
      level: _level,
      maxFret: _maxFret,
      curatedCMajorOdyssey: _curatedCMajorOdyssey,
    );
  }

  void _launchSingle() {
    final etude = _buildCurrentEtude();
    widget.onStartOdyssey(
      ScalesHubLaunchConfig(
        etude: etude,
        speedPercent: _speedPercent,
        autoRamp: _autoRamp,
        showNoteNames: _showNoteNames,
      ),
    );
  }

  Future<void> _openRoutinePreview(DailyRoutineDuration duration) async {
    final selectedPlan = await showDailySessionPreviewSheet(
      context,
      duration: duration,
      initialRootPitchClass: _rootPitchClass,
      initialScale: _selectedScale,
      initialTier: _level,
      maxFret: _maxFret,
      history: _sessionHistory,
      curatedCMajorOdyssey: _curatedCMajorOdyssey,
    );
    if (selectedPlan == null || !mounted) return;
    final firstWork = selectedPlan.blocks.firstWhere(
      (b) => !b.isBreak && b.etude != null,
      orElse: () => selectedPlan.blocks.first,
    );
    widget.onStartOdyssey(
      ScalesHubLaunchConfig(
        etude: firstWork.etude ?? _buildCurrentEtude(),
        routinePlan: selectedPlan,
        speedPercent: firstWork.startSpeedPercent,
        autoRamp: firstWork.autoRamp,
        showNoteNames: _showNoteNames,
      ),
    );
  }

  void _resumeSavedSession(ActiveDailySessionSnapshot snap) {
    final fallbackWork = snap.plan.blocks.firstWhere(
      (b) => !b.isBreak && b.etude != null,
      orElse: () => snap.plan.blocks.first,
    );
    final cur = snap.currentBlock;
    widget.onStartOdyssey(
      ScalesHubLaunchConfig(
        etude: (cur != null && cur.etude != null)
            ? cur.etude!
            : (fallbackWork.etude ?? _buildCurrentEtude()),
        routinePlan: snap.plan,
        initialRoutineBlockIndex: snap.blockIndex,
        initialRoutineBlockElapsedSec: snap.blockElapsedSeconds,
        speedPercent: snap.speedPercent,
        autoRamp: cur?.autoRamp ?? true,
        showNoteNames: _showNoteNames,
      ),
    );
  }

  Future<void> _openScalePicker() async {
    var query = '';
    var mode = _labelMode;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FretPulseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final q = query.trim().toLowerCase();
          final matches = ScaleDefinition.catalog.where((s) {
            if (q.isEmpty) return true;
            return s.westernName.toLowerCase().contains(q) ||
                (s.thaatName?.toLowerCase().contains(q) ?? false) ||
                (s.thaatDevanagari?.contains(query.trim()) ?? false) ||
                s.mood.toLowerCase().contains(q);
          }).toList();

          return SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(ctx).height * 0.78,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Scales & Hindustani Thaats (17)',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: FretPulseColors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      onChanged: (v) => setSheet(() => query = v),
                      decoration: InputDecoration(
                        hintText: 'Search scale, thaat (मारवा), or mood...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 19),
                        isDense: true,
                        filled: true,
                        fillColor: FretPulseColors.background,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: FretPulseColors.border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<ScaleLabelMode>(
                      segments: ScaleLabelMode.values
                          .map(
                            (m) => ButtonSegment(
                              value: m,
                              label: Text(m.label),
                            ),
                          )
                          .toList(),
                      selected: {mode},
                      onSelectionChanged: (s) {
                        setSheet(() => mode = s.first);
                        setState(() => _labelMode = s.first);
                      },
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView(
                        children: [
                          for (final cat in ScaleCategory.values) ...[
                            if (matches.any((s) => s.category == cat)) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
                                child: Text(
                                  cat.label.toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.7,
                                    color: FretPulseColors.amber,
                                  ),
                                ),
                              ),
                              ...matches
                                  .where((s) => s.category == cat)
                                  .map((s) {
                                final selected = s.id == _scaleId;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Material(
                                    color: selected
                                        ? FretPulseColors.amber
                                            .withValues(alpha: 0.14)
                                        : FretPulseColors.background,
                                    borderRadius: BorderRadius.circular(12),
                                    child: ListTile(
                                      dense: true,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        side: BorderSide(
                                          color: selected
                                              ? FretPulseColors.amber
                                              : FretPulseColors.border,
                                        ),
                                      ),
                                      title: Text(
                                        s.displayName(mode),
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: FretPulseColors.textPrimary,
                                        ),
                                      ),
                                      subtitle: Text(
                                        [
                                          if (s.thaatDevanagari != null &&
                                              mode != ScaleLabelMode.western)
                                            s.thaatDevanagari!,
                                          if (s.sargamFormula != null)
                                            s.sargamFormula!,
                                          s.mood,
                                        ].join(' · '),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: FretPulseColors.textSecondary,
                                        ),
                                      ),
                                      onTap: () {
                                        setState(() => _scaleId = s.id);
                                        Navigator.of(ctx).pop();
                                      },
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scale = _selectedScale;
    final key = _selectedKey;
    final targetBpm = _level == 1 ? 90 : (_level == 2 ? 105 : 120);
    final effectiveBpm =
        EtudeClock.effectiveBpm(targetBpm, _speedPercent).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header + non-interactive Coming Soon pill
        Row(
          children: [
            const Expanded(
              child: Text(
                'Scale & Chord Trainer',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: FretPulseColors.textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: FretPulseColors.surfaceElevated,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: FretPulseColors.border),
              ),
              child: const Text(
                'Chords · Coming Soon',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: FretPulseColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Daily 10 / 20 / 30-min Session Strip (opens Preview Sheet)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: FretPulseColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: FretPulseColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'DAILY SESSION BUILDER',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.7,
                        color: FretPulseColors.emerald,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => showWhyThisStructureModal(context),
                    icon: const Icon(
                      Icons.help_outline_rounded,
                      size: 16,
                      color: FretPulseColors.textSecondary,
                    ),
                    tooltip: 'Why This Structure Works',
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                ],
              ),
              if (_savedSession != null && !_hideResumeBanner) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: FretPulseColors.amber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: FretPulseColors.amber.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => _resumeSavedSession(_savedSession!),
                          child: Text(
                            'Resume: ${_savedSession!.plan.duration.label}'
                            ' · ${_savedSession!.currentBlock?.label ?? 'Session'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: FretPulseColors.amberGlow,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () =>
                            setState(() => _hideResumeBanner = true),
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: FretPulseColors.textSecondary,
                        ),
                        tooltip: 'Dismiss resume banner',
                        constraints: const BoxConstraints(
                          minWidth: 26,
                          minHeight: 26,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Row(
                children: DailyRoutineDuration.values.map((d) {
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: d == DailyRoutineDuration.min10 ? 0 : 6,
                      ),
                      child: OutlinedButton(
                        onPressed: () => _openRoutinePreview(d),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          side: BorderSide(
                            color: FretPulseColors.emerald.withValues(alpha: 0.5),
                          ),
                          foregroundColor: FretPulseColors.emerald,
                        ),
                        child: Text(
                          d.label,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Compact Multi-Scale Picker Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: FretPulseColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: FretPulseColors.amber.withValues(alpha: 0.45),
              width: 1.2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Horizontal 12-key row
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: RootKey.all.map((rk) {
                    final selected = rk.pitchClass == _rootPitchClass;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(
                          rk.label,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: selected
                                ? const Color(0xFF1A1100)
                                : FretPulseColors.textSecondary,
                          ),
                        ),
                        selected: selected,
                        selectedColor: FretPulseColors.amber,
                        backgroundColor: FretPulseColors.background,
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) =>
                            setState(() => _rootPitchClass = rk.pitchClass),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 8),

              // Tappable Scale / Thaat selector pill
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _openScalePicker,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: FretPulseColors.background,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: FretPulseColors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${key.label} ${scale.displayName(_labelMode)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                color: FretPulseColors.textPrimary,
                              ),
                            ),
                            if (scale.sargamFormula != null)
                              Text(
                                'Sa = ${key.label} · ${scale.sargamFormula!}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: FretPulseColors.amberGlow,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.arrow_drop_down_rounded,
                        color: FretPulseColors.amber,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // 3-way Level selector
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 1, label: Text('L1 · Base')),
                  ButtonSegment(value: 2, label: Text('L2 · Flow')),
                  ButtonSegment(value: 3, label: Text('L3 · Full')),
                ],
                selected: {_level},
                onSelectionChanged: (s) => setState(() => _level = s.first),
              ),
              const SizedBox(height: 8),

              // Guitar neck maxFret chips
              Row(
                children: [
                  const Text(
                    'Frets:',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: FretPulseColors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: EtudeGenerator.supportedMaxFrets.map((f) {
                          final selected = f == _maxFret;
                          return Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: ChoiceChip(
                              label: Text(
                                '$f',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: selected
                                      ? const Color(0xFF1A1100)
                                      : FretPulseColors.textSecondary,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              selected: selected,
                              selectedColor: FretPulseColors.amber,
                              backgroundColor: FretPulseColors.background,
                              showCheckmark: false,
                              visualDensity: VisualDensity.compact,
                              onSelected: (_) {
                                setState(() => _maxFret = f);
                                _saveInt(_kMaxFret, f);
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              Text(
                'Target Tempo: $targetBpm BPM (100%) · '
                '${_level == 1 ? '16 bars' : (_level == 2 ? '24 bars' : '32 bars')}',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: FretPulseColors.amberGlow,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 3),
              const Text(
                'How to practice: Start slow with Metronome off until fingers land cleanly, '
                'then turn Auto-Ramp on to step +5% after each completed round toward 100%.',
                style: TextStyle(
                  fontSize: 11,
                  color: FretPulseColors.textSecondary,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 8),

              // Start Speed-% slider
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Start Speed',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: FretPulseColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '$_speedPercent% · $effectiveBpm BPM',
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: FretPulseColors.amberGlow,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
              Slider(
                value: _speedPercent.toDouble(),
                min: 10,
                max: 125,
                divisions: 23,
                onChanged: (v) {
                  final snapped = ((v / 5).round() * 5).clamp(10, 125);
                  setState(() => _speedPercent = snapped);
                  _saveInt(_kSpeedPercent, snapped);
                },
              ),
              Material(
                color: Colors.transparent,
                child: Column(
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text(
                        'Auto-Ramp (+5% per round to 100%)',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: FretPulseColors.textPrimary,
                        ),
                      ),
                      subtitle: const Text(
                        'Full Cycle: 2 loops · Movement Loop: 8 bars',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: FretPulseColors.textSecondary,
                        ),
                      ),
                      value: _autoRamp,
                      activeThumbColor: FretPulseColors.emerald,
                      onChanged: (v) {
                        setState(() => _autoRamp = v);
                        _saveBool(_kAutoRamp, v);
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text(
                        'Show Note Names',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: FretPulseColors.textPrimary,
                        ),
                      ),
                      subtitle: const Text(
                        'Degree-aware pitch letters (no octave digits)',
                        style: TextStyle(
                          fontSize: 11,
                          color: FretPulseColors.textSecondary,
                        ),
                      ),
                      value: _showNoteNames,
                      activeThumbColor: FretPulseColors.amber,
                      onChanged: (v) {
                        setState(() => _showNoteNames = v);
                        _saveBool(_kShowNoteNames, v);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 50,
                child: FilledButton.icon(
                  onPressed: _launchSingle,
                  icon: const Icon(Icons.screen_rotation_rounded, size: 20),
                  label: const Text(
                    'Start Practice (Landscape)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: FretPulseColors.amber,
                    foregroundColor: const Color(0xFF1A1100),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Front-and-center Finger Color Key & Core Tips
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: FretPulseColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: FretPulseColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'FINGER COLOR KEY',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.7,
                  color: FretPulseColors.amber,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                children: List.generate(5, (f) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 18,
                        height: 18,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: EtudeFingerPalette.fillForFinger(f),
                          shape: BoxShape.circle,
                          border: f == 0
                              ? Border.all(
                                  color: EtudeFingerPalette.openBorder,
                                  width: 1.2,
                                )
                              : null,
                        ),
                        child: Text(
                          EtudeFingerPalette.shortLabel(f),
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF0A0C0F),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        EtudeFingerPalette.nameForFinger(f),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: FretPulseColors.textSecondary,
                        ),
                      ),
                    ],
                  );
                }),
              ),
              const SizedBox(height: 10),
              const Divider(color: FretPulseColors.border, height: 1),
              const SizedBox(height: 8),
              const Text(
                'CORE TIPS',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.7,
                  color: FretPulseColors.emerald,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                '• Thumb behind middle of the neck for smooth shifts.\n'
                '• Watch the amber SHIFT → FRET warning 3–4 beats ahead.\n'
                '• Picking glyphs: ↓ Down · ↑ Up · Amber arrow = Sweep glide.\n'
                '• Techniques: / Slide · h Hammer-on · p Pull-off · ~ Vibrato.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: FretPulseColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
