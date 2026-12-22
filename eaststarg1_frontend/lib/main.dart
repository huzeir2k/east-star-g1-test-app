import 'package:flutter/material.dart';
import './theme.dart';
import './views/login_screen.dart'; // Import the login screen
import './views/signin_screen.dart';
import './views/register_page.dart';
import './views/manual_signin_screen.dart';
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
      // The sign-in screens below are kept, but nothing links to them.
      home: const HomeScreen(),
      routes: {
        '/login': (context) => LoginScreen(),
        '/signin': (context) => SignInPage(),
        '/register': (context) => RegistrationForm(),
        '/manual_signin': (context) => const ManualSignInScreen(),
        '/home': (context) => const HomeScreen(),
        if (AiCoachService.isAvailable)
          '/ai_coach': (context) => const AiCoachScreen(),
      },
    );
  }
}
