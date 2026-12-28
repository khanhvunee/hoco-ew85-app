import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/home_screen.dart';
import 'services/ew85_controller.dart';
import 'widgets/earbuds_popup_sheet.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
  ));
  runApp(const AetherAudioApp());
}

class AetherAudioApp extends StatefulWidget {
  const AetherAudioApp({super.key});

  @override
  State<AetherAudioApp> createState() => _AetherAudioAppState();
}

class _AetherAudioAppState extends State<AetherAudioApp>
    with WidgetsBindingObserver {
  late final Ew85Controller _controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = Ew85Controller();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _controller.onAppResumed();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF111827);
    const canvas = Color(0xFFF7F8FA);

    return MaterialApp(
      title: 'Aether',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.light,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: canvas,
        colorScheme: const ColorScheme.light(
          primary: ink,
          onPrimary: Colors.white,
          secondary: Color(0xFF374151),
          surface: Colors.white,
          onSurface: ink,
          outline: Color(0xFFE5E7EB),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: canvas,
          foregroundColor: ink,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        dividerColor: const Color(0xFFE5E7EB),
      ),
      home: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Stack(
            children: [
              HomeScreen(controller: _controller),
              if (_controller.isPopupVisible)
                EarbudsPopupSheet(controller: _controller),
            ],
          );
        },
      ),
    );
  }
}
