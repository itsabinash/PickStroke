import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'providers/metronome_provider.dart';
import 'providers/tuner_provider.dart';
import 'screens/splash_screen.dart';
import 'theme/fretpulse_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: FretPulseColors.surface,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  runApp(const FretPulseApp());
}

class FretPulseApp extends StatelessWidget {
  const FretPulseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => MetronomeProvider()),
        ChangeNotifierProvider(create: (_) => TunerProvider()),
      ],
      child: MaterialApp(
        title: 'Pickstroke',
        debugShowCheckedModeBanner: false,
        theme: buildFretPulseTheme(),
        home: const SplashScreen(),
      ),
    );
  }
}
