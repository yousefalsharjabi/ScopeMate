import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'screens/splash_screen.dart';
import 'services/notifications.dart';
import 'services/settings.dart';
import 'services/slide_store.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final settings = await AppSettings.load();
  final store = SlideStore();
  await store.load();

  await NotificationService.init();
  if (settings.remindersEnabled) {
    await NotificationService.scheduleDaily(
        settings.reminderHour, settings.reminderMinute);
  }

  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: settings),
      ChangeNotifierProvider.value(value: store),
    ],
    child: const MicroSlideApp(),
  ));
}

class MicroSlideApp extends StatelessWidget {
  const MicroSlideApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'شرائحي المجهرية',
      debugShowCheckedModeBanner: false,
      // Arabic-only app: forcing the locale gives RTL layout everywhere.
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: const SplashScreen(),
    );
  }
}
