import 'package:flutter/material.dart';
import './theme.dart';
import './views/home_screen.dart';
import './views/ai_coach_screen.dart';
import './services/ai_coach_service.dart';

void main() {
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false, // Disable the debug banner
      title: 'East Star Driving School',
      theme: buildAppTheme(),
      // Accounts aren't built yet, so the app opens straight on the quizzes.
      // Don't add routes for the unfinished sign-in screens in views/: on
      // Android, other apps can open any route listed here.
      home: const HomeScreen(),
      routes: {
        '/home': (context) => const HomeScreen(),
        if (AiCoachService.isAvailable)
          '/ai_coach': (context) => const AiCoachScreen(),
      },
    );
  }
}
