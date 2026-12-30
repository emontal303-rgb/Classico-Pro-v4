import 'dart:io';

import 'package:path/path.dart' as p;

/// Enforces the Classico Pro v4 hard file-size ceiling on non-generated Dart
/// source files (`<= 400 lines`, warning above `350 lines`).
///
/// Generated files (`*.g.dart`, `*.freezed.dart`, `*.mocks.dart`) are exempt.
const int _warnLines = 350;
const int _maxLines = 400;
const List<String> _targetDirs = <String>['lib', 'test', 'tool'];
const List<String> _exemptSuffixes = <String>[
  '.g.dart',
  '.freezed.dart',
  '.mocks.dart',
];

void main(List<String> args) {
  final Directory root = args.isNotEmpty
      ? Directory(args.first)
      : Directory.current;

  if (!root.existsSync()) {
    stderr.writeln('Error: directory does not exist: ${root.path}');
    exitCode = 2;
    return;
  }

  final List<_FileReport> warnings = <_FileReport>[];
  final List<_FileReport> violations = <_FileReport>[];
  int scannedCount = 0;

  for (final String dirName in _targetDirs) {
    final Directory dir = Directory(p.join(root.path, dirName));
    if (!dir.existsSync()) continue;

    final List<File> dartFiles =
        dir
            .listSync(recursive: true, followLinks: false)
            .whereType<File>()
            .where((File f) => f.path.endsWith('.dart'))
            .where((File f) => !_isExempt(f.path))
            .toList()
          ..sort((File a, File b) => a.path.compareTo(b.path));

    for (final File file in dartFiles) {
      scannedCount++;
      final int lineCount = _countLines(file);
      final String relativePath = p.relative(file.path, from: root.path);
      if (lineCount > _maxLines) {
        violations.add(_FileReport(relativePath, lineCount));
      } else if (lineCount > _warnLines) {
        warnings.add(_FileReport(relativePath, lineCount));
      }
    }
  }

  for (final _FileReport w in warnings) {
    stdout.writeln(
      'WARN  ${w.path}: ${w.lines} lines (threshold: $_warnLines, hard max: $_maxLines)',
    );
  }
  for (final _FileReport v in violations) {
    stderr.writeln(
      'FAIL  ${v.path}: ${v.lines} lines (exceeds hard max: $_maxLines)',
    );
  }

  stdout.writeln(
    'Line-limit check: $scannedCount Dart file(s) scanned, '
    '${warnings.length} warning(s), ${violations.length} violation(s).',
  );

  if (violations.isNotEmpty) {
    exitCode = 1;
  }
}

bool _isExempt(String filePath) {
  final String lower = filePath.toLowerCase();
  return _exemptSuffixes.any(lower.endsWith);
}

int _countLines(File file) {
  final String content = file.readAsStringSync();
  if (content.isEmpty) return 0;
  final List<String> lines = content.split('\n');
  // Do not count a trailing newline as an extra empty line.
  return content.endsWith('\n') ? lines.length - 1 : lines.length;
}

class _FileReport {
  const _FileReport(this.path, this.lines);

  final String path;
  final int lines;
}
