import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/daily_routine.dart';
import '../models/etude_models.dart';
import '../providers/etude_provider.dart';
import '../services/etude_engine.dart';
import '../theme/fretpulse_theme.dart';
import '../widgets/daily_session_sheets.dart';
import '../widgets/etude_highway_painter.dart';

/// Landscape-first C Major Odyssey Etude trainer screen.
///
/// Switches device orientation to landscape on entry, pauses on background /
/// audio interruption, and restores portrait cleanly on exit without misfiring
/// when dismissing in-screen modal sheets or dialogs.
class EtudePracticeScreen extends StatefulWidget {
  /// Optional provider injection for focused widget tests.
  final EtudeProvider? provider;
  final Etude? initialEtude;
  final DailyRoutinePlan? routinePlan;
  final int? initialRoutineBlockIndex;
  final int? initialRoutineBlockElapsedSec;
  final int? initialSpeedPercent;
  final bool? initialAutoRamp;
  final bool? initialShowNoteNames;

  const EtudePracticeScreen({
    super.key,
    this.provider,
    this.initialEtude,
    this.routinePlan,
    this.initialRoutineBlockIndex,
    this.initialRoutineBlockElapsedSec,
    this.initialSpeedPercent,
    this.initialAutoRamp,
    this.initialShowNoteNames,
  });

  @override
  State<EtudePracticeScreen> createState() => _EtudePracticeScreenState();
}

String _fmtSec(int seconds) {
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

class _EtudePracticeScreenState extends State<EtudePracticeScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final EtudeProvider _etudeProvider;
  late final bool _ownsProvider;
  bool _didExitCleanup = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownsProvider = widget.provider == null;
    _etudeProvider = widget.provider ??
        EtudeProvider(
          preloadedEtude: widget.initialEtude,
          routinePlan: widget.routinePlan,
          initialRoutineBlockIndex: widget.initialRoutineBlockIndex,
          initialRoutineBlockElapsedSec: widget.initialRoutineBlockElapsedSec,
          initialSpeedPercent: widget.initialSpeedPercent,
          initialAutoRamp: widget.initialAutoRamp,
          initialShowNoteNames: widget.initialShowNoteNames,
        );
    _etudeProvider.attachTicker(this);
    unawaited(_etudeProvider.init());
    _enterLandscape();
  }

  void _enterLandscape() {
    unawaited(
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]),
    );
  }

  void _restorePortraitAndStop() {
    if (_didExitCleanup) return;
    _didExitCleanup = true;
    unawaited(_etudeProvider.stop());
    unawaited(
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      unawaited(_etudeProvider.handleAppLifecyclePaused());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _restorePortraitAndStop();
    if (_ownsProvider) {
      _etudeProvider.dispose();
    }
    super.dispose();
  }

  Future<void> _openSessionControlsSheet(
    BuildContext context,
    EtudeProvider p,
  ) async {
    final plan = p.routinePlan;
    final cur = p.currentRoutineBlock;
    if (plan == null || cur == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FretPulseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Session Controls · ${cur.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: FretPulseColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        final replaced = await showSwapBlockSheet(
                          context,
                          currentBlock: cur,
                          maxFret: plan.maxFret,
                        );
                        if (replaced != null) {
                          p.swapRoutineBlock(p.routineBlockIndex, replaced);
                        }
                      },
                      icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                      label: const Text('Swap This Block'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        p.extendCurrentBlockBy(60);
                        Navigator.of(ctx).pop();
                      },
                      icon: const Icon(Icons.add_alarm_rounded, size: 17),
                      label: const Text('+1 min'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        p.prevRoutineBlock();
                        Navigator.of(ctx).pop();
                      },
                      icon: const Icon(Icons.skip_previous_rounded, size: 17),
                      label: const Text('Prev Block'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        p.skipToNextRoutineBlock();
                        Navigator.of(ctx).pop();
                      },
                      icon: const Icon(Icons.skip_next_rounded, size: 17),
                      label: const Text('Next Block'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: FretPulseColors.sharpRed,
                        side: BorderSide(
                          color:
                              FretPulseColors.sharpRed.withValues(alpha: 0.6),
                        ),
                      ),
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        await p.endRoutineEarly();
                        if (!mounted) return;
                        _restorePortraitAndStop();
                        Navigator.of(this.context).pop();
                      },
                      icon: const Icon(Icons.stop_circle_outlined, size: 17),
                      label: const Text('End Session'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openTipsSheet(BuildContext context, EtudeProvider p) async {
    final mvt = p.activeMovement;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FretPulseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Finger Key & Technique Tips',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: FretPulseColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: List.generate(5, (f) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 16,
                          height: 16,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: EtudeFingerPalette.fillForFinger(f),
                            shape: BoxShape.circle,
                            border: f == 0
                                ? Border.all(
                                    color: EtudeFingerPalette.openBorder,
                                  )
                                : null,
                          ),
                          child: Text(
                            EtudeFingerPalette.shortLabel(f),
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF0A0C0F),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          EtudeFingerPalette.nameForFinger(f),
                          style: const TextStyle(
                            fontSize: 12,
                            color: FretPulseColors.textSecondary,
                          ),
                        ),
                      ],
                    );
                  }),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Picking: ↓ Down  ·  ↑ Up  ·  Amber arrow = Sweep glide\n'
                  'Techniques: / Slide  ·  h Hammer-on  ·  p Pull-off  ·  ~ Vibrato',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: FretPulseColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                if (mvt != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: FretPulseColors.background,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: FretPulseColors.border),
                    ),
                    child: Text(
                      '${mvt.shortLabel} — ${mvt.coachingTip}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: FretPulseColors.amberGlow,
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

  Future<void> _openMovementSheet(
    BuildContext context,
    EtudeProvider p,
  ) async {
    final etude = p.etude;
    if (etude == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FretPulseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${etude.key} ${etude.scaleType.toUpperCase()} — ${etude.title}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: FretPulseColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                ...etude.movements.map((m) {
                  final selected = m.index == p.activeMovementIndex;
                  final best = p.highestBpmForMovement(m.id);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        p.jumpToMovement(m.index);
                        Navigator.of(ctx).pop();
                      },
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: selected
                              ? FretPulseColors.amber.withValues(alpha: 0.14)
                              : FretPulseColors.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? FretPulseColors.amber
                                : FretPulseColors.border,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${m.shortLabel} — ${m.name}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: FretPulseColors.textPrimary,
                                    ),
                                  ),
                                ),
                                Text(
                                  'Frets ${m.fretZoneStart}–${m.fretZoneEnd} · ${m.subdivisionFeel.label}'
                                  '${best > 0 ? ' · Best $best BPM' : ''}',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: FretPulseColors.amberGlow,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              m.coachingTip,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: FretPulseColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openBpmSheet(
    BuildContext context,
    EtudeProvider p,
  ) async {
    final etude = p.etude;
    if (etude == null) return;
    final defaultPct = etude.defaultStartPercent;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FretPulseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => ChangeNotifierProvider<EtudeProvider>.value(
        value: p,
        child: Consumer<EtudeProvider>(
          builder: (ctx, ep, _) {
            final bpm = ep.effectiveBpm;
            final e8Sec = EtudeClock.secondsPerNote(bpm, 2);
            final e8Npm = EtudeClock.notesPerMinute(bpm, 2).round();
            final t3Sec = EtudeClock.secondsPerNote(bpm, 3);
            final t3Npm = EtudeClock.notesPerMinute(bpm, 3).round();
            final s16Sec = EtudeClock.secondsPerNote(bpm, 4);
            final s16Npm = EtudeClock.notesPerMinute(bpm, 4).round();
            final mvtFeel = ep.activeMovement?.subdivisionFeel;

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: FretPulseColors.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: FretPulseColors.border),
                        ),
                        child: Column(
                          children: [
                            Text(
                              'Intended Target: ${ep.targetBpm} BPM (100%)',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: FretPulseColors.textSecondary,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Playing at: ${ep.speedPercent}% · ${bpm.round()} BPM',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: FretPulseColors.amberGlow,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Slider(
                        value: ep.speedPercent.toDouble().clamp(10, 125),
                        min: 10,
                        max: 125,
                        divisions: 23,
                        onChanged: (v) => ep.setSpeedPercent(
                          ((v / 5).round() * 5).clamp(10, 125),
                        ),
                      ),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          OutlinedButton(
                            onPressed: () =>
                                ep.setSpeedPercent(ep.speedPercent - 5),
                            child: const Text('-5%'),
                          ),
                          OutlinedButton(
                            onPressed: () =>
                                ep.setSpeedPercent(ep.speedPercent + 5),
                            child: const Text('+5%'),
                          ),
                          for (final preset in const [25, 50, 75, 100])
                            OutlinedButton(
                              onPressed: ep.speedPercent == preset
                                  ? null
                                  : () => ep.setSpeedPercent(preset),
                              child: Text(
                                preset == 100 ? '100% Target' : '$preset%',
                              ),
                            ),
                          if (ep.speedPercent != defaultPct)
                            OutlinedButton(
                              onPressed: () => ep.setSpeedPercent(defaultPct),
                              child: Text('Default ($defaultPct%)'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _paceRow(
                        '8ths (Mvt I)',
                        '${e8Sec.toStringAsFixed(2)} s/note · $e8Npm n/m',
                        highlighted: mvtFeel == EtudeSubdivisionFeel.eighth,
                      ),
                      _paceRow(
                        'Triplets (Mvt II/IV)',
                        '${t3Sec.toStringAsFixed(2)} s/note · $t3Npm n/m',
                        highlighted: mvtFeel == EtudeSubdivisionFeel.triplet,
                      ),
                      _paceRow(
                        '16ths (Mvt III)',
                        '${s16Sec.toStringAsFixed(2)} s/note · $s16Npm n/m',
                        highlighted: mvtFeel == EtudeSubdivisionFeel.sixteenth,
                      ),
                      if (bpm < 40) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'Clicks are spaced >1.5s apart below 40 BPM — visual-first learning works best here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: FretPulseColors.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _paceRow(String label, String detail, {required bool highlighted}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: highlighted ? FontWeight.w800 : FontWeight.w500,
                color: highlighted
                    ? FretPulseColors.emerald
                    : FretPulseColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              detail,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: highlighted ? FontWeight.w800 : FontWeight.w600,
                color: highlighted
                    ? FretPulseColors.textPrimary
                    : FretPulseColors.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openSettingsSheet(
    BuildContext context,
    EtudeProvider p,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FretPulseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => ChangeNotifierProvider<EtudeProvider>.value(
        value: p,
        child: Consumer<EtudeProvider>(
          builder: (ctx, ep, _) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Scale Trainer Settings',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: FretPulseColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    // String order toggle (Tab View vs Neck View)
                    SegmentedButton<StringOrder>(
                      segments: const [
                        ButtonSegment(
                          value: StringOrder.tab,
                          label: Text('Tab (e–E)'),
                        ),
                        ButtonSegment(
                          value: StringOrder.neck,
                          label: Text('Neck (E–e)'),
                        ),
                      ],
                      selected: {ep.stringOrder},
                      onSelectionChanged: (s) => ep.setStringOrder(s.first),
                    ),
                    const SizedBox(height: 8),
                    // Loop scope toggle (Full Cycle vs Movement Loop) + clear 1-line subtitle
                    SegmentedButton<EtudeLoopMode>(
                      segments: const [
                        ButtonSegment(
                          value: EtudeLoopMode.fullCycle,
                          label: Text('Full Cycle'),
                        ),
                        ButtonSegment(
                          value: EtudeLoopMode.movementLoop,
                          label: Text('Movement Loop'),
                        ),
                      ],
                      selected: {ep.loopMode},
                      onSelectionChanged: (s) => ep.setLoopMode(s.first),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ep.loopMode == EtudeLoopMode.movementLoop
                          ? 'Repeats only the current 8-bar movement (+5% after each 8-bar pass).'
                          : 'Plays Movements I → IV twice (64 bars) before Auto-Ramp steps +5%.',
                      style: const TextStyle(
                        fontSize: 11,
                        color: FretPulseColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text('Metronome Click'),
                      value: ep.metronomeEnabled,
                      activeThumbColor: FretPulseColors.amber,
                      onChanged: ep.setMetronomeEnabled,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text('1-Bar Count-In on Start'),
                      value: ep.countInEnabled,
                      activeThumbColor: FretPulseColors.amber,
                      onChanged: ep.setCountInEnabled,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text('Show Note Names'),
                      subtitle: const Text(
                        'Pitch letter (C, D, E…) beside fret number',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: ep.showNoteNames,
                      activeThumbColor: FretPulseColors.amber,
                      onChanged: ep.setShowNoteNames,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text('Beat-1 Screen Flash'),
                      value: ep.beatOneFlashEnabled,
                      activeThumbColor: FretPulseColors.amber,
                      onChanged: ep.setBeatOneFlashEnabled,
                    ),
                    const Divider(color: FretPulseColors.border, height: 14),
                    // Finger color legend
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      children: List.generate(5, (f) {
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: EtudeFingerPalette.fillForFinger(f),
                                shape: BoxShape.circle,
                                border: f == 0
                                    ? Border.all(
                                        color: EtudeFingerPalette.openBorder,
                                      )
                                    : null,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${EtudeFingerPalette.shortLabel(f)} ${EtudeFingerPalette.nameForFinger(f)}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: FretPulseColors.textSecondary,
                              ),
                            ),
                          ],
                        );
                      }),
                    ),
                    if (ep.activeMovement != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: FretPulseColors.background,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: FretPulseColors.border),
                        ),
                        child: Text(
                          'Tip (${ep.activeMovement!.shortLabel}): ${ep.activeMovement!.coachingTip}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: FretPulseColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<EtudeProvider>.value(
      value: _etudeProvider,
      child: PopScope(
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) _restorePortraitAndStop();
        },
        child: Scaffold(
          backgroundColor: FretPulseColors.background,
          body: SafeArea(
            child: Consumer<EtudeProvider>(
              builder: (context, p, _) {
                final notice = p.interruptionNotice;
                if (notice != null) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    p.clearInterruptionNotice();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(notice)),
                    );
                  });
                }

                if (p.isLoading) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: FretPulseColors.amber,
                    ),
                  );
                }

                final etude = p.etude;
                if (etude == null) {
                  return Center(
                    child: Text(
                      p.loadError ?? 'Failed to load etude.',
                      style: const TextStyle(color: FretPulseColors.textPrimary),
                    ),
                  );
                }

                final mvt = p.activeMovement ?? etude.movements.first;

                return Column(
                  children: [
                    // 1. Slim Top Bar (~46dp, landscape safe)
                    Container(
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: const BoxDecoration(
                        color: FretPulseColors.surface,
                        border: Border(
                          bottom: BorderSide(color: FretPulseColors.border),
                        ),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: () {
                              _restorePortraitAndStop();
                              Navigator.of(context).pop();
                            },
                            icon: const Icon(Icons.arrow_back_rounded, size: 21),
                            tooltip: 'Back',
                            constraints: const BoxConstraints(
                              minWidth: 40,
                              minHeight: 40,
                            ),
                            padding: EdgeInsets.zero,
                          ),
                          Flexible(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => _openMovementSheet(context, p),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                child: Text(
                                  '${etude.key} ${mvt.shortLabel} ▾',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: FretPulseColors.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          // Live bar / loop progress readout (zero layout shift)
                          ValueListenableBuilder<double>(
                            valueListenable: p.beatPosition,
                            builder: (context, beat, _) {
                              final barGlobal = (beat ~/ 4) + 1;
                              final String label;
                              if (p.loopMode == EtudeLoopMode.movementLoop) {
                                final localBar =
                                    ((beat - mvt.startBeat).clamp(0.0, 31.9) ~/ 4) + 1;
                                label = 'B$localBar/${mvt.bars}·Loop';
                              } else {
                                final loopNum = p.loopsCompletedInCycle + 1;
                                label = 'B$barGlobal/${etude.totalBars}·L$loopNum/${etude.loopsPerCycle}';
                              }
                              return Container(
                                margin: const EdgeInsets.only(right: 4),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: FretPulseColors.background,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: FretPulseColors.border,
                                  ),
                                ),
                                child: Text(
                                  label,
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: FretPulseColors.textSecondary,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 6),
                          // Play/Pause
                          SizedBox(
                            height: 32,
                            child: FilledButton(
                              onPressed: p.togglePlay,
                              style: FilledButton.styleFrom(
                                backgroundColor: p.isPlaying
                                    ? FretPulseColors.amber
                                    : FretPulseColors.emerald,
                                foregroundColor: const Color(0xFF0A0C0F),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                minimumSize: const Size(38, 32),
                              ),
                              child: Icon(
                                p.isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                size: 20,
                              ),
                            ),
                          ),
                          if (p.isSessionActive) ...[
                            const SizedBox(width: 4),
                            SizedBox(
                              height: 32,
                              child: FilledButton(
                                onPressed: p.stop,
                                style: FilledButton.styleFrom(
                                  backgroundColor: FretPulseColors.sharpRed,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  minimumSize: const Size(34, 32),
                                ),
                                child: const Icon(Icons.stop_rounded, size: 18),
                              ),
                            ),
                          ],
                          const SizedBox(width: 4),
                          // 1-tap Metronome Click toggle chip (default OFF)
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () =>
                                p.setMetronomeEnabled(!p.metronomeEnabled),
                            child: Container(
                              height: 32,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 7),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: p.metronomeEnabled
                                    ? FretPulseColors.amberDim
                                    : FretPulseColors.background,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: p.metronomeEnabled
                                      ? FretPulseColors.amber
                                      : FretPulseColors.border,
                                ),
                              ),
                              child: Icon(
                                p.metronomeEnabled
                                    ? Icons.volume_up_rounded
                                    : Icons.volume_off_rounded,
                                size: 16,
                                color: p.metronomeEnabled
                                    ? FretPulseColors.amberGlow
                                    : FretPulseColors.textMuted,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          // Speed-% pill (e.g., 25% · 30)
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _openBpmSheet(context, p),
                            child: Container(
                              height: 32,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 7),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: FretPulseColors.background,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: FretPulseColors.border,
                                ),
                              ),
                              child: Text(
                                '${p.speedPercent}% · ${p.bpm}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: FretPulseColors.amberGlow,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          // Auto-Ramp pill
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => p.setAutoRampEnabled(!p.autoRampEnabled),
                            child: Container(
                              height: 32,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: p.autoRampEnabled
                                    ? FretPulseColors.emeraldDim
                                    : FretPulseColors.background,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: p.autoRampEnabled
                                      ? FretPulseColors.emerald
                                      : FretPulseColors.border,
                                ),
                              ),
                              child: Text(
                                'Ramp',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: p.autoRampEnabled
                                      ? FretPulseColors.emerald
                                      : FretPulseColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            onPressed: () => _openTipsSheet(context, p),
                            icon: const Icon(
                              Icons.lightbulb_outline_rounded,
                              size: 20,
                              color: FretPulseColors.amberGlow,
                            ),
                            tooltip: 'Tips & Finger Key',
                            constraints: const BoxConstraints(
                              minWidth: 40,
                              minHeight: 40,
                            ),
                            padding: EdgeInsets.zero,
                          ),
                          IconButton(
                            onPressed: () => _openSettingsSheet(context, p),
                            icon: const Icon(Icons.more_vert_rounded, size: 20),
                            tooltip: 'Scale Trainer Settings',
                            constraints: const BoxConstraints(
                              minWidth: 40,
                              minHeight: 40,
                            ),
                            padding: EdgeInsets.zero,
                          ),
                        ],
                      ),
                    ),

                    // Daily Routine block bar (non-overlapping above highway, tappable for Session Controls)
                    if (p.isDailyRoutine && !p.routineComplete && !p.isInBreak)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        color: FretPulseColors.surfaceElevated,
                        child: Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(6),
                                onTap: () =>
                                    _openSessionControlsSheet(context, p),
                                child: Text(
                                  'Block ${p.routinePlan!.workNumberForIndex(p.routineBlockIndex) ?? (p.routineBlockIndex + 1)}/${p.routinePlan!.workBlockCount}'
                                  ' · ${p.currentRoutineBlock?.label ?? ''}'
                                  ' · ${_fmtSec(p.routineBlockRemainingSeconds)} left ▾',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: FretPulseColors.amberGlow,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: p.skipToNextRoutineBlock,
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                minimumSize: const Size(0, 22),
                              ),
                              child: const Text(
                                'Skip',
                                style: TextStyle(fontSize: 10.5),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Calm 30s Reset Break overlay (replaces highway cleanly during rest)
                    if (p.isInBreak && !p.routineComplete)
                      Expanded(
                        child: Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(14),
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 520),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                color: FretPulseColors.surface,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: FretPulseColors.emerald
                                      .withValues(alpha: 0.5),
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    '30s Reset Break',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: FretPulseColors.emerald,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _fmtSec(p.breakRemainingSeconds),
                                    style: const TextStyle(
                                      fontSize: 34,
                                      fontWeight: FontWeight.w900,
                                      color: FretPulseColors.textPrimary,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    p.currentRoutineBlock?.whyCue ??
                                        'Shake out your hands and take a calm breath.',
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: FretPulseColors.textSecondary,
                                    ),
                                  ),
                                  if (p.nextWorkRoutineBlock != null) ...[
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            'Up Next: ${p.nextWorkRoutineBlock!.label}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: FretPulseColors.amberGlow,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        TextButton.icon(
                                          onPressed: () async {
                                            final next = p.nextWorkRoutineBlock!;
                                            final replaced =
                                                await showSwapBlockSheet(
                                              context,
                                              currentBlock: next,
                                              maxFret: p.routinePlan!.maxFret,
                                            );
                                            if (replaced != null) {
                                              p.swapRoutineBlock(
                                                next.index,
                                                replaced,
                                              );
                                            }
                                          },
                                          icon: const Icon(
                                            Icons.swap_horiz_rounded,
                                            size: 15,
                                          ),
                                          label: const Text(
                                            'Swap',
                                            style: TextStyle(fontSize: 11),
                                          ),
                                          style: TextButton.styleFrom(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                            ),
                                            minimumSize: const Size(0, 24),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    alignment: WrapAlignment.center,
                                    children: [
                                      OutlinedButton(
                                        onPressed: p.toggleBreakPause,
                                        child: Text(
                                          p.isBreakPaused ? 'Resume' : 'Pause',
                                        ),
                                      ),
                                      OutlinedButton(
                                        onPressed: () => p.extendBreakBy(15),
                                        child: const Text('+15s'),
                                      ),
                                      FilledButton(
                                        onPressed: () =>
                                            p.skipBreak(autoStartNext: false),
                                        style: FilledButton.styleFrom(
                                          backgroundColor:
                                              FretPulseColors.emerald,
                                          foregroundColor:
                                              const Color(0xFF0A0C0F),
                                        ),
                                        child: const Text('Skip Break'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),

                    // Session Complete banner (replaces highway cleanly when routine ends)
                    if (p.routineComplete)
                      Expanded(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.all(20),
                            margin: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: FretPulseColors.surface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: FretPulseColors.emerald,
                                width: 1.5,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'Session Complete!',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900,
                                    color: FretPulseColors.emerald,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${p.routinePlan!.duration.label} · '
                                  '${p.routinePlan!.blocks.length} blocks completed',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: FretPulseColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Wrap(
                                  spacing: 10,
                                  children: [
                                    OutlinedButton(
                                      onPressed: p.restartDailyRoutine,
                                      child: const Text('Practice Again'),
                                    ),
                                    FilledButton(
                                      onPressed: () {
                                        _restorePortraitAndStop();
                                        Navigator.of(context).pop();
                                      },
                                      style: FilledButton.styleFrom(
                                        backgroundColor: FretPulseColors.emerald,
                                        foregroundColor: const Color(0xFF0A0C0F),
                                      ),
                                      child: const Text('Done'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                    // Round-complete / target-reached cue (sits cleanly above highway, never blocks E string)
                    if (!p.routineComplete &&
                        !p.isInBreak &&
                        (p.roundTransitionCue != null || p.targetReached))
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 3,
                        ),
                        color: FretPulseColors.emeraldDim,
                        child: Text(
                          p.roundTransitionCue ??
                              'Target Speed Reached · ${p.targetBpm} BPM (100%)',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: FretPulseColors.emerald,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),

                    // 2. Main Horizontal Highway (CustomPainter — ZERO overlay blocking E string!)
                    if (!p.routineComplete && !p.isInBreak)
                    Expanded(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          size: Size.infinite,
                          painter: EtudeHighwayPainter(
                            etude: etude,
                            beatPosition: p.beatPosition,
                            countInBeatPosition: p.countInBeatPosition,
                            beatOnePulseCounter: p.beatOnePulseCounter,
                            feedbackNotifier: p.latestFeedback,
                            stringOrder: p.stringOrder,
                            inCountIn: p.inCountIn,
                            isPlaying: p.isPlaying,
                            bpm: p.bpm,
                            beatOneFlashEnabled: p.beatOneFlashEnabled,
                            showNoteNames: p.showNoteNames,
                            loopMode: p.loopMode,
                            loopsCompletedInCycle: p.loopsCompletedInCycle,
                          ),
                        ),
                      ),
                    ),

                    // 3. Dedicated Permanent Non-Overlapping Tips + Finger Color Bar
                    Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: const BoxDecoration(
                        color: FretPulseColors.surface,
                        border: Border(
                          top: BorderSide(color: FretPulseColors.border),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => _openTipsSheet(context, p),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 4,
                                ),
                                child: Text(
                                  '${mvt.shortLabel} · ${mvt.coachingTip}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: FretPulseColors.amberGlow,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _openTipsSheet(context, p),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: List.generate(5, (f) {
                                final showLabel =
                                    MediaQuery.sizeOf(context).width >= 760;
                                final names = ['Open', 'Idx', 'Mid', 'Ring', 'Pky'];
                                return Padding(
                                  padding: EdgeInsets.only(left: f == 0 ? 0 : 4),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 16,
                                        height: 16,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: EtudeFingerPalette.fillForFinger(f),
                                          shape: BoxShape.circle,
                                          border: f == 0
                                              ? Border.all(
                                                  color: EtudeFingerPalette.openBorder,
                                                )
                                              : null,
                                        ),
                                        child: Text(
                                          EtudeFingerPalette.shortLabel(f),
                                          style: const TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w900,
                                            color: Color(0xFF0A0C0F),
                                          ),
                                        ),
                                      ),
                                      if (showLabel) ...[
                                        const SizedBox(width: 2.5),
                                        Text(
                                          names[f],
                                          style: const TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                            color: FretPulseColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
