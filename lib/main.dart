import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'services/ew85_controller.dart';
import 'widgets/earbuds_popup_sheet.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const HocoEw85App());
}

class HocoEw85App extends StatefulWidget {
  const HocoEw85App({super.key});

  @override
  State<HocoEw85App> createState() => _HocoEw85AppState();
}

class _HocoEw85AppState extends State<HocoEw85App> {
  late final Ew85Controller _controller;

  @override
  void initState() {
    super.initState();
    _controller = Ew85Controller();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hoco EW85',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0B0F19),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00D2FF),
          brightness: Brightness.dark,
        ),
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
