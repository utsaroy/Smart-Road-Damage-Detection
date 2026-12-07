import 'package:flutter/material.dart';
import '../core/auth_service.dart';
import '../main.dart';
import 'login_screen.dart';

/// Routes between LoginScreen and MainShell based on Supabase session or guest state
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AuthService.instance,
      builder: (context, _) {
        final auth = AuthService.instance;

        // If authenticated with Supabase -> Main App
        if (auth.isAuthenticated) {
          return const MainShell();
        }

        // Otherwise -> Login / Registration
        return const LoginScreen();
      },
    );
  }
}
