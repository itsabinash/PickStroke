import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/metronome_models.dart';
import '../models/strum_pattern.dart';
import '../providers/metronome_provider.dart';
import '../theme/fretpulse_theme.dart';
import 'custom_strum_dialog.dart';
import 'stroke_pattern_text.dart';

class StrumGuideCard extends StatelessWidget {
  final bool compact;

  const StrumGuideCard({super.key, this.compact = false});

  static const Color _cardBg = Color(0xFF1C1F26);
  static const Color _innerBg = Color(0xFF121417);
  static const Color _amber = Color(0xFFF5A623);
  static const Color _emerald = Color(0xFF2ECC71);
  static const Color _border = Color(0xFF2A323F);

  Future<void> _openPatternPicker(
    BuildContext context,
    MetronomeProvider metro,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _PatternPickerSheet(metro: metro),
    );
  }

  @override
  Widget build(BuildContext context) {
    final metro = context.watch<MetronomeProvider>();
    final enabled = metro.strumGuideEnabled;
    final activePattern = metro.selectedStrumPattern;
    final patternDisplayName = activePattern != null
        ? (StrumPattern.nameById(activePattern.id) ?? activePattern.name)
        : 'Select Pattern';
    final activeSlot = metro.isPlaying && !metro.inCountIn
        ? metro.currentStrumSlot
        : -1;

    return Container(
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: enabled ? _amber.withValues(alpha: 0.45) : _border,
          width: enabled ? 1.2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Single sleek strip row (compact height when OFF)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
            child: Row(
              children: [
                const Icon(
                  Icons.swap_vert_rounded,
                  size: 18,
                  color: _amber,
                ),
                const SizedBox(width: 6),
                const Text(
                  'Strum',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _openPatternPicker(context, metro),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _innerBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              patternDisplayName,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 18,
                            color: _amber,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                SizedBox(
                  height: 40,
                  child: Switch(
                    value: enabled,
                    onChanged: metro.setStrumGuideEnabled,
                    activeThumbColor: _amber,
                    activeTrackColor: _amber.withValues(alpha: 0.35),
                    inactiveThumbColor: const Color(0xFF9AA4B2),
                    inactiveTrackColor: _innerBg,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                  ),
                ),
              ],
            ),
          ),

          if (enabled && activePattern != null) ...[
            const Divider(height: 1, color: _border),
            Padding(
              padding: EdgeInsets.fromLTRB(
                8,
                compact ? 6 : 8,
                8,
                compact ? 6 : 8,
              ),
              child: activePattern.isSixteenth
                  ? _buildSixteenthGrid(activePattern, activeSlot)
                  : _buildLinearGrid(activePattern, activeSlot),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLinearGrid(StrumPattern pattern, int activeSlot) {
    final useCompact = compact || pattern.totalSlots >= 8;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: useCompact ? 3 : 6, vertical: 6),
      decoration: BoxDecoration(
        color: _innerBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: List.generate(pattern.totalSlots, (index) {
          return Expanded(
            child: _StrumSlotTile(
              stroke: StrumStroke.fromCode(pattern.strokes[index]),
              countLabel: pattern.counts[index],
              isActive: index == activeSlot,
              isAccent: pattern.accentIndices.contains(index),
              compact: useCompact,
            ),
          );
        }),
      ),
    );
  }

  Widget _buildSixteenthGrid(StrumPattern pattern, int activeSlot) {
    final beatCount = pattern.beatsPerMeasure;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
      decoration: BoxDecoration(
        color: _innerBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: List.generate(beatCount, (beatIdx) {
          return Expanded(
            child: Container(
              margin: EdgeInsets.only(left: beatIdx == 0 ? 0 : 2),
              padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 2),
              decoration: BoxDecoration(
                color: beatIdx.isEven
                    ? Colors.white.withValues(alpha: 0.025)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: beatIdx == 0
                    ? null
                    : const Border(left: BorderSide(color: _border, width: 1)),
              ),
              child: Row(
                children: List.generate(4, (sub) {
                  final slotIndex = beatIdx * 4 + sub;
                  if (slotIndex >= pattern.totalSlots) {
                    return const SizedBox.shrink();
                  }
                  return Expanded(
                    child: _StrumSlotTile(
                      stroke: StrumStroke.fromCode(pattern.strokes[slotIndex]),
                      countLabel: pattern.counts[slotIndex],
                      isActive: slotIndex == activeSlot,
                      isAccent: pattern.accentIndices.contains(slotIndex),
                      compact: true,
                    ),
                  );
                }),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _PatternPickerSheet extends StatefulWidget {
  final MetronomeProvider metro;

  const _PatternPickerSheet({required this.metro});

  @override
  State<_PatternPickerSheet> createState() => _PatternPickerSheetState();
}

enum _PatternFilter {
  all('All'),
  m44('4/4'),
  m34('3/4'),
  m68('6/8'),
  m24('2/4'),
  m54('5/4'),
  m78('7/8'),
  m108('10/8'),
  custom('Custom');

  final String label;
  const _PatternFilter(this.label);

  TimeSignature? get meter => switch (this) {
        _PatternFilter.m44 => const TimeSignature(4, 4),
        _PatternFilter.m34 => const TimeSignature(3, 4),
        _PatternFilter.m68 => const TimeSignature(6, 8),
        _PatternFilter.m24 => const TimeSignature(2, 4),
        _PatternFilter.m54 => const TimeSignature(5, 4),
        _PatternFilter.m78 => const TimeSignature(7, 8),
        _PatternFilter.m108 => const TimeSignature(10, 8),
        _ => null,
      };
}

class _PatternPickerSheetState extends State<_PatternPickerSheet> {
  String _query = '';
  _PatternFilter _selectedFilter = _PatternFilter.all;

  static const List<TimeSignature> _meterOrder = [
    TimeSignature(4, 4),
    TimeSignature(3, 4),
    TimeSignature(6, 8),
    TimeSignature(2, 4),
    TimeSignature(5, 4),
    TimeSignature(7, 8),
    TimeSignature(10, 8),
  ];

  static String _sectionHeaderForMeter(TimeSignature ts) {
    return switch (ts.label) {
      '4/4' => '4/4 · Keherwa Taal (कहरवा ताल)',
      '3/4' => '3/4 · Dadra Taal (दादरा ताल)',
      '6/8' => '6/8 · Compound Ballad',
      '2/4' => '2/4 · Dhumali / March',
      '5/4' => '5/4 · Asymmetric / Half-Jhaptaal',
      '7/8' => '7/8 · Rupak Taal (रूपक ताल) & Asymmetric',
      '10/8' => '10/8 · Jhaptaal (झपताल)',
      _ => ts.label,
    };
  }

  static String _switchLabelForPattern(StrumPattern p) {
    final taal = p.taalName?.trim();
    if (taal != null && taal.isNotEmpty) {
      return 'Switched to ${p.timeSignature.label} · $taal';
    }
    return 'Switched to ${p.timeSignature.label}';
  }

  bool _matchesQuery(StrumPattern p, String q) {
    if (q.isEmpty) return true;
    final lower = q.toLowerCase();
    final name = (StrumPattern.nameById(p.id) ?? p.name).toLowerCase();
    if (name.contains(lower) ||
        p.gridLabel.toLowerCase().contains(lower) ||
        p.timeSignature.label.toLowerCase().contains(lower)) {
      return true;
    }
    if ((p.taalName?.toLowerCase().contains(lower) ?? false) ||
        (p.taalHindi?.contains(q) ?? false) ||
        (p.culturalContext?.toLowerCase().contains(lower) ?? false) ||
        (p.bestFor?.toLowerCase().contains(lower) ?? false)) {
      return true;
    }
    return p.exampleSongs.any((s) => s.toLowerCase().contains(lower));
  }

  int _countForFilter(List<StrumPattern> all, _PatternFilter filter) {
    if (filter == _PatternFilter.all) return all.length;
    if (filter == _PatternFilter.custom) {
      return all.where((p) => !p.isBuiltIn).length;
    }
    final meter = filter.meter;
    return all.where((p) => p.isBuiltIn && p.timeSignature == meter).length;
  }

  @override
  Widget build(BuildContext context) {
    final metro = widget.metro;
    final allPatterns = metro.allStrumPatterns;
    final activeMeter = metro.timeSignature;
    final trimmedQuery = _query.trim();

    final filtered = allPatterns.where((p) {
      if (_selectedFilter == _PatternFilter.custom) {
        if (p.isBuiltIn) return false;
      } else if (_selectedFilter.meter != null) {
        if (!p.isBuiltIn || p.timeSignature != _selectedFilter.meter) {
          return false;
        }
      }
      return _matchesQuery(p, trimmedQuery);
    }).toList();

    final listChildren = <Widget>[];
    if (_selectedFilter == _PatternFilter.all) {
      // Put active metronome meter FIRST, then the rest in canonical order.
      final orderedMeters = <TimeSignature>[
        activeMeter,
        ..._meterOrder.where((m) => m != activeMeter),
      ];
      for (final meter in orderedMeters) {
        final group = filtered
            .where((p) => p.isBuiltIn && p.timeSignature == meter)
            .toList();
        if (group.isEmpty) continue;
        final isActive = meter == activeMeter;
        listChildren.add(
          _groupHeader(
            _sectionHeaderForMeter(meter),
            highlight: isActive,
            badge: isActive ? 'ACTIVE' : null,
          ),
        );
        listChildren.addAll(
          group.map((p) => _patternTile(context, metro, p, activeMeter)),
        );
      }
      final customGroup = filtered.where((p) => !p.isBuiltIn).toList();
      if (customGroup.isNotEmpty) {
        listChildren.add(_groupHeader('Custom Patterns'));
        listChildren.addAll(
          customGroup.map((p) => _patternTile(context, metro, p, activeMeter)),
        );
      }
    } else if (_selectedFilter == _PatternFilter.custom) {
      if (filtered.isNotEmpty) {
        listChildren.add(_groupHeader('Custom Patterns'));
        listChildren.addAll(
          filtered.map((p) => _patternTile(context, metro, p, activeMeter)),
        );
      }
    } else {
      final meter = _selectedFilter.meter!;
      if (filtered.isNotEmpty) {
        listChildren.add(
          _groupHeader(
            _sectionHeaderForMeter(meter),
            highlight: meter == activeMeter,
            badge: meter == activeMeter ? 'ACTIVE' : null,
          ),
        );
        listChildren.addAll(
          filtered.map((p) => _patternTile(context, metro, p, activeMeter)),
        );
      }
    }

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.78,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: StrumGuideCard._border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Strum Patterns',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final created = await showCreateCustomStrumDialog(
                      context,
                      timeSignature: metro.timeSignature,
                    );
                    if (created != null) {
                      await metro.addCustomStrumPattern(created);
                      if (context.mounted) Navigator.of(context).pop();
                    }
                  },
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Custom'),
                  style: TextButton.styleFrom(
                    foregroundColor: StrumGuideCard._emerald,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              onChanged: (v) => setState(() => _query = v),
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: Color(0xFF9AA4B2),
                ),
                hintText: 'Search pattern, taal (कहरवा), or song...',
                hintStyle: const TextStyle(
                  color: Color(0xFF5A6577),
                  fontSize: 12,
                ),
                isDense: true,
                filled: true,
                fillColor: StrumGuideCard._innerBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: StrumGuideCard._border),
                ),
              ),
            ),
            const SizedBox(height: 8),
            // Horizontal meter filter chips (defaults to All)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _PatternFilter.values.map((filter) {
                  final selected = filter == _selectedFilter;
                  final count = _countForFilter(allPatterns, filter);
                  final label = filter == _PatternFilter.all
                      ? 'All ($count)'
                      : filter.label;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(
                        label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: selected
                              ? const Color(0xFF1A1100)
                              : const Color(0xFFD1D5DB),
                        ),
                      ),
                      selected: selected,
                      selectedColor: StrumGuideCard._amber,
                      backgroundColor: StrumGuideCard._innerBg,
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) =>
                          setState(() => _selectedFilter = filter),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 6),
            const StrokeLegendStrip(),
            const SizedBox(height: 8),
            Expanded(
              child: listChildren.isNotEmpty
                  ? ListView(children: listChildren)
                  : const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          'No matching patterns. Tap "+ Custom" to create one!',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Color(0xFF9AA4B2)),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _groupHeader(String label, {bool highlight = false, String? badge}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
      child: Row(
        children: [
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
                color: highlight
                    ? StrumGuideCard._emerald
                    : StrumGuideCard._amber,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (badge != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: StrumGuideCard._emerald.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: StrumGuideCard._emerald.withValues(alpha: 0.5),
                ),
              ),
              child: Text(
                badge,
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  color: StrumGuideCard._emerald,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _patternTile(
    BuildContext context,
    MetronomeProvider metro,
    StrumPattern pattern,
    TimeSignature activeMeter,
  ) {
    final selected = metro.selectedStrumPattern?.id == pattern.id;
    final displayName = StrumPattern.nameById(pattern.id) ?? pattern.name;
    final switchesMeter = pattern.timeSignature != activeMeter;
    final badgeText =
        switchesMeter ? pattern.timeSignature.label : pattern.gridLabel;
    final feelLine = pattern.isBuiltIn
        ? (pattern.bestFor?.trim() ?? '')
        : '${pattern.gridLabel} · Custom';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected
            ? FretPulseColors.amber.withValues(alpha: 0.12)
            : FretPulseColors.background,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            final messenger = ScaffoldMessenger.of(context);
            final didSwitch = pattern.timeSignature != metro.timeSignature;
            if (didSwitch) {
              metro.setTimeSignature(pattern.timeSignature);
            }
            metro.selectStrumPattern(pattern.id);
            metro.setStrumGuideEnabled(true);
            Navigator.of(context).pop();
            if (didSwitch) {
              messenger.showSnackBar(
                SnackBar(
                  content: Text(_switchLabelForPattern(pattern)),
                  duration: const Duration(seconds: 2),
                ),
              );
            }
          },
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected
                    ? FretPulseColors.amber
                    : FretPulseColors.border,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Row 1: Header (Title + compact badge + optional selected/delete icon)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        displayName,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: FretPulseColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: FretPulseColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: FretPulseColors.border),
                      ),
                      child: Text(
                        badgeText,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: FretPulseColors.textSecondary,
                        ),
                      ),
                    ),
                    if (!pattern.isBuiltIn)
                      IconButton(
                        onPressed: () async {
                          await metro.deleteCustomStrumPattern(pattern.id);
                          if (mounted) setState(() {});
                        },
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 19,
                          color: FretPulseColors.sharpRed,
                        ),
                        tooltip: 'Delete custom pattern',
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 34,
                          minHeight: 34,
                        ),
                        padding: EdgeInsets.zero,
                      )
                    else if (selected) ...[
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 17,
                        color: FretPulseColors.amber,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                // Row 2: Hero color-coded stroke notation (shared renderer!)
                PatternStrokeRow(pattern: pattern),
                // Row 3: Concise 1-line tone / feel cue
                if (feelLine.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    feelLine,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: FretPulseColors.textSecondary,
                      height: 1.25,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                // Row 4: Optional song examples (omitted completely when empty)
                if (pattern.exampleSongs.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const Icon(
                        Icons.music_note_rounded,
                        size: 12,
                        color: FretPulseColors.textMuted,
                      ),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          pattern.exampleSongs.join(' · '),
                          style: const TextStyle(
                            fontSize: 11,
                            color: FretPulseColors.textMuted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StrumSlotTile extends StatelessWidget {
  final StrumStroke stroke;
  final String countLabel;
  final bool isActive;
  final bool isAccent;
  final bool compact;

  const _StrumSlotTile({
    required this.stroke,
    required this.countLabel,
    required this.isActive,
    required this.isAccent,
    required this.compact,
  });

  static const Color _amber = Color(0xFFF5A623);
  static const Color _emerald = Color(0xFF2ECC71);
  static const Color _border = Color(0xFF2A323F);

  @override
  Widget build(BuildContext context) {
    final isRest = stroke == StrumStroke.rest;

    final Color fgColor;
    final Color bgColor;
    final Color borderColor;

    if (isActive) {
      fgColor = const Color(0xFF1A1100);
      bgColor = _amber;
      borderColor = const Color(0xFFFFD07A);
    } else if (isRest) {
      fgColor = const Color(0xFF475060);
      bgColor = Colors.transparent;
      borderColor = Colors.transparent;
    } else if (stroke == StrumStroke.chuck) {
      fgColor = _emerald;
      bgColor = _emerald.withValues(alpha: 0.14);
      borderColor = _emerald.withValues(alpha: 0.45);
    } else {
      fgColor = isAccent ? _emerald : Colors.white;
      bgColor = isAccent
          ? _emerald.withValues(alpha: 0.12)
          : _amber.withValues(alpha: 0.12);
      borderColor = isAccent ? _emerald.withValues(alpha: 0.45) : _border;
    }

    // Fixed outer height ensures zero layout shift / screen shake during playback.
    return SizedBox(
      height: compact ? 44 : 50,
      child: AnimatedScale(
        scale: isActive ? 1.07 : 1.0,
        duration: const Duration(milliseconds: 60),
        curve: Curves.easeOut,
        child: Container(
          margin: EdgeInsets.symmetric(horizontal: compact ? 0.5 : 1.5),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(compact ? 6 : 9),
            border: Border.all(
              color: borderColor,
              width: isActive ? 1.5 : 1,
            ),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: _amber.withValues(alpha: 0.6),
                      blurRadius: 10,
                      spreadRadius: 0.5,
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                stroke.symbol,
                style: TextStyle(
                  fontSize: compact ? 13 : 18,
                  fontWeight: FontWeight.w900,
                  color: fgColor,
                  height: 1.05,
                ),
              ),
              SizedBox(height: compact ? 1 : 2),
              Text(
                countLabel,
                style: TextStyle(
                  fontSize: compact ? 9 : 10,
                  fontWeight: isActive || (!isRest && isAccent)
                      ? FontWeight.w900
                      : FontWeight.w700,
                  color: isActive
                      ? const Color(0xFF1A1100)
                      : (isRest
                          ? const Color(0xFF475060)
                          : (isAccent ? _emerald : const Color(0xFFD1D5DB))),
                  height: 1.0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
