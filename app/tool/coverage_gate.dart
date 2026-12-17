import 'dart:io';

/// NFR-8 gate: line coverage of `lib/domain/` (from `coverage/lcov.info`,
/// written by `flutter test --coverage`) must be at least the threshold
/// (default 90). Domain files that no test loaded count as failures, so the
/// number cannot be inflated by untested files. Ports (interfaces) are exempt.
void main(List<String> args) {
  final threshold = args.isEmpty ? 90.0 : double.parse(args.first);
  final lcov = File('coverage/lcov.info');
  if (!lcov.existsSync()) {
    stderr.writeln('coverage/lcov.info missing: run flutter test --coverage');
    exit(2);
  }

  final perFile = <String, ({int found, int hit})>{};
  var current = '';
  for (final line in lcov.readAsLinesSync()) {
    if (line.startsWith('SF:')) {
      current = line.substring(3).replaceAll(r'\', '/');
    } else if (line.startsWith('DA:') && current.contains('lib/domain/')) {
      final hits = int.parse(line.substring(3).split(',')[1]);
      final prev = perFile[current] ?? (found: 0, hit: 0);
      perFile[current] = (
        found: prev.found + 1,
        hit: prev.hit + (hits > 0 ? 1 : 0),
      );
    }
  }

  final domainFiles = Directory('lib/domain')
      .listSync(recursive: true)
      .whereType<File>()
      .map((f) => f.path.replaceAll(r'\', '/'))
      .where((p) => p.endsWith('.dart') && !p.contains('/ports/'));
  final untested = [
    for (final path in domainFiles)
      if (!perFile.keys.any((k) => k.endsWith(path))) path,
  ];

  var found = 0;
  var hit = 0;
  for (final MapEntry(:key, :value) in perFile.entries) {
    found += value.found;
    hit += value.hit;
    final pct = value.found == 0 ? 100 : 100 * value.hit / value.found;
    stdout.writeln('${pct.toStringAsFixed(1).padLeft(6)}%  $key');
  }
  for (final path in untested) {
    stdout.writeln('  untested  $path');
  }
  final total = found == 0 ? 100.0 : 100 * hit / found;
  stdout.writeln(
    'domain/ line coverage: ${total.toStringAsFixed(1)}% '
    '($hit/$found lines), threshold $threshold%',
  );
  if (total < threshold || untested.isNotEmpty) exit(1);
}
