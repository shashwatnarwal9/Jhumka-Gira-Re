import 'package:amplify_authenticator/amplify_authenticator.dart';
import 'package:flutter/material.dart';
import 'package:jhumka_gira_re/presentation/screens/home_screen.dart';

/// Root widget. With a configured backend the Amplify Authenticator (FR-1.1)
/// guards the app; in fake mode there is no sign-in.
class JhumkaApp extends StatelessWidget {
  const JhumkaApp({super.key, this.useAuthenticator = false});

  final bool useAuthenticator;

  @override
  Widget build(BuildContext context) {
    final app = MaterialApp(
      title: 'Jhumka Gira Re',
      theme: ThemeData(colorSchemeSeed: Colors.deepOrange),
      builder: useAuthenticator ? Authenticator.builder() : null,
      home: const HomeScreen(),
    );
    return useAuthenticator ? Authenticator(child: app) : app;
  }
}
