import 'package:flutter/material.dart';

import 'app.dart';
import 'theme/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Quick, and the splash screen needs it (accent colour, mascot on or off).
  // The slower start-up work runs behind the splash in [OutlyApp].
  await themeController.load();
  runApp(const OutlyApp());
}
