import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_language.dart';
import '../../hghub/hghub_import.dart';
import '../widgets/focus_ring.dart';
import '../widgets/form_text_field.dart';

Future<List<HgHubPluginRef>?> showHgHubImportDialog(
  BuildContext context, {
  String initial = '',
}) => showDialog<List<HgHubPluginRef>>(
  context: context,
  builder: (_) => _HgHubImportDialog(initial: initial),
);

class _HgHubImportDialog extends StatefulWidget {
  const _HgHubImportDialog({required this.initial});

  final String initial;

  @override
  State<_HgHubImportDialog> createState() => _HgHubImportDialogState();
}

class _HgHubImportDialogState extends State<_HgHubImportDialog> {
  late final _address = TextEditingController(text: widget.initial);
  var _busy = false;
  var _error = '';
  List<HgHubPluginRef>? _plugins;
  var _selected = <String>{};

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final address = _address.text.trim();
    if (address.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      if (HgHubImporter.looksLikePlugin(address)) {
        if (!mounted) return;
        Navigator.pop(context, [
          HgHubPluginRef(
            id: address,
            name: address.split('/').last,
            version: '',
            url: address,
          ),
        ]);
        return;
      }
      final plugins = await HgHubImporter.subscription(address);
      if (!mounted) return;
      setState(() {
        _plugins = plugins;
        _selected = {for (final plugin in plugins) plugin.url};
        _busy = false;
      });
    } catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$failure';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final plugins = _plugins;
    return AlertDialog(
      title: Text(tr('导入 HGhub 插件')),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text(
                tr('粘贴 HGhub 订阅清单（manifest.json）或单个插件 .js 的地址。'),
                style: const TextStyle(fontSize: 12),
              ),
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: FormTextField(
                      controller: _address,
                      autofocus: plugins == null,
                      url: true,
                      enabled: !_busy,
                      decoration: const InputDecoration(
                        hintText: 'https://…/manifest.json',
                        isDense: true,
                      ),
                      onSubmitted: (_) => unawaited(_load()),
                    ),
                  ),
                  FocusRing(
                    radius: 20,
                    child: FilledButton(
                      onPressed: _busy ? null : () => unawaited(_load()),
                      child: Text(_busy ? tr('读取中…') : tr('读取')),
                    ),
                  ),
                ],
              ),
              if (_error.isNotEmpty)
                Text(
                  _error,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              if (plugins != null) ...[
                Text(
                  tr('共 {0} 个插件，勾选要导入的：', ['${plugins.length}']),
                  style: const TextStyle(fontSize: 12),
                ),
                for (final plugin in plugins)
                  CheckboxListTile(
                    value: _selected.contains(plugin.url),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(
                      plugin.version.isEmpty
                          ? plugin.name
                          : '${plugin.name} · ${plugin.version}',
                    ),
                    subtitle: plugin.description.isEmpty
                        ? null
                        : Text(
                            plugin.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                    onChanged: (value) => setState(() {
                      if (value == true) {
                        _selected.add(plugin.url);
                      } else {
                        _selected.remove(plugin.url);
                      }
                    }),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        FocusRing(
          radius: 20,
          child: TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(tr('取消')),
          ),
        ),
        if (plugins != null)
          FocusRing(
            radius: 20,
            child: FilledButton(
              onPressed: _selected.isEmpty
                  ? null
                  : () => Navigator.pop(context, [
                      for (final plugin in plugins)
                        if (_selected.contains(plugin.url)) plugin,
                    ]),
              child: Text(tr('导入')),
            ),
          ),
      ],
    );
  }
}
