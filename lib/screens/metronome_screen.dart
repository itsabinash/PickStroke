import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/metronome_models.dart';
import '../models/song_models.dart';
import '../models/strum_pattern.dart';
import '../providers/metronome_provider.dart';
import '../theme/fretpulse_theme.dart';
import '../widgets/about_dialog.dart';
import '../widgets/beat_indicator_row.dart';
import '../widgets/beat_one_flash_overlay.dart';
import '../widgets/preset_sheet.dart';
import '../widgets/scales_hub_view.dart';
import '../widgets/speed_trainer_progress.dart';
import '../widgets/strum_guide_card.dart';
import 'chord_practice_screen.dart';
import 'etude_practice_screen.dart';

class MetronomeScreen extends StatefulWidget {
  const MetronomeScreen({super.key});

  @override
  State<MetronomeScreen> createState() => _MetronomeScreenState();
}

class _MetronomeScreenState extends State<MetronomeScreen> {
  bool _resumeChipDismissed = false;
  bool _showScalesHub = false;
  double _lastNonZeroVolume = 1.0;

  void _toggleMute(MetronomeProvider metro) {
    if (metro.volume > 0.01) {
      _lastNonZeroVolume = metro.volume;
      metro.setVolume(0.0);
    } else {
      metro.setVolume(_lastNonZeroVolume > 0.05 ? _lastNonZeroVolume : 1.0);
    }
  }

  Future<void> _showSettingsSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FretPulseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Consumer<MetronomeProvider>(
        builder: (ctx, m, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Settings & Info',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: FretPulseColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'PRACTICE PREFERENCES',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: FretPulseColors.textMuted,
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      '1-Bar Count-In on Start',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'Play one full bar before Beat 1 on fresh START',
                      style: TextStyle(fontSize: 12, color: FretPulseColors.textSecondary),
                    ),
                    value: m.countInOnStart,
                    activeThumbColor: FretPulseColors.amber,
                    onChanged: m.setCountInOnStart,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Beat-1 Screen Flash',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'Subtle edge glow on Beat 1 (works when muted)',
                      style: TextStyle(fontSize: 12, color: FretPulseColors.textSecondary),
                    ),
                    value: m.beatOneFlashEnabled,
                    activeThumbColor: FretPulseColors.amber,
                    onChanged: m.setBeatOneFlashEnabled,
                  ),
                  const SizedBox(height: 8),
                  const Divider(color: FretPulseColors.border, height: 1),
                  const SizedBox(height: 12),
                  const Text(
                    'SUPPORT & LEGAL',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: FretPulseColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.info_outline_rounded,
                      color: FretPulseColors.amber,
                    ),
                    title: const Text(
                      'About, Privacy Policy & Terms',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'Legal links & GetSongBPM attribution',
                      style: TextStyle(fontSize: 12, color: FretPulseColors.textSecondary),
                    ),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      showFretPulseAboutDialog(context);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showVolumeSheet(
    BuildContext context,
    MetronomeProvider metro,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: FretPulseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Consumer<MetronomeProvider>(
        builder: (ctx, m, _) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Click Volume',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: FretPulseColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton(
                    onPressed: () => _toggleMute(m),
                    icon: Icon(
                      m.volume <= 0.01
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      color: m.volume <= 0.01
                          ? FretPulseColors.sharpRed
                          : FretPulseColors.amber,
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: m.volume,
                      min: 0.0,
                      max: 1.0,
                      onChanged: m.setVolume,
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    child: Text(
                      '${(m.volume * 100).round()}%',
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                        color: FretPulseColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showSaveRoutineDialog(
    BuildContext context,
    MetronomeProvider metro,
  ) async {
    final ctrl = TextEditingController();
    final activePattern =
        metro.strumGuideEnabled ? metro.selectedStrumPattern : null;
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: FretPulseColors.surface,
        title: const Text('Save Routine'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: activePattern != null
                ? 'Name (+ ${StrumPattern.nameById(activePattern.id) ?? activePattern.name})'
                : 'Name (Metronome Only)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            style: FilledButton.styleFrom(
              backgroundColor: FretPulseColors.amber,
              foregroundColor: const Color(0xFF1A1100),
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name != null && name.isNotEmpty) {
      await metro.saveCurrentAsPreset(name);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Saved "$name" to My Routines!'),
            backgroundColor: FretPulseColors.emeraldDim,
          ),
        );
      }
    }
  }

  Future<void> _showExactBpmDialog(
    BuildContext context,
    MetronomeProvider metro,
  ) async {
    final ctrl = TextEditingController(text: '${metro.continuousBpm}');
    final parsed = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: FretPulseColors.surface,
        title: const Text('Set Exact BPM'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
          decoration: const InputDecoration(hintText: '30 – 300', suffixText: 'BPM'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final v = int.tryParse(ctrl.text.trim());
              if (v != null) Navigator.of(ctx).pop(v.clamp(30, 300));
            },
            style: FilledButton.styleFrom(
              backgroundColor: FretPulseColors.amber,
              foregroundColor: const Color(0xFF1A1100),
            ),
            child: const Text('Set'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (parsed != null) {
      metro.setContinuousBpm(parsed);
    }
  }

  Future<void> _showSpeedTrainerSheet(
    BuildContext context,
    MetronomeProvider metro,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FretPulseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Consumer<MetronomeProvider>(
        builder: (ctx, m, _) => _SpeedTrainerConfigSheet(metro: m),
      ),
    );
  }

  void _openResumeSong(BuildContext context, ActiveSongSession session) {
    final pattern = StrumPattern.builtInPatterns.firstWhere(
      (p) => p.id == session.strummingPatternId,
      orElse: () => StrumPattern.builtInPatterns.first,
    );
    // Push directly on the current route so Back returns right to Practice.
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChordPracticeScreen(
          title: session.title,
          artist: session.artist,
          targetBpm: session.targetBpm,
          originalBpm: session.originalBpm ?? session.targetBpm,
          halfTimeBpm: session.halfTimeBpm,
          timeSignature: session.timeSignature,
          songKey: session.songKey,
          pattern: pattern,
          initialChordChart: session.chordChartText,
          initialTranspose: session.transposeOffset,
          bpmSource: session.bpmSource,
          sourceTrackId: session.sourceTrackId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final metro = context.watch<MetronomeProvider>();
    final session = metro.activeSongSession;
    final showResumeChip = session != null && !_resumeChipDismissed;
    final isSpeedTrainer = metro.mode == MetronomeMode.speedTrainer;
    final isMuted = metro.volume <= 0.01;
    final isSongModeActive = metro.mode == MetronomeMode.songPractice;

    final halfBpm = session != null
        ? (session.halfTimeBpm ??
            SongDetails.computeHalfTimeBpm(session.targetBpm))
        : SongDetails.computeHalfTimeBpm(metro.continuousBpm);
    final doubleBpm = session != null
        ? SongDetails.computeDoubleTimeBpm(session.targetBpm)
        : SongDetails.computeDoubleTimeBpm(metro.continuousBpm);

    return Stack(
      children: [
        SafeArea(
          child: Column(
            children: [
          // 360dp-safe Compact Top Bar (4 x 48dp icon targets on right)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 4, 2),
            child: Row(
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Pickstroke',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.4,
                            color: FretPulseColors.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: metro.isPlaying
                                ? FretPulseColors.emerald
                                : (metro.isPaused
                                    ? FretPulseColors.amberGlow
                                    : FretPulseColors.amber),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () => showPresetSheet(context),
                  icon: const Icon(Icons.bookmarks_outlined, size: 22),
                  color: FretPulseColors.amber,
                  tooltip: 'Quick Presets',
                  constraints:
                      const BoxConstraints(minWidth: 48, minHeight: 48),
                ),
                GestureDetector(
                  onLongPress: () => _showVolumeSheet(context, metro),
                  child: IconButton(
                    onPressed: () => _toggleMute(metro),
                    icon: Icon(
                      isMuted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      size: 22,
                    ),
                    color: isMuted
                        ? FretPulseColors.sharpRed
                        : FretPulseColors.textSecondary,
                    tooltip: 'Mute (Long-press for Volume)',
                    constraints:
                        const BoxConstraints(minWidth: 48, minHeight: 48),
                  ),
                ),
                IconButton(
                  onPressed: () => _showSaveRoutineDialog(context, metro),
                  icon: const Icon(Icons.save_outlined, size: 22),
                  color: FretPulseColors.textSecondary,
                  tooltip: 'Save Routine',
                  constraints:
                      const BoxConstraints(minWidth: 48, minHeight: 48),
                ),
                IconButton(
                  onPressed: () => _showSettingsSheet(context),
                  icon: const Icon(Icons.settings_outlined, size: 22),
                  color: FretPulseColors.textSecondary,
                  tooltip: 'Settings & About',
                  constraints:
                      const BoxConstraints(minWidth: 48, minHeight: 48),
                ),
              ],
            ),
          ),

          // Main adaptive body (zero-scroll on standard >= ~780dp phones in 4/4)
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final textScale = MediaQuery.textScalerOf(context).scale(1.0);
                final forceScroll = _showScalesHub ||
                    constraints.maxHeight < 520 ||
                    textScale > 1.2 ||
                    metro.beatAccents.length > 6 ||
                    (metro.strumGuideEnabled &&
                        (metro.selectedStrumPattern?.isSixteenth ?? false));

                final content = Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Column(
                    mainAxisSize:
                        forceScroll ? MainAxisSize.min : MainAxisSize.max,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 3-way Mode Switcher (360dp + 1.3x safe labels)
                      _ModeToggle(
                        selectedIndex:
                            _showScalesHub ? 2 : (isSpeedTrainer ? 1 : 0),
                        onChanged: (idx) {
                          if (idx == 2) {
                            setState(() => _showScalesHub = true);
                          } else {
                            setState(() => _showScalesHub = false);
                            metro.setMode(
                              idx == 1
                                  ? MetronomeMode.speedTrainer
                                  : MetronomeMode.continuous,
                            );
                          }
                        },
                      ),

                      if (_showScalesHub) ...[
                        const SizedBox(height: 12),
                        ScalesHubView(
                          onStartOdyssey: (config) {
                            metro.pause();
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => EtudePracticeScreen(
                                  initialEtude: config.etude,
                                  routinePlan: config.routinePlan,
                                  initialRoutineBlockIndex:
                                      config.initialRoutineBlockIndex,
                                  initialRoutineBlockElapsedSec:
                                      config.initialRoutineBlockElapsedSec,
                                  initialSpeedPercent: config.speedPercent,
                                  initialAutoRamp: config.autoRamp,
                                  initialShowNoteNames: config.showNoteNames,
                                ),
                              ),
                            );
                          },
                        ),
                      ] else ...[
                        // Slim Resume Song chip (session-dismissible only)
                        if (showResumeChip) ...[
                          const SizedBox(height: 8),
                          _ResumeSongChip(
                            session: session,
                            isActiveSongMode: isSongModeActive,
                            onTap: () => _openResumeSong(context, session),
                            onDismiss: () =>
                                setState(() => _resumeChipDismissed = true),
                          ),
                        ],

                        const SizedBox(height: 10),

                      // Visual Beat & Strumming Stage
                      Container(
                        padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
                        decoration: BoxDecoration(
                          color: FretPulseColors.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: metro.isPlaying
                                ? FretPulseColors.amber.withValues(alpha: 0.5)
                                : FretPulseColors.border,
                            width: 1.3,
                          ),
                        ),
                        child: Column(
                          children: [
                            BeatIndicatorRow(
                              accents: metro.beatAccents,
                              currentBeat: metro.currentBeat,
                              isPlaying: metro.isPlaying,
                              onToggleBeat: metro.toggleBeatAccent,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              metro.inCountIn
                                  ? 'COUNT-IN BAR — ${metro.currentBpm} BPM'
                                  : (metro.isWaitingForBarEnd
                                      ? 'Finishing bar → ${metro.nextBpm} BPM'
                                      : (metro.isPaused
                                          ? 'PAUSED'
                                          : 'Tap beats: Accent • Normal • Mute')),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: metro.inCountIn ||
                                        metro.isWaitingForBarEnd ||
                                        metro.isPaused
                                    ? FontWeight.w800
                                    : FontWeight.w400,
                                color: metro.inCountIn
                                    ? FretPulseColors.emerald
                                    : (metro.isWaitingForBarEnd || metro.isPaused
                                        ? FretPulseColors.amberGlow
                                        : FretPulseColors.textMuted),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 8),
                            const StrumGuideCard(compact: true),
                          ],
                        ),
                      ),

                      if (!forceScroll) const Spacer(),
                      if (forceScroll) const SizedBox(height: 12),

                      // Tempo & Control Deck
                      if (!isSpeedTrainer)
                        _ContinuousDeck(
                          metro: metro,
                          halfBpm: halfBpm,
                          doubleBpm: doubleBpm,
                          songTargetBpm: session?.targetBpm,
                          onTapBpm: () => _showExactBpmDialog(context, metro),
                        )
                      else
                        _SpeedTrainerDeck(
                          metro: metro,
                          onEdit: () => _showSpeedTrainerSheet(context, metro),
                        ),

                      if (!forceScroll) const Spacer(),
                      ],
                    ],
                  ),
                );

                return SingleChildScrollView(
                  physics: forceScroll
                      ? const ClampingScrollPhysics()
                      : const ClampingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: forceScroll ? 0 : constraints.maxHeight,
                    ),
                    child: forceScroll
                        ? content
                        : IntrinsicHeight(child: content),
                  ),
                );
              },
            ),
          ),

          // Anchored Bottom Action Bar (hidden on Scales hub sub-tab)
          if (!_showScalesHub)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: !metro.isSessionActive
                ? SizedBox(
                    width: double.infinity,
                    height: 58,
                    child: FilledButton.icon(
                      onPressed: metro.start,
                      icon: const Icon(Icons.play_arrow_rounded, size: 30),
                      label: const Text(
                        'START',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: FretPulseColors.amber,
                        foregroundColor: const Color(0xFF1A1100),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  )
                : Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: SizedBox(
                          height: 58,
                          child: FilledButton.icon(
                            onPressed: metro.togglePlay,
                            icon: Icon(
                              metro.isPaused
                                  ? Icons.play_arrow_rounded
                                  : Icons.pause_rounded,
                              size: 28,
                            ),
                            label: Text(
                              metro.isPaused ? 'RESUME' : 'PAUSE',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.0,
                              ),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: metro.isPaused
                                  ? FretPulseColors.emerald
                                  : FretPulseColors.amber,
                              foregroundColor: metro.isPaused
                                  ? const Color(0xFF002411)
                                  : const Color(0xFF1A1100),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: SizedBox(
                          height: 58,
                          child: FilledButton.icon(
                            onPressed: metro.stop,
                            icon: const Icon(Icons.stop_rounded, size: 26),
                            label: const Text(
                              'STOP',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.0,
                              ),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: FretPulseColors.sharpRed,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
        ),
        const BeatOneFlashOverlay(),
      ],
    );
  }
}

class _ModeToggle extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  const _ModeToggle({required this.selectedIndex, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: FretPulseColors.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: FretPulseColors.border),
      ),
      child: Row(
        children: [
          _seg('Continuous', selectedIndex == 0, () => onChanged(0)),
          _seg('Speed', selectedIndex == 1, () => onChanged(1)),
          _seg('Scales', selectedIndex == 2, () => onChanged(2)),
        ],
      ),
    );
  }

  Widget _seg(String label, bool selected, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? FretPulseColors.amber : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: selected
                  ? const Color(0xFF1A1100)
                  : FretPulseColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ResumeSongChip extends StatelessWidget {
  final ActiveSongSession session;
  final bool isActiveSongMode;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  const _ResumeSongChip({
    required this.session,
    required this.isActiveSongMode,
    required this.onTap,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final bpmLabel =
        session.targetBpm != null ? '${session.targetBpm} BPM' : 'BPM unset';

    return Container(
      decoration: BoxDecoration(
        color: isActiveSongMode
            ? FretPulseColors.emeraldDim
            : FretPulseColors.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isActiveSongMode
              ? FretPulseColors.emerald
              : FretPulseColors.amber.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                child: Row(
                  children: [
                    Icon(
                      isActiveSongMode
                          ? Icons.play_circle_fill_rounded
                          : Icons.lyrics_outlined,
                      size: 18,
                      color: isActiveSongMode
                          ? FretPulseColors.emerald
                          : FretPulseColors.amber,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${isActiveSongMode ? 'Playing' : 'Resume'}: ${session.title}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: FretPulseColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      bpmLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: session.targetBpm != null
                            ? FretPulseColors.emerald
                            : FretPulseColors.sharpRed,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: const Icon(Icons.close_rounded, size: 16),
            color: FretPulseColors.textSecondary,
            tooltip: 'Hide for this session',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          ),
        ],
      ),
    );
  }
}

class _ContinuousDeck extends StatelessWidget {
  final MetronomeProvider metro;
  final int? halfBpm;
  final int? doubleBpm;
  final int? songTargetBpm;
  final VoidCallback onTapBpm;

  const _ContinuousDeck({
    required this.metro,
    required this.halfBpm,
    required this.doubleBpm,
    this.songTargetBpm,
    required this.onTapBpm,
  });

  @override
  Widget build(BuildContext context) {
    // Single source of truth: both displayed BPM and Slider value read continuousBpm.
    final bpm = metro.continuousBpm;
    final showResetToSong =
        songTargetBpm != null && songTargetBpm != bpm;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: FretPulseColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: FretPulseColors.border),
      ),
      child: Column(
        children: [
          // Massive tabular BPM readout flanked by -5/-1 and +1/+5
          Row(
            children: [
              _stepBtn('-5', () => metro.adjustContinuousBpm(-5)),
              const SizedBox(width: 4),
              _stepBtn('-1', () => metro.adjustContinuousBpm(-1)),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onTapBpm,
                  child: Column(
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '$bpm',
                          style: TextStyle(
                            fontSize: 56,
                            fontWeight: FontWeight.w900,
                            height: 1.0,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: metro.isPlaying
                                ? FretPulseColors.amberGlow
                                : FretPulseColors.textPrimary,
                          ),
                        ),
                      ),
                      const Text(
                        'BPM (tap)',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: FretPulseColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _stepBtn('+1', () => metro.adjustContinuousBpm(1)),
              const SizedBox(width: 4),
              _stepBtn('+5', () => metro.adjustContinuousBpm(5)),
            ],
          ),
          Slider(
            value: metro.continuousBpm.toDouble(),
            min: 30,
            max: 300,
            divisions: 270,
            onChanged: (v) => metro.setContinuousBpm(v.round()),
          ),
          const SizedBox(height: 4),
          // Compact control pills: 4/4 v | 1/4 v | TAP | 1/2x | 2x
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              PopupMenuButton<TimeSignature>(
                color: FretPulseColors.surfaceElevated,
                onSelected: metro.setTimeSignature,
                itemBuilder: (_) => TimeSignature.all
                    .map(
                      (sig) => PopupMenuItem(
                        value: sig,
                        child: Text(sig.label),
                      ),
                    )
                    .toList(),
                child: _pill('${metro.timeSignature.label} ▾'),
              ),
              PopupMenuButton<Subdivision>(
                color: FretPulseColors.surfaceElevated,
                onSelected: metro.setSubdivision,
                itemBuilder: (_) => Subdivision.values
                    .map(
                      (sub) => PopupMenuItem(
                        value: sub,
                        child: Text(sub.label),
                      ),
                    )
                    .toList(),
                child: _pill('${metro.subdivision.label} ▾'),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: metro.tapTempo,
                child: _pill(
                  'TAP',
                  accent: FretPulseColors.emerald,
                ),
              ),
              if (halfBpm != null && halfBpm != bpm)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => metro.setContinuousBpm(halfBpm!),
                  child: _pill('½× ($halfBpm)'),
                ),
              if (doubleBpm != null && doubleBpm != bpm)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => metro.setContinuousBpm(doubleBpm!),
                  child: _pill('2× ($doubleBpm)'),
                ),
              if (showResetToSong)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => metro.setContinuousBpm(songTargetBpm!),
                  child: _pill(
                    'Song Target: $songTargetBpm',
                    accent: FretPulseColors.amber,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stepBtn(String label, VoidCallback onTap) {
    return SizedBox(
      width: 44,
      height: 48,
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: FretPulseColors.surfaceElevated,
          foregroundColor: FretPulseColors.textPrimary,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: FretPulseColors.border),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }

  Widget _pill(String label, {Color? accent}) {
    final c = accent ?? FretPulseColors.textPrimary;
    return Container(
      constraints: const BoxConstraints(minHeight: 40, minWidth: 48),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: accent != null
            ? accent.withValues(alpha: 0.14)
            : FretPulseColors.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: accent ?? FretPulseColors.border,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: c,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _SpeedTrainerDeck extends StatelessWidget {
  final MetronomeProvider metro;
  final VoidCallback onEdit;

  const _SpeedTrainerDeck({
    required this.metro,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final cfg = metro.trainerConfig;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: FretPulseColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: FretPulseColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '${metro.currentBpm} BPM',
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  fontFeatures: [FontFeature.tabularFigures()],
                  color: FretPulseColors.amberGlow,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: const Text('Edit'),
                style: TextButton.styleFrom(
                  foregroundColor: FretPulseColors.amber,
                  minimumSize: const Size(48, 44),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SpeedTrainerProgressCard(
            config: cfg,
            currentBpm: metro.currentBpm,
            nextBpm: metro.nextBpm,
            secondsUntilNextStep: metro.secondsUntilNextStep,
            stepProgress: metro.stepProgress,
            overallProgress: metro.overallProgress,
            isPlaying: metro.isPlaying,
            isPaused: metro.isPaused,
            inCountIn: metro.inCountIn,
            isWaitingForBarEnd: metro.isWaitingForBarEnd,
            reachedTarget: metro.reachedTarget,
            completedAndStopped: metro.completedAndStopped,
          ),
        ],
      ),
    );
  }
}

class _SpeedTrainerConfigSheet extends StatelessWidget {
  final MetronomeProvider metro;

  const _SpeedTrainerConfigSheet({required this.metro});

  String _formatInterval(int sec) {
    if (sec >= 60 && sec % 60 == 0) return '${sec ~/ 60}m 0s';
    if (sec >= 60) return '${sec ~/ 60}m ${sec % 60}s';
    return '${sec}s';
  }

  Future<void> _promptNumber(
    BuildContext context, {
    required String title,
    required String unit,
    required int initial,
    required int min,
    required int max,
    required ValueChanged<int> onApply,
  }) async {
    final ctrl = TextEditingController(text: '$initial');
    final value = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: FretPulseColors.surface,
        title: Text(title),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
          decoration: InputDecoration(
            hintText: '$min – $max',
            suffixText: unit,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = int.tryParse(ctrl.text.trim());
              if (parsed != null) {
                Navigator.of(ctx).pop(parsed.clamp(min, max));
              }
            },
            style: FilledButton.styleFrom(
              backgroundColor: FretPulseColors.amber,
              foregroundColor: const Color(0xFF1A1100),
            ),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (value != null) onApply(value);
  }

  @override
  Widget build(BuildContext context) {
    final cfg = metro.trainerConfig;
    final hasInvalidRange = cfg.startBpm >= cfg.targetBpm;
    final estMins = (cfg.totalDurationSeconds / 60.0).ceil();
    final endWord = cfg.endBehavior == EndBehavior.holdAtMax ? 'hold' : 'stop';
    final isCustomStep = cfg.stepIncrement != 2 &&
        cfg.stepIncrement != 5 &&
        cfg.stepIncrement != 10;
    final isCustomInterval = cfg.stepIntervalSeconds != 30 &&
        cfg.stepIntervalSeconds != 60 &&
        cfg.stepIntervalSeconds != 90;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Speed Trainer Settings',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: FretPulseColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            // Live plain-English summary sentence
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: FretPulseColors.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: FretPulseColors.border),
              ),
              child: Text(
                hasInvalidRange
                    ? 'Start BPM should be lower than Target BPM to build speed.'
                    : 'Start at ${cfg.startBpm} BPM, +${cfg.stepIncrement} BPM every ${_formatInterval(cfg.stepIntervalSeconds)} until ${cfg.targetBpm} BPM (~$estMins min), then $endWord.',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: hasInvalidRange
                      ? FretPulseColors.sharpRed
                      : FretPulseColors.amberGlow,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _stepper(
                    'START BPM',
                    cfg.startBpm,
                    () => metro.updateTrainerConfig(
                      cfg.copyWith(startBpm: cfg.startBpm - 5),
                    ),
                    () => metro.updateTrainerConfig(
                      cfg.copyWith(startBpm: cfg.startBpm + 5),
                    ),
                    () => _promptNumber(
                      context,
                      title: 'Start BPM',
                      unit: 'BPM',
                      initial: cfg.startBpm,
                      min: 30,
                      max: 300,
                      onApply: (v) => metro.updateTrainerConfig(
                        cfg.copyWith(startBpm: v),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _stepper(
                    'TARGET BPM',
                    cfg.targetBpm,
                    () => metro.updateTrainerConfig(
                      cfg.copyWith(targetBpm: cfg.targetBpm - 5),
                    ),
                    () => metro.updateTrainerConfig(
                      cfg.copyWith(targetBpm: cfg.targetBpm + 5),
                    ),
                    () => _promptNumber(
                      context,
                      title: 'Target BPM',
                      unit: 'BPM',
                      initial: cfg.targetBpm,
                      min: 30,
                      max: 300,
                      onApply: (v) => metro.updateTrainerConfig(
                        cfg.copyWith(targetBpm: v),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'BPM Step',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: FretPulseColors.textPrimary,
              ),
            ),
            const Text(
              'Increase tempo by',
              style: TextStyle(
                fontSize: 11,
                color: FretPulseColors.textMuted,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                _chip('+2', cfg.stepIncrement == 2,
                    () => metro.updateTrainerConfig(cfg.copyWith(stepIncrement: 2))),
                const SizedBox(width: 6),
                _chip('+5', cfg.stepIncrement == 5,
                    () => metro.updateTrainerConfig(cfg.copyWith(stepIncrement: 5))),
                const SizedBox(width: 6),
                _chip('+10', cfg.stepIncrement == 10,
                    () => metro.updateTrainerConfig(cfg.copyWith(stepIncrement: 10))),
                const SizedBox(width: 6),
                _chip(
                  isCustomStep ? '+${cfg.stepIncrement}' : 'Custom',
                  isCustomStep,
                  () => _promptNumber(
                    context,
                    title: 'Custom BPM Step',
                    unit: 'BPM',
                    initial: cfg.stepIncrement,
                    min: 1,
                    max: 50,
                    onApply: (v) => metro.updateTrainerConfig(
                      cfg.copyWith(stepIncrement: v),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'Step Interval',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: FretPulseColors.textPrimary,
              ),
            ),
            const Text(
              'Hold each tempo for',
              style: TextStyle(
                fontSize: 11,
                color: FretPulseColors.textMuted,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                _chip('30s', cfg.stepIntervalSeconds == 30,
                    () => metro.updateTrainerConfig(cfg.copyWith(stepIntervalSeconds: 30))),
                const SizedBox(width: 6),
                _chip('60s', cfg.stepIntervalSeconds == 60,
                    () => metro.updateTrainerConfig(cfg.copyWith(stepIntervalSeconds: 60))),
                const SizedBox(width: 6),
                _chip('90s', cfg.stepIntervalSeconds == 90,
                    () => metro.updateTrainerConfig(cfg.copyWith(stepIntervalSeconds: 90))),
                const SizedBox(width: 6),
                _chip(
                  isCustomInterval ? _formatInterval(cfg.stepIntervalSeconds) : 'Custom',
                  isCustomInterval,
                  () => _promptNumber(
                    context,
                    title: 'Custom Step Interval',
                    unit: 'sec',
                    initial: cfg.stepIntervalSeconds,
                    min: 10,
                    max: 600,
                    onApply: (v) => metro.updateTrainerConfig(
                      cfg.copyWith(stepIntervalSeconds: v),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'When Target Reached',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: FretPulseColors.textPrimary,
              ),
            ),
            const Text(
              'Choose whether to keep playing or finish cleanly at target BPM',
              style: TextStyle(
                fontSize: 11,
                color: FretPulseColors.textMuted,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                _chip(
                  'Hold at Max',
                  cfg.endBehavior == EndBehavior.holdAtMax,
                  () => metro.updateTrainerConfig(
                    cfg.copyWith(endBehavior: EndBehavior.holdAtMax),
                  ),
                ),
                const SizedBox(width: 8),
                _chip(
                  'Stop at Max',
                  cfg.endBehavior == EndBehavior.stopAtMax,
                  () => metro.updateTrainerConfig(
                    cfg.copyWith(endBehavior: EndBehavior.stopAtMax),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepper(
    String label,
    int value,
    VoidCallback onDec,
    VoidCallback onInc,
    VoidCallback onTapValue,
  ) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: FretPulseColors.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: FretPulseColors.border),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: FretPulseColors.textSecondary,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: onDec,
                icon: const Icon(Icons.remove_rounded, color: FretPulseColors.amber),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
                visualDensity: VisualDensity.compact,
              ),
              Flexible(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: onTapValue,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                    child: Column(
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '$value',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              fontFeatures: [FontFeature.tabularFigures()],
                              color: FretPulseColors.textPrimary,
                            ),
                          ),
                        ),
                        const Text(
                          'tap',
                          style: TextStyle(
                            fontSize: 9,
                            color: FretPulseColors.amber,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                onPressed: onInc,
                icon: const Icon(Icons.add_rounded, color: FretPulseColors.amber),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 42),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? FretPulseColors.amberDim
                : FretPulseColors.surfaceElevated,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? FretPulseColors.amber : FretPulseColors.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: selected
                  ? FretPulseColors.amberGlow
                  : FretPulseColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
