import 'dart:io';

void main() {
  const target = 60;
  final report = File('coverage/lcov.info');
  if (!report.existsSync()) {
    stderr.writeln('Run flutter test --coverage first.');
    exitCode = 1;
    return;
  }
  var found = 0;
  var hit = 0;
  var include = false;
  for (final line in report.readAsLinesSync()) {
    if (line.startsWith('SF:')) {
      final source = line.substring(3).replaceAll('\\', '/');
      include =
          source.startsWith('lib/') &&
          !source.startsWith('lib/l10n/') &&
          !source.endsWith('.g.dart');
    } else if (include && line.startsWith('LF:')) {
      found += int.parse(line.substring(3));
    } else if (include && line.startsWith('LH:')) {
      hit += int.parse(line.substring(3));
    }
  }
  final coverage = found == 0 ? 0.0 : 100 * hit / found;
  stdout.writeln(
    'Application line coverage: ${coverage.toStringAsFixed(1)}% ($hit/$found)',
  );
  if (coverage < target) {
    stderr.writeln('Application coverage must reach $target%.');
    exitCode = 1;
  }
}
