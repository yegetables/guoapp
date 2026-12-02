import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../diary_service.dart';

class GateLog {
  static const _limit = 64 * 1024;
  static File? _file;
  static Future<void> _writing = Future<void>.value();

  static void add(String message) {
    final stamp = DateTime.now().toUtc().toIso8601String();
    final line = '$stamp $message';
    DiaryService.add('[Gate] $message');
    _writing = _writing.then((_) => _append(line)).catchError((Object _) {});
  }

  static Future<String> read() async {
    final file = _file ??= await _resolve();
    final parts = <String>[];
    for (final name in ['${file.path}.1', file.path]) {
      try {
        final text = await File(name).readAsString();
        if (text.isNotEmpty) parts.add(text.trimRight());
      } on FileSystemException {
        continue;
      }
    }
    final text = parts.join('\n');
    return text.length > 128 * 1024
        ? text.substring(text.length - 128 * 1024)
        : text;
  }

  static Future<void> clear() async {
    final file = _file ??= await _resolve();
    for (final name in [file.path, '${file.path}.1']) {
      try {
        await File(name).delete();
      } on FileSystemException {
        continue;
      }
    }
  }

  static Future<void> _append(String line) async {
    final file = _file ??= await _resolve();
    await file.writeAsString('$line\n', mode: FileMode.append, flush: true);
    if (await file.length() < _limit) return;
    final rotated = File('${file.path}.1');
    if (await rotated.exists()) await rotated.delete();
    await file.rename(rotated.path);
  }

  static Future<File> _resolve() async {
    final directory = await getApplicationDocumentsDirectory();
    final logs = Directory(path.join(directory.path, 'logs'));
    if (!await logs.exists()) await logs.create(recursive: true);
    return File(path.join(logs.path, 'gate.log'));
  }
}
