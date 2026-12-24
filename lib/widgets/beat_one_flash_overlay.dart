import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/metronome_provider.dart';
import '../theme/fretpulse_theme.dart';

/// Isolated, non-interactive edge/border glow pulse fired strictly on Beat 1.
///
/// Uses `IgnorePointer` + a fixed-bounds `Positioned.fill` container so it
/// causes zero layout shift and never triggers rebuilds of sibling widgets.
class BeatOneFlashOverlay extends StatefulWidget {
  final Color color;

  const BeatOneFlashOverlay({
    super.key,
    this.color = FretPulseColors.amber,
  });

  @override
  State<BeatOneFlashOverlay> createState() => _BeatOneFlashOverlayState();
}

class _BeatOneFlashOverlayState extends State<BeatOneFlashOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  int _lastSeenCue = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
    );
    _opacity = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _triggerPulse() {
    _controller.value = 1.0;
    _controller.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final (cueCounter, enabled) = context.select<MetronomeProvider, (int, bool)>(
      (m) => (m.beatOneCueCounter, m.beatOneFlashEnabled),
    );

    if (enabled && cueCounter != _lastSeenCue) {
      _lastSeenCue = cueCounter;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _triggerPulse();
      });
    } else if (!enabled) {
      _lastSeenCue = cueCounter;
    }

    if (!enabled) return const SizedBox.shrink();

    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _opacity,
          builder: (context, _) {
            final v = _opacity.value;
            if (v <= 0.01) return const SizedBox.shrink();
            return DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(
                  color: widget.color.withValues(alpha: 0.72 * v),
                  width: 3.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: widget.color.withValues(alpha: 0.28 * v),
                    blurRadius: 18,
                    spreadRadius: 2,
                    blurStyle: BlurStyle.inner,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
