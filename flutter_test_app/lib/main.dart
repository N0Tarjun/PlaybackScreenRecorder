import 'package:flutter/material.dart';
import 'screens/main_navigation_screen.dart';
import 'screens/overlay_widget.dart';

@pragma("vm:entry-point")
void overlayMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: OverlayWidget(),
    ),
  );
}

void main() {
  runApp(const InstantReplayApp());
}

class InstantReplayApp extends StatelessWidget {
  const InstantReplayApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SnapReplay',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        primaryColor: const Color(0xFFFF5A00),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFFF5A00),
          primary: const Color(0xFFFF5A00),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF8F9FA),
        appBarTheme: const AppBarTheme(
          centerTitle: true,
          elevation: 0,
          backgroundColor: Colors.transparent,
          foregroundColor: Color(0xFF202124),
        ),
      ),
      home: const MainNavigationScreen(),
    );
  }
}
