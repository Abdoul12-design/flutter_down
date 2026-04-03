import 'dart:io';
import 'package:media_kit/media_kit.dart';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'package:provider/provider.dart';

import 'providers/settings_provider.dart';
import 'screens/home_screen.dart';
import 'screens/history_screen.dart';
import 'screens/settings_screen.dart';

final FlutterLocalNotificationsPlugin notifications = FlutterLocalNotificationsPlugin();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  // 1. Initialisation window_manager (desktop seulement)
  if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
    await windowManager.ensureInitialized();

    // Créez WindowOptions sans 'const' car Platform.isMacOS n'est pas constant
    WindowOptions windowOptions;
    
    if (Platform.isMacOS) {
      windowOptions = const WindowOptions(
        size: Size(1000, 850),
        minimumSize: Size(860, 720),
        center: true,
        backgroundColor: Colors.transparent,
        skipTaskbar: false,
        title: "Dado Downloader",
        titleBarStyle: TitleBarStyle.hidden,
      );
    } else {
      windowOptions = const WindowOptions(
        size: Size(1000, 850),
        minimumSize: Size(860, 720),
        center: true,
        backgroundColor: Colors.transparent,
        skipTaskbar: false,
        title: "Dado Downloader",
        titleBarStyle: TitleBarStyle.normal, // Barre de titre normale pour Windows/Linux
      );
    }

    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
      await windowManager.setIcon('assets/img/ytdlp.png');
    });
  }

  // 2. Initialisation notifications
  const InitializationSettings initializationSettings = InitializationSettings(
    linux: LinuxInitializationSettings(
      defaultActionName: 'Ouvrir',
    ),
    windows: WindowsInitializationSettings(
      appName: 'Dado Downloader',
      appUserModelId: 'com.dado.downloader',
      guid: 'dado-downloader-notifications',
    ),
    macOS: DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    ),
  );

  await notifications.initialize(initializationSettings);

  final settingsProvider = SettingsProvider();
  await settingsProvider.loadSettings();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settingsProvider),
      ],
      child: const DadoDownloaderApp(),
    ),
  );
}

class DadoDownloaderApp extends StatelessWidget {
  const DadoDownloaderApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();

    return MaterialApp(
      title: 'Dado Downloader',
      debugShowCheckedModeBanner: false,
      themeMode: settings.themeMode,
      theme: _getThemeData(settings.themeName, Brightness.light),
      darkTheme: _getThemeData(settings.themeName, Brightness.dark),
      initialRoute: '/',
      routes: {
        '/': (context) => const HomeScreen(),
        '/history': (context) => const HistoryScreen(),
        '/settings': (context) => const SettingsScreen(),
      },
    );
  }

  ThemeData _getThemeData(String themeName, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    
    Color seedColor = const Color(0xFF00D4FF);
    Color? scaffoldBg;
    Color? cardColor;
    
    switch (themeName) {
      case 'midnight':
        seedColor = const Color(0xFF00F5FF);
        if (isDark) {
          scaffoldBg = const Color(0xFF0B132B);
          cardColor = const Color(0xFF1C2541);
        }
        break;
      case 'oled':
        seedColor = const Color(0xFF00FF41);
        if (isDark) {
          scaffoldBg = Colors.black;
          cardColor = const Color(0xFF111111);
        }
        break;
      case 'purple':
        seedColor = const Color(0xFFBD00FF);
        if (isDark) {
          scaffoldBg = const Color(0xFF1A0B2E);
          cardColor = const Color(0xFF331E44);
        }
        break;
      case 'default':
      default:
        seedColor = const Color(0xFF00D4FF);
        if (isDark) {
          scaffoldBg = const Color(0xFF0B0C10);
          cardColor = const Color.fromARGB(180, 31, 40, 51);
        }
        break;
    }

    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: seedColor,
        brightness: brightness,
        primary: seedColor,
      ),
      scaffoldBackgroundColor: scaffoldBg,
      cardColor: cardColor,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
    );
  }
}
