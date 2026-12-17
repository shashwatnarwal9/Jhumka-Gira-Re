// TC-21 (NFR-8): one-way layering, enforced by scanning imports.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

const _package = 'package:jhumka_gira_re/';

/// Packages that tie code to Flutter, a device or AWS. Forbidden in the pure
/// layers (core, domain).
const _platformImports = [
  'dart:io',
  'dart:ui',
  'package:flutter/',
  'package:flutter_riverpod/',
  'package:amplify',
  'package:geolocator',
  'package:sqflite',
  'package:maplibre_gl',
  'package:flutter_local_notifications',
  'package:image_picker',
  'package:url_launcher',
];

/// Layers each layer must not import (docs/ARCHITECTURE.md §2).
const _forbiddenTargets = <String, Set<String>>{
  'core': {'domain', 'data', 'application', 'presentation'},
  'domain': {'data', 'application', 'presentation'},
  'application': {'data', 'presentation'},
  'data': {'application', 'presentation'},
  'presentation': {'data'},
};

/// Returns one message per forbidden import. [importsByFile] maps a path
/// relative to `lib/` (e.g. `domain/entities/trip.dart`) to its import URIs.
List<String> layeringViolations(Map<String, List<String>> importsByFile) {
  final violations = <String>[];
  for (final MapEntry(key: file, value: imports) in importsByFile.entries) {
    final layer = p.posix.split(file).first;
    for (final uri in imports) {
      final target = _targetLayer(file, uri);
      final pure = layer == 'core' || layer == 'domain';
      if (pure && _platformImports.any(uri.startsWith)) {
        violations.add('$file -> $uri: $layer must be pure Dart');
      } else if (layer == 'application' && uri.startsWith('package:flutter')) {
        violations.add('$file -> $uri: application must not use Flutter');
      } else if (_forbiddenTargets[layer]?.contains(target) ?? false) {
        violations.add('$file -> $uri: $layer must not import $target');
      }
    }
  }
  return violations;
}

String? _targetLayer(String file, String uri) {
  if (uri.startsWith(_package)) {
    return p.posix.split(uri.substring(_package.length)).first;
  }
  if (uri.contains(':')) return null; // dart: or another package
  final resolved = p.posix.normalize(p.posix.join(p.posix.dirname(file), uri));
  return p.posix.split(resolved).first;
}

Map<String, List<String>> _scanLib() {
  final importRe = RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''');
  final result = <String, List<String>>{};
  for (final entity in Directory('lib').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final rel = p.posix.joinAll(p.split(p.relative(entity.path, from: 'lib')));
    result[rel] = [
      for (final line in entity.readAsLinesSync())
        if (importRe.firstMatch(line) case final m?) m.group(1)!,
    ];
  }
  return result;
}

void main() {
  group('layeringViolations (TC-21)', () {
    test('reports Flutter and AWS imports in domain and core', () {
      final v = layeringViolations({
        'domain/entities/trip.dart': ['package:flutter/material.dart'],
        'domain/ports/x.dart': ['package:amplify_flutter/amplify_flutter.dart'],
        'core/clock.dart': ['dart:io'],
      });
      expect(v, hasLength(3));
    });

    test('reports presentation importing data, by package or relative URI', () {
      final v = layeringViolations({
        'presentation/screens/a.dart': [
          'package:jhumka_gira_re/data/amplify_api.dart',
          '../../data/position_buffer.dart',
        ],
      });
      expect(v, hasLength(2));
      expect(v.first, contains('presentation must not import data'));
    });

    test('reports domain depending outward and application using Flutter', () {
      final v = layeringViolations({
        'domain/algorithms/a.dart': ['../../application/trip_controller.dart'],
        'application/b.dart': ['package:flutter/widgets.dart'],
        'data/c.dart': ['package:jhumka_gira_re/presentation/app.dart'],
      });
      expect(v, hasLength(3));
    });

    test('allows the one-way dependencies', () {
      final v = layeringViolations({
        'domain/entities/trip.dart': [
          'package:collection/collection.dart',
          'package:jhumka_gira_re/core/result.dart',
          '../../core/errors.dart',
        ],
        'data/repo.dart': ['package:jhumka_gira_re/domain/ports/x.dart'],
        'application/c.dart': ['package:riverpod/riverpod.dart'],
        'presentation/s.dart': ['package:jhumka_gira_re/application/c.dart'],
      });
      expect(v, isEmpty);
    });
  });

  test('lib/ follows the layering rules', () {
    expect(layeringViolations(_scanLib()), isEmpty);
  });
}
