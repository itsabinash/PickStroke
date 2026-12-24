import 'package:material_ui/material_ui.dart';

import '../models/metronome_models.dart';
import '../models/strum_pattern.dart';

Future<StrumPattern?> showCreateCustomStrumDialog(
  BuildContext context, {
  required TimeSignature timeSignature,
}) {
  return showModalBottomSheet<StrumPattern>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF1C1F26),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _CustomStrumSheet(timeSignature: timeSignature),
  );
}

class _CustomStrumSheet extends StatefulWidget {
  final TimeSignature timeSignature;

  const _CustomStrumSheet({required this.timeSignature});

  @override
  State<_CustomStrumSheet> createState() => _CustomStrumSheetState();
}

class _CustomStrumSheetState extends State<_CustomStrumSheet> {
  static const Color _bg = Color(0xFF121417);
  static const Color _amber = Color(0xFFF5A623);
  static const Color _emerald = Color(0xFF2ECC71);
  static const Color _border = Color(0xFF2A323F);

  final TextEditingController _nameController = TextEditingController();
  late StrumGrid _grid;
  late List<StrumStroke> _strokes;

  @override
  void initState() {
    super.initState();
    if (widget.timeSignature == const TimeSignature(6, 8)) {
      _grid = StrumGrid.sixSlot;
    } else if (widget.timeSignature == const TimeSignature(7, 8)) {
      _grid = StrumGrid.sevenSlot;
    } else if (widget.timeSignature == const TimeSignature(10, 8)) {
      _grid = StrumGrid.tenSlot;
    } else {
      _grid = StrumGrid.eighth;
    }
    _initStrokes();
  }

  void _initStrokes() {
    final counts = StrumPattern.defaultCounts(widget.timeSignature, _grid);
    _strokes = List<StrumStroke>.generate(
      counts.length,
      (i) => i == 0 ? StrumStroke.down : StrumStroke.rest,
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _setGrid(StrumGrid grid) {
    if (_grid == grid) return;
    setState(() {
      _grid = grid;
      _initStrokes();
    });
  }

  void _save() {
    final name = _nameController.text.trim().isEmpty
        ? 'Custom ${widget.timeSignature.label} Pattern'
        : _nameController.text.trim();
    final counts = StrumPattern.defaultCounts(widget.timeSignature, _grid);
    final pattern = StrumPattern(
      id: 'custom_strum_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      beatsPerMeasure: widget.timeSignature.beats,
      beatUnit: widget.timeSignature.unit,
      grid: _grid,
      strokes: _strokes.map((s) => s.code).toList(),
      counts: counts,
      isBuiltIn: false,
      accentIndices: widget.timeSignature == const TimeSignature(6, 8)
          ? const [0, 3]
          : (widget.timeSignature == const TimeSignature(7, 8)
              ? const [0, 3, 5]
              : (widget.timeSignature == const TimeSignature(10, 8)
                  ? const [0, 2, 5, 7]
                  : const [0])),
    );
    Navigator.of(context).pop(pattern);
  }

  @override
  Widget build(BuildContext context) {
    final counts = StrumPattern.defaultCounts(widget.timeSignature, _grid);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final supports16th = widget.timeSignature.beats <= 4 &&
        widget.timeSignature != const TimeSignature(6, 8);

    return Padding(
      padding: EdgeInsets.fromLTRB(18, 14, 18, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Create Custom Pattern (${widget.timeSignature.label})',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Tap any slot to cycle: D (↓) → U (↑) → x (✕) → - (·)',
            style: TextStyle(fontSize: 12, color: Color(0xFF9AA4B2)),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _nameController,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Pattern name (e.g., My Acoustic Groove)',
              hintStyle: const TextStyle(color: Color(0xFF5A6577)),
              filled: true,
              fillColor: _bg,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _amber),
              ),
            ),
          ),
          if (supports16th) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                _gridButton('8th-Note Grid', _grid == StrumGrid.eighth,
                    () => _setGrid(StrumGrid.eighth)),
                const SizedBox(width: 8),
                _gridButton('16th-Note Grid', _grid == StrumGrid.sixteenth,
                    () => _setGrid(StrumGrid.sixteenth)),
              ],
            ),
          ],
          const SizedBox(height: 14),
          if (_grid == StrumGrid.sixteenth)
            _buildSixteenthEditor(counts)
          else
            _buildSingleRowEditor(counts),
          const SizedBox(height: 18),
          SizedBox(
            height: 50,
            child: FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.check_rounded),
              label: const Text(
                'Save Pattern',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: _amber,
                foregroundColor: const Color(0xFF1A1100),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _gridButton(String label, bool selected, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? _amber.withValues(alpha: 0.2) : _bg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? _amber : _border),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: selected ? _amber : const Color(0xFF9AA4B2),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSingleRowEditor(List<String> counts) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: List.generate(_strokes.length, (i) {
          return Expanded(
            child: _slotButton(i, counts[i], compact: false),
          );
        }),
      ),
    );
  }

  Widget _buildSixteenthEditor(List<String> counts) {
    final beatCount = widget.timeSignature.beats;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          for (var row = 0; row < (beatCount / 2).ceil(); row++)
            Padding(
              padding: EdgeInsets.only(top: row == 0 ? 0 : 8),
              child: Row(
                children: [
                  for (var b = row * 2;
                      b < (row * 2 + 2) && b < beatCount;
                      b++) ...[
                    if (b > row * 2) const SizedBox(width: 8),
                    Expanded(
                      child: Row(
                        children: [
                          for (var s = 0; s < 4; s++)
                            Expanded(
                              child: _slotButton(
                                b * 4 + s,
                                counts[b * 4 + s],
                                compact: true,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _slotButton(int index, String countLabel, {required bool compact}) {
    final stroke = _strokes[index];
    final isRest = stroke == StrumStroke.rest;
    final color = stroke == StrumStroke.chuck
        ? _emerald
        : (isRest ? const Color(0xFF4B5563) : _amber);

    return GestureDetector(
      onTap: () => setState(() => _strokes[index] = _strokes[index].next()),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: EdgeInsets.symmetric(vertical: compact ? 8 : 10),
        decoration: BoxDecoration(
          color: isRest
              ? const Color(0xFF171A20)
              : color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isRest ? _border : color.withValues(alpha: 0.7),
          ),
        ),
        child: Column(
          children: [
            Text(
              stroke.symbol,
              style: TextStyle(
                fontSize: compact ? 15 : 18,
                fontWeight: FontWeight.w900,
                color: color,
                height: 1.0,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              countLabel,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: isRest ? const Color(0xFF5A6577) : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
