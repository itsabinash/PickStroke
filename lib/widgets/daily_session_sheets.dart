import 'package:material_ui/material_ui.dart';

import '../models/daily_routine.dart';
import '../models/etude_models.dart';
import '../models/scale_definition.dart';
import '../services/daily_routine_builder.dart';
import '../services/warmup_generator.dart';
import '../theme/fretpulse_theme.dart';

String formatSessionSeconds(int seconds) {
  final s = seconds.clamp(0, 35999);
  final m = s ~/ 60;
  final r = s % 60;
  return '$m:${r.toString().padLeft(2, '0')}';
}

Color _colorForBlockKind(DailyRoutineBlockKind kind) {
  switch (kind) {
    case DailyRoutineBlockKind.warmUp:
      return const Color(0xFF38BDF8);
    case DailyRoutineBlockKind.scale:
      return FretPulseColors.amber;
    case DailyRoutineBlockKind.interleaved:
      return FretPulseColors.emerald;
    case DailyRoutineBlockKind.agility:
      return const Color(0xFFC084FC);
    case DailyRoutineBlockKind.recall:
      return const Color(0xFF60A5FA);
    case DailyRoutineBlockKind.breakRest:
      return FretPulseColors.border;
  }
}

/// Quiet, evidence-grounded info modal explaining why short interleaved blocks
/// and brief resets are suggested (never preachy or hype-driven).
Future<void> showWhyThisStructureModal(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: FretPulseColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text(
        'Why This Structure Works',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w900,
          color: FretPulseColors.textPrimary,
        ),
      ),
      content: const SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Short, varied blocks',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: FretPulseColors.amberGlow,
              ),
            ),
            SizedBox(height: 3),
            Text(
              'Rotating between warm-ups, a primary scale, and a contrasting shape '
              'asks your brain to recall each pattern fresh instead of running on '
              'autopilot (interleaved practice — Carter & Grahn, 2016).',
              style: TextStyle(
                fontSize: 12,
                color: FretPulseColors.textSecondary,
                height: 1.4,
              ),
            ),
            SizedBox(height: 12),
            Text(
              'Brief 30-second resets',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: FretPulseColors.emerald,
              ),
            ),
            SizedBox(height: 3),
            Text(
              'Micro-breaks give your hands and eyes a quick tension check while '
              'supporting early motor memory consolidation (Bönstrup et al., 2019).',
              style: TextStyle(
                fontSize: 12,
                color: FretPulseColors.textSecondary,
                height: 1.4,
              ),
            ),
            SizedBox(height: 12),
            Text(
              'These are only gentle suggestions — toggle breaks off, swap any '
              'block, stay longer, or skip ahead whenever you like.',
              style: TextStyle(
                fontSize: 11.5,
                color: FretPulseColors.textMuted,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

/// Full-freedom Swap Block sheet: all 6 warm-up drills + all 17 scales × 12 keys × L1/L2/L3.
Future<DailyRoutineBlock?> showSwapBlockSheet(
  BuildContext context, {
  required DailyRoutineBlock currentBlock,
  required int maxFret,
  Etude? curatedCMajorOdyssey,
}) async {
  var showScales = !currentBlock.kind.isDrill;
  var selectedRootPc = currentBlock.rootPitchClass ?? 0;
  var selectedLevel = currentBlock.level.clamp(1, 3);
  var query = '';

  return showModalBottomSheet<DailyRoutineBlock>(
    context: context,
    isScrollControlled: true,
    backgroundColor: FretPulseColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final q = query.trim().toLowerCase();
        final filteredScales = ScaleDefinition.catalog.where((s) {
          if (q.isEmpty) return true;
          return s.westernName.toLowerCase().contains(q) ||
              (s.thaatName?.toLowerCase().contains(q) ?? false) ||
              (s.thaatDevanagari?.contains(query.trim()) ?? false) ||
              s.mood.toLowerCase().contains(q);
        }).toList();

        return SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).height * 0.82,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Swap: ${currentBlock.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: FretPulseColors.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded, size: 20),
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 36,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('Scales (17)')),
                      ButtonSegment(value: false, label: Text('Warm-Ups (6)')),
                    ],
                    selected: {showScales},
                    onSelectionChanged: (s) =>
                        setSheet(() => showScales = s.first),
                  ),
                  const SizedBox(height: 8),
                  if (showScales) ...[
                    // Key selector row
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: RootKey.all.map((rk) {
                          final selected = rk.pitchClass == selectedRootPc;
                          return Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: ChoiceChip(
                              label: Text(
                                rk.label,
                                style: TextStyle(
                                  fontSize: 11,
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
                              onSelected: (_) => setSheet(
                                () => selectedRootPc = rk.pitchClass,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 6),
                    // Level selector
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 1, label: Text('L1')),
                        ButtonSegment(value: 2, label: Text('L2')),
                        ButtonSegment(value: 3, label: Text('L3')),
                      ],
                      selected: {selectedLevel},
                      onSelectionChanged: (s) =>
                          setSheet(() => selectedLevel = s.first),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      onChanged: (v) => setSheet(() => query = v),
                      decoration: InputDecoration(
                        hintText: 'Search scale or thaat...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        isDense: true,
                        filled: true,
                        fillColor: FretPulseColors.background,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide:
                              const BorderSide(color: FretPulseColors.border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.separated(
                        itemCount: filteredScales.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (ctx, i) {
                          final s = filteredScales[i];
                          return Material(
                            color: FretPulseColors.background,
                            borderRadius: BorderRadius.circular(12),
                            child: ListTile(
                              dense: true,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: const BorderSide(
                                  color: FretPulseColors.border,
                                ),
                              ),
                              title: Text(
                                '${RootKey.byPitchClass(selectedRootPc).label} '
                                '${s.displayName(ScaleLabelMode.both)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: FretPulseColors.textPrimary,
                                ),
                              ),
                              subtitle: Text(
                                s.mood,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: FretPulseColors.textSecondary,
                                ),
                              ),
                              onTap: () {
                                final block =
                                    DailyRoutineBuilder.buildScaleBlock(
                                  rootPitchClass: selectedRootPc,
                                  scale: s,
                                  level: selectedLevel,
                                  maxFret: maxFret,
                                  durationSeconds: currentBlock.durationSeconds,
                                  kind: currentBlock.kind.isDrill
                                      ? DailyRoutineBlockKind.scale
                                      : currentBlock.kind,
                                  isPinned: currentBlock.isPinned,
                                  curatedCMajorOdyssey: curatedCMajorOdyssey,
                                );
                                Navigator.of(ctx).pop(block);
                              },
                            ),
                          );
                        },
                      ),
                    ),
                  ] else ...[
                    Expanded(
                      child: ListView.separated(
                        itemCount: WarmupGenerator.catalog.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (ctx, i) {
                          final d = WarmupGenerator.catalog[i];
                          return Material(
                            color: FretPulseColors.background,
                            borderRadius: BorderRadius.circular(12),
                            child: ListTile(
                              dense: true,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: const BorderSide(
                                  color: FretPulseColors.border,
                                ),
                              ),
                              title: Text(
                                '${d.title} (${d.patternLabel})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: FretPulseColors.textPrimary,
                                ),
                              ),
                              subtitle: Text(
                                d.focusCue,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: FretPulseColors.textSecondary,
                                ),
                              ),
                              onTap: () {
                                final block =
                                    DailyRoutineBuilder.buildDrillBlock(
                                  drillId: d.id,
                                  maxFret: maxFret,
                                  durationSeconds: currentBlock.durationSeconds,
                                  kind: currentBlock.kind.isDrill
                                      ? currentBlock.kind
                                      : DailyRoutineBlockKind.warmUp,
                                  isPinned: currentBlock.isPinned,
                                );
                                Navigator.of(ctx).pop(block);
                              },
                            ),
                          );
                        },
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
  );
}

/// Interactive Preview Sheet for `Daily Session Builder` (`10 min | 20 min | 30 min`).
Future<DailyRoutinePlan?> showDailySessionPreviewSheet(
  BuildContext context, {
  required DailyRoutineDuration duration,
  required int initialRootPitchClass,
  required ScaleDefinition initialScale,
  required int initialTier,
  required int maxFret,
  required List<DailySessionHistoryEntry> history,
  Etude? curatedCMajorOdyssey,
}) async {
  var plan = DailyRoutineBuilder.build(
    duration: duration,
    rootPitchClass: initialRootPitchClass,
    scale: initialScale,
    maxFret: maxFret,
    tier: initialTier,
    breaksEnabled: true,
    curatedCMajorOdyssey: curatedCMajorOdyssey,
    history: history,
  );
  var shuffleSeed = 1;

  return showModalBottomSheet<DailyRoutinePlan>(
    context: context,
    isScrollControlled: true,
    backgroundColor: FretPulseColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final totalSec = plan.totalSeconds;
        final workBlocks = plan.workBlocks;

        return SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).height * 0.88,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header row: title + live duration chip + quiet ? button
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Daily Session Builder',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: FretPulseColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: FretPulseColors.emeraldDim,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color:
                                FretPulseColors.emerald.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Text(
                          formatSessionSeconds(totalSec),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: FretPulseColors.emerald,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => showWhyThisStructureModal(ctx),
                        icon: const Icon(
                          Icons.help_outline_rounded,
                          size: 20,
                          color: FretPulseColors.textSecondary,
                        ),
                        tooltip: 'Why This Structure Works',
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 36,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // Controls row: L1|L2|L3 tier + Breaks: 30s|Off
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 1, label: Text('L1')),
                          ButtonSegment(value: 2, label: Text('L2')),
                          ButtonSegment(value: 3, label: Text('L3')),
                        ],
                        selected: {plan.tier},
                        style: SegmentedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onSelectionChanged: (s) {
                          final nextTier = s.first;
                          setSheet(() {
                            plan = DailyRoutineBuilder.build(
                              duration: plan.duration,
                              rootPitchClass: initialRootPitchClass,
                              scale: initialScale,
                              maxFret: maxFret,
                              tier: nextTier,
                              breaksEnabled: plan.breaksEnabled,
                              curatedCMajorOdyssey: curatedCMajorOdyssey,
                              history: history,
                            );
                          });
                        },
                      ),
                      FilterChip(
                        label: Text(
                          plan.breaksEnabled ? 'Breaks: 30s' : 'Breaks: Off',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: plan.breaksEnabled
                                ? FretPulseColors.emerald
                                : FretPulseColors.textSecondary,
                          ),
                        ),
                        selected: plan.breaksEnabled,
                        showCheckmark: false,
                        selectedColor: FretPulseColors.emeraldDim,
                        backgroundColor: FretPulseColors.background,
                        side: BorderSide(
                          color: plan.breaksEnabled
                              ? FretPulseColors.emerald
                              : FretPulseColors.border,
                        ),
                        visualDensity: VisualDensity.compact,
                        onSelected: (val) => setSheet(() {
                          plan = DailyRoutineBuilder.withBreaksEnabled(
                            plan,
                            val,
                          );
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Proportional horizontal visual timeline bar
                  ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: SizedBox(
                      height: 8,
                      child: Row(
                        children: plan.blocks.map((b) {
                          return Expanded(
                            flex: b.durationSeconds.clamp(10, 600),
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 0.6),
                              color: _colorForBlockKind(b.kind),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${workBlocks.length} blocks · '
                    '${plan.breaksEnabled ? '${plan.breakCount} × 30s resets' : 'No breaks'}',
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: FretPulseColors.textSecondary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Scannable list of blocks + slim break dividers
                  Expanded(
                    child: ListView.builder(
                      itemCount: plan.blocks.length,
                      itemBuilder: (ctx, i) {
                        final b = plan.blocks[i];
                        if (b.isBreak) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 4),
                            child: Text(
                              '··· 30s reset ···',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: FretPulseColors.textMuted,
                              ),
                            ),
                          );
                        }
                        final workNum = plan.workNumberForIndex(i) ?? (i + 1);
                        final accent = _colorForBlockKind(b.kind);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: FretPulseColors.background,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: b.isPinned
                                  ? FretPulseColors.amber.withValues(alpha: 0.7)
                                  : FretPulseColors.border,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Container(
                                width: 4,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: accent,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '$workNum. ${b.label}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: FretPulseColors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      '${formatSessionSeconds(b.durationSeconds)} · ${b.whyCue}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: FretPulseColors.textSecondary,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () => setSheet(() {
                                  plan = DailyRoutineBuilder.togglePin(plan, i);
                                }),
                                icon: Icon(
                                  b.isPinned
                                      ? Icons.push_pin_rounded
                                      : Icons.push_pin_outlined,
                                  size: 18,
                                  color: b.isPinned
                                      ? FretPulseColors.amber
                                      : FretPulseColors.textMuted,
                                ),
                                tooltip: b.isPinned ? 'Unpin block' : 'Pin block',
                                constraints: const BoxConstraints(
                                  minWidth: 34,
                                  minHeight: 34,
                                ),
                                padding: EdgeInsets.zero,
                              ),
                              IconButton(
                                onPressed: () async {
                                  final replaced = await showSwapBlockSheet(
                                    ctx,
                                    currentBlock: b,
                                    maxFret: maxFret,
                                    curatedCMajorOdyssey: curatedCMajorOdyssey,
                                  );
                                  if (replaced != null) {
                                    setSheet(() {
                                      plan = DailyRoutineBuilder.replaceBlock(
                                        plan,
                                        i,
                                        replaced,
                                      );
                                    });
                                  }
                                },
                                icon: const Icon(
                                  Icons.swap_horiz_rounded,
                                  size: 19,
                                  color: FretPulseColors.amberGlow,
                                ),
                                tooltip: 'Swap block',
                                constraints: const BoxConstraints(
                                  minWidth: 34,
                                  minHeight: 34,
                                ),
                                padding: EdgeInsets.zero,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Bottom action row: Shuffle (unlocked only) + Start Session
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => setSheet(() {
                          plan = DailyRoutineBuilder.shuffleUnlocked(
                            plan,
                            curatedCMajorOdyssey: curatedCMajorOdyssey,
                            seed: shuffleSeed++,
                          );
                        }),
                        icon: const Icon(Icons.shuffle_rounded, size: 17),
                        label: const Text('Shuffle'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: FretPulseColors.textPrimary,
                          side: const BorderSide(color: FretPulseColors.border),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => Navigator.of(ctx).pop(plan),
                          icon: const Icon(Icons.screen_rotation_rounded, size: 18),
                          label: const Text(
                            'Start Session (Landscape)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w900),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: FretPulseColors.emerald,
                            foregroundColor: const Color(0xFF0A0C0F),
                            padding: const EdgeInsets.symmetric(vertical: 12),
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
      },
    ),
  );
}
