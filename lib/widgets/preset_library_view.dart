import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/api_config.dart';
import '../models/metronome_models.dart';
import '../models/practice_preset.dart';
import '../models/strum_pattern.dart';
import '../providers/metronome_provider.dart';
import '../theme/fretpulse_theme.dart';

enum PresetFilterChip {
  all('All'),
  english('English'),
  hindi('Hindi'),
  myRoutines('My Routines'),
  meter44('4/4'),
  meter34('3/4'),
  meter68('6/8'),
  odd('Odd');

  final String label;
  const PresetFilterChip(this.label);
}

class PresetLibraryView extends StatefulWidget {
  final bool showSearchBar;
  final String externalSearchQuery;
  final ValueChanged<PracticePreset> onSelectPreset;
  final bool shrinkWrap;

  const PresetLibraryView({
    super.key,
    this.showSearchBar = true,
    this.externalSearchQuery = '',
    required this.onSelectPreset,
    this.shrinkWrap = false,
  });

  @override
  State<PresetLibraryView> createState() => _PresetLibraryViewState();
}

class _PresetLibraryViewState extends State<PresetLibraryView> {
  final TextEditingController _searchController = TextEditingController();
  String _localQuery = '';
  PresetFilterChip _filter = PresetFilterChip.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String get _effectiveQuery =>
      (widget.showSearchBar ? _localQuery : widget.externalSearchQuery).trim();

  bool _matchesFilter(PracticePreset p) {
    switch (_filter) {
      case PresetFilterChip.all:
        return true;
      case PresetFilterChip.english:
        return p.language == 'en' || p.packId == 'en_global';
      case PresetFilterChip.hindi:
        return p.language == 'hi' || p.packId == 'hi_in';
      case PresetFilterChip.myRoutines:
        return p.isCustomUserPreset;
      case PresetFilterChip.meter44:
        return p.timeSignature == const TimeSignature(4, 4);
      case PresetFilterChip.meter34:
        return p.timeSignature == const TimeSignature(3, 4);
      case PresetFilterChip.meter68:
        return p.timeSignature == const TimeSignature(6, 8);
      case PresetFilterChip.odd:
        return p.beatsPerMeasure == 5 ||
            p.beatsPerMeasure == 7 ||
            p.beatsPerMeasure == 10;
    }
  }

  bool _matchesQuery(PracticePreset p, String q) {
    if (q.isEmpty) return true;
    final lower = q.toLowerCase();
    return p.name.toLowerCase().contains(lower) ||
        (p.artist?.toLowerCase().contains(lower) ?? false) ||
        (p.movie?.toLowerCase().contains(lower) ?? false) ||
        p.displayPatternLabel.toLowerCase().contains(lower) ||
        '${p.targetBpm}'.contains(lower) ||
        p.timeSignature.label.contains(lower);
  }

  int _compareByPattern(PracticePreset a, PracticePreset b) {
    final cmp = a.displayPatternLabel
        .toLowerCase()
        .compareTo(b.displayPatternLabel.toLowerCase());
    if (cmp != 0) return cmp;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }

  List<Object> _buildDisplayItems(
    List<PracticePreset> all,
    PresetSortOption sortOption,
  ) {
    final q = _effectiveQuery;
    final filtered =
        all.where((p) => _matchesFilter(p) && _matchesQuery(p, q)).toList();

    if (sortOption == PresetSortOption.titleAZ) {
      filtered.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
      return filtered;
    }

    if (sortOption == PresetSortOption.targetBpmAsc) {
      filtered.sort((a, b) {
        final cmp = a.targetBpm.compareTo(b.targetBpm);
        if (cmp != 0) return cmp;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      return filtered;
    }

    final bundled = filtered
        .where((p) => !p.isCustomUserPreset || p.replacesPresetId != null)
        .toList()
      ..sort(_compareByPattern);
    final custom = filtered
        .where((p) => p.isCustomUserPreset && p.replacesPresetId == null)
        .toList()
      ..sort(_compareByPattern);

    final items = <Object>[];
    if (sortOption == PresetSortOption.customFirst) {
      if (custom.isNotEmpty) {
        items.add('My Custom Routines');
        items.addAll(custom);
      }
      if (bundled.isNotEmpty) {
        items.add('Song Library (${bundled.length})');
        items.addAll(bundled);
      }
    } else {
      String? lastPattern;
      for (final p in bundled) {
        final label = p.displayPatternLabel;
        if (label != lastPattern) {
          lastPattern = label;
          items.add(label);
        }
        items.add(p);
      }
      if (custom.isNotEmpty) {
        items.add('My Custom Routines');
        items.addAll(custom);
      }
    }
    return items;
  }

  Future<void> _openOverrideEditor(
    BuildContext context,
    MetronomeProvider metro,
    PracticePreset preset,
  ) async {
    final bpmCtrl = TextEditingController(text: '${preset.targetBpm}');
    String selectedPatternId =
        preset.strummingPatternId ?? StrumPattern.builtInPatterns.first.id;
    final matchingPatterns = StrumPattern.builtInPatterns
        .where((p) => p.timeSignature == preset.timeSignature)
        .toList();
    if (!matchingPatterns.any((p) => p.id == selectedPatternId) &&
        matchingPatterns.isNotEmpty) {
      selectedPatternId = matchingPatterns.first.id;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FretPulseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final isOverride = preset.replacesPresetId != null;
            final targetBundledId = preset.replacesPresetId ?? preset.id;

            return Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    preset.name,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: FretPulseColors.textPrimary,
                    ),
                  ),
                  if (preset.subtitleLabel != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      preset.subtitleLabel!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: FretPulseColors.textSecondary,
                      ),
                    ),
                  ],
                  if (preset.reviewNote != null &&
                      preset.reviewNote!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: FretPulseColors.amberDim.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: FretPulseColors.amber.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: FretPulseColors.amberGlow,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              preset.reviewNote!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: FretPulseColors.amberGlow,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  TextField(
                    controller: bpmCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                      fontFeatures: [FontFeature.tabularFigures()],
                      color: FretPulseColors.textPrimary,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Target BPM (30–300)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (matchingPatterns.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedPatternId,
                      isExpanded: true,
                      dropdownColor: FretPulseColors.surfaceElevated,
                      decoration: const InputDecoration(
                        labelText: 'Strumming Pattern',
                        border: OutlineInputBorder(),
                      ),
                      items: matchingPatterns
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
                      onChanged: (v) {
                        if (v != null) {
                          setSheetState(() => selectedPatternId = v);
                        }
                      },
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () async {
                      final bpm =
                          (int.tryParse(bpmCtrl.text.trim()) ?? preset.targetBpm)
                              .clamp(30, 300);
                      await metro.saveCompleteSongPreset(
                        title: preset.name,
                        artist: preset.artist ?? preset.movie ?? '',
                        targetBpm: bpm,
                        halfTimeBpm: preset.halfTimeBpm,
                        timeSignature: preset.timeSignature,
                        strummingPatternId: selectedPatternId,
                        strummingPatternName:
                            StrumPattern.nameById(selectedPatternId) ??
                                preset.displayPatternLabel,
                        songKey: preset.songKey,
                        chordChartText: preset.chordChartText,
                        transposeOffset: preset.transposeOffset,
                        bpmSource: BpmSource.userCustom,
                        bpmStatus: BpmStatus.verified,
                        sourceTrackId: preset.sourceTrackId,
                        replacesPresetId:
                            preset.isBuiltIn || isOverride ? targetBundledId : null,
                      );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('Save Override'),
                    style: FilledButton.styleFrom(
                      backgroundColor: FretPulseColors.amber,
                      foregroundColor: const Color(0xFF1A1100),
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                  if (isOverride) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await metro.resetBundledOverride(targetBundledId);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      },
                      icon: const Icon(Icons.restore_rounded),
                      label: const Text('Reset to Default'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: FretPulseColors.emerald,
                        side: const BorderSide(color: FretPulseColors.emerald),
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
    bpmCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final metro = context.watch<MetronomeProvider>();
    final sortOption = metro.presetSortOption;
    final hasOddMeters = metro.presets.any(
      (p) =>
          p.beatsPerMeasure == 5 ||
          p.beatsPerMeasure == 7 ||
          p.beatsPerMeasure == 10,
    );
    final availableChips = PresetFilterChip.values
        .where((c) => c != PresetFilterChip.odd || hasOddMeters)
        .toList();
    if (_filter == PresetFilterChip.odd && !hasOddMeters) {
      _filter = PresetFilterChip.all;
    }
    final displayItems = _buildDisplayItems(metro.presets, sortOption);
    final visiblePresets = displayItems.whereType<PracticePreset>().toList();
    final hasGetSongBpm =
        visiblePresets.any((p) => p.bpmSource == BpmSource.getSongBpm);

    final listContent = ListView.builder(
      shrinkWrap: widget.shrinkWrap,
      physics: widget.shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      itemCount: displayItems.length,
      itemBuilder: (context, index) {
        final item = displayItems[index];
        if (item is String) {
          final isCustomHeader = item == 'My Custom Routines';
          return Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
            child: Row(
              children: [
                Icon(
                  isCustomHeader
                      ? Icons.bookmark_rounded
                      : Icons.queue_music_rounded,
                  size: 15,
                  color: isCustomHeader
                      ? FretPulseColors.emerald
                      : FretPulseColors.amber,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    item.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.7,
                      color: isCustomHeader
                          ? FretPulseColors.emerald
                          : FretPulseColors.amber,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          );
        }

        final preset = item as PracticePreset;
        final isSelected = preset.id == metro.activePresetId;
        final canOverride =
            preset.isBuiltIn || preset.replacesPresetId != null;

        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _PresetCard(
            preset: preset,
            isSelected: isSelected,
            onTap: () => widget.onSelectPreset(preset),
            onEditOverride: canOverride
                ? () => _openOverrideEditor(context, metro, preset)
                : null,
            onDelete: preset.isCustomUserPreset && preset.replacesPresetId == null
                ? () => metro.deletePreset(preset.id)
                : null,
          ),
        );
      },
    );

    return Column(
      mainAxisSize: widget.shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showSearchBar) ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _localQuery = v),
                  style: const TextStyle(
                    color: FretPulseColors.textPrimary,
                    fontSize: 13,
                  ),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: FretPulseColors.textSecondary,
                      size: 20,
                    ),
                    suffixIcon: _localQuery.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _localQuery = '');
                            },
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: FretPulseColors.textSecondary,
                            ),
                          )
                        : null,
                    hintText: 'Search song, artist, pattern, BPM...',
                    hintStyle: const TextStyle(
                      color: FretPulseColors.textMuted,
                      fontSize: 12,
                    ),
                    filled: true,
                    fillColor: FretPulseColors.background,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: FretPulseColors.border),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _buildSortMenu(metro, sortOption),
            ],
          ),
          const SizedBox(height: 8),
        ],

        // Filter chips + Sort row
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: availableChips.map((chip) {
                    final selected = chip == _filter;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(
                          chip.label,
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
                        backgroundColor: FretPulseColors.surfaceElevated,
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => setState(() => _filter = chip),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            if (!widget.showSearchBar) ...[
              const SizedBox(width: 6),
              _buildSortMenu(metro, sortOption),
            ],
          ],
        ),
        const SizedBox(height: 6),

        if (displayItems.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Text(
                'No matching presets.',
                style: TextStyle(
                  fontSize: 13,
                  color: FretPulseColors.textSecondary,
                ),
              ),
            ),
          )
        else if (widget.shrinkWrap)
          listContent
        else
          Expanded(child: listContent),

        if (hasGetSongBpm)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: InkWell(
              onTap: () => launchUrl(
                Uri.parse(ApiConfig.getSongBpmAttributionUrl),
                mode: LaunchMode.externalApplication,
              ),
              child: const Text(
                'Tempo & Key data by GetSongBPM.com',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: FretPulseColors.textMuted,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSortMenu(MetronomeProvider metro, PresetSortOption sortOption) {
    return PopupMenuButton<PresetSortOption>(
      initialValue: sortOption,
      color: FretPulseColors.surfaceElevated,
      tooltip: 'Sort presets',
      onSelected: metro.setPresetSortOption,
      itemBuilder: (_) => PresetSortOption.values
          .map(
            (opt) => PopupMenuItem<PresetSortOption>(
              value: opt,
              child: Row(
                children: [
                  Icon(
                    opt == sortOption ? Icons.check_rounded : Icons.sort_rounded,
                    size: 18,
                    color: opt == sortOption
                        ? FretPulseColors.amber
                        : FretPulseColors.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    opt.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          opt == sortOption ? FontWeight.w800 : FontWeight.w500,
                      color: FretPulseColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
      child: Container(
        constraints: const BoxConstraints(minHeight: 40, minWidth: 48),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: FretPulseColors.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: FretPulseColors.border),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.sort_rounded, size: 17, color: FretPulseColors.amber),
            SizedBox(width: 4),
            Text(
              'Sort',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: FretPulseColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PresetCard extends StatelessWidget {
  final PracticePreset preset;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback? onEditOverride;
  final VoidCallback? onDelete;

  const _PresetCard({
    required this.preset,
    required this.isSelected,
    required this.onTap,
    this.onEditOverride,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final hasStrum = preset.isStrummingEnabled;
    final isOverridden = preset.replacesPresetId != null;

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? FretPulseColors.amberDim.withValues(alpha: 0.45)
              : FretPulseColors.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? FretPulseColors.amber : FretPulseColors.border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    preset.name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: FretPulseColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (preset.subtitleLabel != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      preset.subtitleLabel!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: FretPulseColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      _badge(
                        '${preset.targetBpm} BPM',
                        FretPulseColors.emerald,
                        FretPulseColors.emeraldDim,
                        tabular: true,
                      ),
                      _badge(
                        preset.timeSignature.label,
                        FretPulseColors.textPrimary,
                        FretPulseColors.background,
                      ),
                      _badge(
                        preset.displayPatternLabel,
                        hasStrum
                            ? FretPulseColors.amberGlow
                            : FretPulseColors.textMuted,
                        hasStrum
                            ? FretPulseColors.amberDim
                            : FretPulseColors.background,
                      ),
                      if (isOverridden)
                        _badge(
                          'Overridden',
                          FretPulseColors.flatBlue,
                          FretPulseColors.flatBlue.withValues(alpha: 0.16),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (onEditOverride != null)
              IconButton(
                onPressed: onEditOverride,
                icon: const Icon(
                  Icons.tune_rounded,
                  color: FretPulseColors.amber,
                  size: 20,
                ),
                tooltip: 'Edit & Save Override',
              ),
            if (onDelete != null)
              IconButton(
                onPressed: onDelete,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: FretPulseColors.sharpRed,
                  size: 20,
                ),
                tooltip: 'Delete preset',
              ),
          ],
        ),
      ),
    );
  }

  Widget _badge(
    String text,
    Color fg,
    Color bg, {
    bool tabular = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: fg.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: fg,
          fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
        ),
      ),
    );
  }
}
