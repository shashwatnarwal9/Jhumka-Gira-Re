import 'package:flutter/material.dart';

class JhumkaApp extends StatelessWidget {
  const JhumkaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Jhumka Gira Re',
      theme: ThemeData(colorSchemeSeed: Colors.deepOrange, useMaterial3: true),
      home: const Scaffold(body: Center(child: Text('Jhumka Gira Re'))),
    );
  }
}
