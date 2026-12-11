import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'services/cloud.dart';
import 'services/location_sharing.dart';
import 'services/reminders.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';
import 'widgets/mascot.dart';

class OutlyApp extends StatefulWidget {
  const OutlyApp({super.key});

  @override
  State<OutlyApp> createState() => _OutlyAppState();
}

class _OutlyAppState extends State<OutlyApp> {
  /// False while reminders, sign-in and location sharing start up; the splash
  /// screen shows until then.
  bool ready = false;

  @override
  void initState() {
    super.initState();
    start();
  }

  Future<void> start() async {
    try {
      await Reminders.init();
      await Cloud.instance.init();
      await LocationSharing.instance.attach();
    } catch (e) {
      // Open the app anyway; each service copes with not having started.
      debugPrint('[Outly] start-up: $e');
    }
    if (mounted) setState(() => ready = true);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeSettings>(
    valueListenable: themeController,
    builder: (context, settings, _) => MaterialApp(
      title: 'Outly',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light, accent: settings.accent),
      darkTheme: buildTheme(
        Brightness.dark,
        accent: settings.accent,
        pureBlack: settings.pureBlack,
      ),
      themeMode: settings.mode,
      home: ready ? const HomeScreen() : const OutlySplash(),
    ),
  );
}
