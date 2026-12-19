import 'dart:async';

import 'package:amplify_authenticator/amplify_authenticator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jhumka_gira_re/application/departure_check_controller.dart';
import 'package:jhumka_gira_re/application/friends_controller.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/domain/ports/notifier.dart';
import 'package:jhumka_gira_re/presentation/screens/checklist_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/home_screen.dart';

/// Root widget. With a configured backend the Amplify Authenticator (FR-1.1)
/// guards the app; in fake mode there is no sign-in. A tapped departure
/// notification opens its checklist (FR-5.4).
class JhumkaApp extends ConsumerStatefulWidget {
  const JhumkaApp({super.key, this.useAuthenticator = false});

  final bool useAuthenticator;

  @override
  ConsumerState<JhumkaApp> createState() => _JhumkaAppState();
}

class _JhumkaAppState extends ConsumerState<JhumkaApp> {
  final _navigator = GlobalKey<NavigatorState>();
  StreamSubscription<CheckRef>? _taps;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    final notifier = ref.read(notifierProvider);
    _taps = notifier.openedChecks.listen(_openChecklist);
    unawaited(
      notifier.takeLaunchCheck().then((ref) {
        if (ref != null) _openChecklist(ref);
      }),
    );
    // "All good" taps are recorded in the background; apply them as soon as
    // the user is back in the app (a 10 s poll covers the rest of a trip).
    // Friends' requests and this phone's position are refreshed too (FR-9.3).
    _lifecycle = AppLifecycleListener(
      onResume: () {
        unawaited(
          ref
              .read(departureCheckControllerProvider.notifier)
              .applyQuickAnswers(),
        );
        unawaited(ref.read(presenceControllerProvider).refresh());
      },
    );
  }

  @override
  void dispose() {
    unawaited(_taps?.cancel());
    _lifecycle?.dispose();
    super.dispose();
  }

  void _openChecklist(CheckRef check) {
    final navigator = _navigator.currentState;
    if (navigator == null) {
      // Launched by the notification: route once the first frame exists.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _navigator.currentState != null) _openChecklist(check);
      });
      return;
    }
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              ChecklistScreen(tripId: check.tripId, checkId: check.checkId),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = MaterialApp(
      navigatorKey: _navigator,
      title: 'Jhumka Gira Re',
      theme: ThemeData(colorSchemeSeed: Colors.deepOrange),
      builder: widget.useAuthenticator ? Authenticator.builder() : null,
      home: const HomeScreen(),
    );
    return widget.useAuthenticator ? Authenticator(child: app) : app;
  }
}
