import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a `tel:` or `https://wa.me` link in the dialer or WhatsApp (FR-7.2,
/// FR-7.3); false when nothing can handle it. Overridden in tests.
final openUrlProvider = Provider<Future<bool> Function(Uri)>(
  (ref) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);
