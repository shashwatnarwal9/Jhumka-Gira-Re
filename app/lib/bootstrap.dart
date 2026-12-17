import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jhumka_gira_re/presentation/app.dart';

/// Composition root: the only place that wires `data/` adapters into the
/// application layer's providers.
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: JhumkaApp()));
}
