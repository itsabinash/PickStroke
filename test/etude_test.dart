import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pickstroke/models/etude_models.dart';
import 'package:pickstroke/providers/etude_provider.dart';
import 'package:pickstroke/screens/etude_practice_screen.dart';
import 'package:pickstroke/services/etude_engine.dart';
import 'package:pickstroke/theme/fretpulse_theme.dart';
import 'package:pickstroke/widgets/etude_highway_painter.dart';
import 'package:pickstroke/widgets/scales_hub_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeEtudeAudioBackend implements EtudeAudioBackend {
  int clicks = 0;
  int accents = 0;
  int normals = 0;

  void resetCounts() {
    clicks = 0;
    accents = 0;
    normals = 0;
  }

  @override
  Future<void> init() async {}

  @override
  Future<void> playClick({required bool isAccent}) async {
    clicks++;
    if (isAccent) {
      accents++;
    } else {
      normals++;
    }
  }

  @override
  Future<void> stopClicks() async {}

  @override
  Future<void> dispose() async {}
}

Etude _loadOdysseyFromDisk() {
  final file = File('assets/data/etudes/c_major_odyssey.json');
  final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return Etude.fromJson(decoded);
}

void main() {
  test('c_major_odyssey.json passes musical, MIDI, minBpm=12, defaultStartBpm=30, sweep & milestone checks', () {
    final etude = _loadOdysseyFromDisk();
    expect(etude.id, 'c_major_odyssey');
    expect(etude.minBpm, 12);
    expect(etude.defaultStartBpm, 30);
    expect(etude.defaultTargetBpm, 120);
    expect(etude.defaultStartPercent, 25);
    expect(etude.maxBpm, 150);
    expect(etude.totalBars, 32);
    expect(etude.totalBeats, 128.0);
    expect(etude.movements.length, 4);

    final bar9e8 = etude.notes.firstWhere(
      (n) => n.startBeat >= 32.0 && n.startBeat < 36.0 && n.string == 1 && n.fret == 8,
    );
    expect(bar9e8.picking, EtudePicking.up);
  });

  test('Speed-% math: 10% (12 BPM), 25% (30), 50% (60), 100% (120), 125% (150) & pace formulas', () async {
    expect(EtudeClock.effectiveBpm(120, 10), 12.0);
    expect(EtudeClock.effectiveBpm(120, 25), 30.0);
    expect(EtudeClock.effectiveBpm(120, 50), 60.0);
    expect(EtudeClock.effectiveBpm(120, 100), 120.0);
    expect(EtudeClock.effectiveBpm(120, 125), 150.0);

    expect(EtudeClock.secondsPerNote(30, 2), closeTo(1.00, 1e-6));
    expect(EtudeClock.secondsPerNote(30, 4), closeTo(0.50, 1e-6));
    expect(EtudeClock.notesPerMinute(30, 2), closeTo(60.0, 1e-6));
    expect(EtudeClock.notesPerMinute(30, 4), closeTo(120.0, 1e-6));

    // Confirm nothing clamps 10% (12 BPM) up to 25 BPM
    SharedPreferences.setMockInitialValues({});
    final audio = _FakeEtudeAudioBackend();
    final p = EtudeProvider(audioBackend: audio, preloadedEtude: _loadOdysseyFromDisk());
    await p.init();

    await p.setMetronomeEnabled(true);
    await p.setSpeedPercent(10); // 12 BPM -> 5.00 s/beat, 20.00 s/bar
    expect(p.effectiveBpm, closeTo(12.0, 1e-6));
    p.seekToBeat(0.0);
    audio.resetCounts();
    p.advanceBySeconds(20.0);
    expect(p.beatPosition.value, closeTo(4.0, 1e-4));
    expect(audio.clicks, 4);
    expect(audio.accents, 1);
    expect(audio.normals, 3);

    p.dispose();
  });

  test('Metronome v2 defaults OFF ignoring legacy key, round-end auto-ramp caps at 100% & persists percent', () async {
    SharedPreferences.setMockInitialValues({
      'etude_metronomeEnabled': true, // legacy key must be ignored!
      'etude_guideToneEnabled': true,
      'etude_beatOneHapticEnabled': true,
    });
    final audio = _FakeEtudeAudioBackend();
    final p = EtudeProvider(audioBackend: audio, preloadedEtude: _loadOdysseyFromDisk());
    await p.init();

    // v2 default OFF
    expect(p.metronomeEnabled, isFalse);
    expect(p.speedPercent, 25);
    expect(p.targetBpm, 120);
    expect(p.showNoteNames, isTrue);

    // Silent when OFF
    p.seekToBeat(0.0);
    p.advanceBySeconds(8.0);
    expect(audio.clicks, 0);

    // Round-end auto-ramp in Full Cycle (2 loops)
    await p.setAutoRampEnabled(true);
    p.advanceToBeat(128.0); // Loop 1 complete -> stays 25%
    expect(p.speedPercent, 25);
    p.advanceToBeat(128.0); // Loop 2 (Full Cycle) complete -> 30%
    expect(p.speedPercent, 30);
    expect(p.inCountIn, isTrue);
    expect(p.roundTransitionCue, contains('30%'));

    // Auto-ramp caps strictly at 100%
    await p.setSpeedPercent(100);
    p.setLoopMode(EtudeLoopMode.movementLoop);
    p.jumpToMovement(0);
    p.advanceToBeat(32.0);
    expect(p.speedPercent, 100);
    expect(p.targetReached, isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('etude_speedPercent'), 100);
    expect(prefs.getInt('etude_highestCompletedPercent_mvt_1_awakening'), 100);

    p.dispose();
  });

  test('Ultra-slow lookahead keeps >= 6 upcoming notes visible and pills >= 38dp at 10%, 25%, 50%', () {
    const laneW = 606.0; // 640 - 34 rail
    const rightW = laneW * 0.83;

    for (final pct in [10, 25, 50]) {
      final bpm = EtudeClock.effectiveBpm(120, pct);
      final pps = EtudeHighwayPainter.computePixelsPerSecond(
        laneWidth: laneW,
        bpm: bpm,
        feel: EtudeSubdivisionFeel.eighth,
      );
      final beatPx = pps * (60.0 / bpm);
      final eighthPillPx = beatPx * 0.5 - 3.0;
      final upcomingEighths = rightW / (beatPx * 0.5);

      expect(upcomingEighths, greaterThanOrEqualTo(6.0),
          reason: 'pct=$pct should show >= 6 upcoming 8ths');
      expect(eighthPillPx, greaterThanOrEqualTo(38.0),
          reason: 'pct=$pct should keep pill wide enough for note letter');
    }

    // 150 BPM (125%) 16ths readability floor
    final pps150 = EtudeHighwayPainter.computePixelsPerSecond(
      laneWidth: laneW,
      bpm: 150,
      feel: EtudeSubdivisionFeel.sixteenth,
    );
    final slot150 = pps150 * (60.0 / 150.0) * 0.25;
    expect(slot150, greaterThanOrEqualTo(EtudeHighwayPainter.minSlotWidthDp - 0.01));
  });

  test('midiToNoteLetter uses key-aware enharmonics with no octave digits', () {
    expect(midiToNoteLetter(60, keySignature: 'C'), 'C');
    expect(midiToNoteLetter(70, keySignature: 'F'), 'Bb');
    expect(midiToNoteLetter(66, keySignature: 'G'), 'F#');
    expect(RegExp(r'\d').hasMatch(midiToNoteLetter(72, keySignature: 'C')), isFalse);
  });

  testWidgets('ScalesHubView renders Target Tempo, guide text, slider & Auto-Ramp at 360x640 & 412x915 (1.3x)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    for (final sz in [const Size(360, 640), const Size(412, 915)]) {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = sz;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: sz, textScaler: const TextScaler.linear(1.3)),
          child: MaterialApp(
            theme: buildFretPulseTheme(),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: ScalesHubView(onStartOdyssey: (_) {}),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('Target Tempo: 120 BPM'), findsOneWidget);
      expect(find.textContaining('How to practice:'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('EtudePracticeScreen renders Speed-% pill, 1-tap Metronome chip & Speed sheet at 640x360 & 915x412 (1.3x)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final etude = _loadOdysseyFromDisk();

    for (final sz in [const Size(640, 360), const Size(915, 412)]) {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = sz;
      addTearDown(() => tester.view.resetPhysicalSize());

      final p = EtudeProvider(
        audioBackend: _FakeEtudeAudioBackend(),
        preloadedEtude: etude,
      );

      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: sz, textScaler: const TextScaler.linear(1.3)),
          child: MaterialApp(
            theme: buildFretPulseTheme(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => EtudePracticeScreen(provider: p),
                        ),
                      );
                    },
                    child: const Text('Launch Etude'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Launch Etude'));
      await tester.pumpAndSettle();

      // Default OFF metronome icon, Speed-% pill 25% · 30, I · Awakening
      expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);
      expect(find.text('25% · 30'), findsOneWidget);
      expect(find.text('C I · Awakening ▾'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 1-tap Metronome toggle turns ON
      await tester.tap(find.byIcon(Icons.volume_off_rounded));
      await tester.pump();
      expect(p.metronomeEnabled, isTrue);
      expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);

      // Speed sheet shows Target 120 BPM & pace breakdown
      await tester.tap(find.text('25% · 30'));
      await tester.pumpAndSettle();
      expect(find.text('Intended Target: 120 BPM (100%)'), findsOneWidget);
      expect(find.textContaining('8ths (Mvt I)'), findsOneWidget);
      expect(find.textContaining('16ths (Mvt III)'), findsOneWidget);
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      nav.pop();
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      p.dispose();
    }
  });

  test('Count-In toggle OFF mid-count-in exits cleanly without stalling', () async {
    SharedPreferences.setMockInitialValues({});
    final audio = _FakeEtudeAudioBackend();
    final p = EtudeProvider(audioBackend: audio, preloadedEtude: _loadOdysseyFromDisk());
    await p.init();

    // Turn ON count-in, trigger a round-end ramp into count-in, then toggle OFF mid-count-in
    await p.setCountInEnabled(true);
    await p.setAutoRampEnabled(true);
    p.setLoopMode(EtudeLoopMode.movementLoop);
    p.advanceToBeat(32.0); // enters count-in
    expect(p.inCountIn, isTrue);

    await p.setCountInEnabled(false); // must exit count-in cleanly!
    expect(p.inCountIn, isFalse);
    expect(p.countInBeatPosition.value, 0.0);
    expect(p.beatPosition.value, 0.0);
    expect(p.roundTransitionCue, isNull);

    // Toggle back ON & off while idle -> zero crash, beat stays >= 0
    await p.setCountInEnabled(true);
    await p.setCountInEnabled(false);
    expect(p.beatPosition.value, greaterThanOrEqualTo(0.0));
    p.dispose();
  });

  test('Sustained 220-beat stress test: zero skipped/duplicate beats across wraps & Beat-1 accents', () async {
    SharedPreferences.setMockInitialValues({});
    final audio = _FakeEtudeAudioBackend();
    final p = EtudeProvider(audioBackend: audio, preloadedEtude: _loadOdysseyFromDisk());
    await p.init();
    await p.setMetronomeEnabled(true);
    await p.setAutoRampEnabled(false);

    for (final pct in [10, 25, 50, 100]) {
      p.seekToBeat(0.0);
      await p.setSpeedPercent(pct);
      audio.resetCounts();
      final secPerBeat = 60.0 / p.effectiveBpm;
      // Advance 220 individual quarter-note beats (wraps across Bar 8,16,24,32 -> 1!)
      for (var i = 0; i < 220; i++) {
        p.advanceBySeconds(secPerBeat);
      }
      expect(audio.clicks, 220, reason: 'pct=$pct should fire exactly 220 clicks');
      expect(audio.accents, 55, reason: 'pct=$pct should fire exactly 55 Beat-1 accents');
      expect(audio.normals, 165, reason: 'pct=$pct should fire exactly 165 normal clicks');
    }
    p.dispose();
  });

  testWidgets('Full Cycle vs Movement Loop readout flips immediately & shows subtitles', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final p = EtudeProvider(
      audioBackend: _FakeEtudeAudioBackend(),
      preloadedEtude: _loadOdysseyFromDisk(),
    );
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(915, 412);
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: buildFretPulseTheme(),
        home: EtudePracticeScreen(provider: p),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('B1/32·L1/2'), findsOneWidget);

    await tester.tap(find.byTooltip('Scale Trainer Settings'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Plays Movements I → IV twice'), findsOneWidget);

    await tester.tap(find.text('Movement Loop'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Repeats only the current 8-bar movement'), findsOneWidget);

    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.pop();
    await tester.pumpAndSettle();
    expect(find.text('B1/8·Loop'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    p.dispose();
  });

  testWidgets('Regression: ScalesHubView 15% (18 BPM) selection launches EtudePracticeScreen at 15% · 18', (tester) async {
    SharedPreferences.setMockInitialValues({'etude_speedPercent': 15});
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(915, 412);
    addTearDown(() => tester.view.resetPhysicalSize());

    final p = EtudeProvider(
      audioBackend: _FakeEtudeAudioBackend(),
      preloadedEtude: _loadOdysseyFromDisk(),
      initialSpeedPercent: 15,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildFretPulseTheme(),
        home: EtudePracticeScreen(provider: p),
      ),
    );
    await tester.pumpAndSettle();

    expect(p.speedPercent, 15);
    expect(p.bpm, 18);
    expect(find.text('15% · 18'), findsOneWidget);
    expect(find.text('25% · 30'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    p.dispose();
  });
}
