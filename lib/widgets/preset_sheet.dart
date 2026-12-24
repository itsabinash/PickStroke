import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/metronome_models.dart';
import '../models/strum_pattern.dart';
import '../providers/metronome_provider.dart';
import '../screens/chord_practice_screen.dart';
import '../theme/fretpulse_theme.dart';
import 'preset_library_view.dart';

Future<void> showPresetSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: FretPulseColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => const _PresetSheetContent(),
  );
}

class _PresetSheetContent extends StatefulWidget {
  const _PresetSheetContent();

  @override
  State<_PresetSheetContent> createState() => _PresetSheetContentState();
}

class _PresetSheetContentState extends State<_PresetSheetContent> {
  final TextEditingController _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _saveCurrent(MetronomeProvider metro) async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    await metro.saveCurrentAsPreset(name);
    _nameController.clear();
    if (mounted) FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final metro = context.watch<MetronomeProvider>();
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final screenHeight = MediaQuery.of(context).size.height;
    final activePattern =
        metro.strumGuideEnabled ? metro.selectedStrumPattern : null;

    return SizedBox(
      height: screenHeight * 0.84,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + bottomInset),
        child: Column(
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
            const SizedBox(height: 12),
            const Text(
              'Quick Presets',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: FretPulseColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _nameController,
                    style: const TextStyle(
                      color: FretPulseColors.textPrimary,
                      fontSize: 13,
                    ),
                    decoration: InputDecoration(
                      hintText: activePattern != null
                          ? 'Save routine (+ ${StrumPattern.nameById(activePattern.id) ?? activePattern.name})...'
                          : 'Save routine (Metronome Only)...',
                      hintStyle: const TextStyle(
                        color: FretPulseColors.textMuted,
                        fontSize: 12,
                      ),
                      filled: true,
                      fillColor: FretPulseColors.background,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide:
                            const BorderSide(color: FretPulseColors.border),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => _saveCurrent(metro),
                  icon: const Icon(Icons.save_rounded, size: 17),
                  label: const Text('Save'),
                  style: FilledButton.styleFrom(
                    backgroundColor: FretPulseColors.amber,
                    foregroundColor: const Color(0xFF1A1100),
                    minimumSize: const Size(48, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: PresetLibraryView(
                showSearchBar: true,
                onSelectPreset: (preset) {
                  metro.applyPreset(preset);
                  Navigator.of(context).pop();
                  if (preset.chordChartText != null &&
                      preset.chordChartText!.trim().isNotEmpty) {
                    final matchedPattern =
                        StrumPattern.builtInPatterns.firstWhere(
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
                        chordChartText: preset.chordChartText!,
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
                          initialChordChart: preset.chordChartText!,
                          initialTranspose: preset.transposeOffset,
                          bpmSource: preset.bpmSource,
                          sourceTrackId: preset.sourceTrackId,
                        ),
                      ),
                    );
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
