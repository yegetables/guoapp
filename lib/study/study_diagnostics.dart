import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'gate_log.dart';

Future<void> showStudyDiagnostics(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => const StudyDiagnosticsDialog(),
);

class StudyDiagnosticsDialog extends StatefulWidget {
  const StudyDiagnosticsDialog({super.key});

  @override
  State<StudyDiagnosticsDialog> createState() => _StudyDiagnosticsDialogState();
}

class _StudyDiagnosticsDialogState extends State<StudyDiagnosticsDialog> {
  var _text = '';
  var _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
  }

  Future<void> _reload() async {
    final text = await GateLog.read();
    if (!mounted) return;
    setState(() {
      _text = text;
      _loading = false;
    });
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _text));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('已复制诊断信息')));
  }

  Future<void> _clear() async {
    await GateLog.clear();
    if (!mounted) return;
    setState(() => _text = '');
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('诊断信息'),
    content: SizedBox(
      width: 520,
      height: 360,
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _text.isEmpty
          ? const Center(
              child: Text(
                '暂无记录',
                style: TextStyle(fontSize: 13, color: Color(0xFF6B7881)),
              ),
            )
          : SingleChildScrollView(
              child: SelectableText(
                _text,
                style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
              ),
            ),
    ),
    actions: [
      TextButton(
        onPressed: _text.isEmpty ? null : () => unawaited(_copy()),
        child: const Text('复制'),
      ),
      TextButton(
        onPressed: _text.isEmpty ? null : () => unawaited(_clear()),
        child: const Text('清空'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('关闭'),
      ),
    ],
  );
}
