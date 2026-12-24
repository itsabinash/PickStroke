import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/metronome_provider.dart';
import '../providers/tuner_provider.dart';
import 'metronome_screen.dart';
import 'song_finder_screen.dart';
import 'tuner_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Pause cleanly on background / screen lock while preserving Speed Trainer progress.
    // Intentionally ignore brief AppLifecycleState.inactive blips (notification shade, volume HUD).
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      context.read<MetronomeProvider>().handleAppLifecyclePaused();
    }
  }

  Future<void> _onTabSelected(int index) async {
    if (_selectedIndex == index) return;

    final metro = context.read<MetronomeProvider>();
    final tuner = context.read<TunerProvider>();

    setState(() => _selectedIndex = index);

    if (index == 2) {
      // Automatically pause metronome when switching to tuner so mic isn't polluted
      // while preserving Speed Trainer session progress!
      await metro.pause();
      await tuner.startListening();
    } else {
      await tuner.stopListening();
    }
  }

  @override
  Widget build(BuildContext context) {
    final metro = context.watch<MetronomeProvider>();
    if (metro.requestedTabIndex != -1) {
      final target = metro.consumeRequestedTab();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onTabSelected(target);
      });
    }

    final notice = metro.interruptionNotice;
    if (notice != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        metro.clearInterruptionNotice();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(notice)),
        );
      });
    }

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: const [
          MetronomeScreen(),
          SongFinderScreen(),
          TunerScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _onTabSelected,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.av_timer_outlined),
            selectedIcon: Icon(Icons.av_timer_rounded),
            label: 'Practice',
          ),
          NavigationDestination(
            icon: Icon(Icons.library_music_outlined),
            selectedIcon: Icon(Icons.library_music_rounded),
            label: 'Songs',
          ),
          NavigationDestination(
            icon: Icon(Icons.graphic_eq_outlined),
            selectedIcon: Icon(Icons.graphic_eq_rounded),
            label: 'Tuner',
          ),
        ],
      ),
    );
  }
}
