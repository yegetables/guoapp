import 'package:duanju_app/hpp/hpp_import.dart';
import 'package:duanju_app/ui/modules/modules_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('HPP 插件 id 与 native 模块 id 规则一致', () {
    String id(String value, {String name = ''}) => hppPluginModuleId(
      HppPluginRef(id: value, name: name, version: '', url: ''),
    );
    expect(id('hghub.avtoday'), 'hpp-avtoday');
    expect(id('hghub.madou'), 'hpp-madou');
    expect(id('hpp-pornhub'), 'hpp-pornhub');
    expect(id('', name: 'Pornhub'), 'hpp-pornhub');
    expect(id('my_plugin.name'), 'hpp-my-plugin-name');
    expect(id('a' * 40).length, 36);
  });

  test('订阅清单的相对地址按清单地址解析', () {
    final refs = HppImporter.parseSubscription(
      {
        'plugins': [
          {'id': 'demo', 'name': 'Demo', 'version': '1.0.0', 'url': 'plugins/demo.js'},
          {'name': 'Absolute', 'url': 'https://example.com/a.js'},
        ],
      },
      Uri.parse('https://example.com/sub/manifest.json'),
    );
    expect(refs.length, 2);
    expect(refs[0].url, 'https://example.com/sub/plugins/demo.js');
    expect(refs[1].url, 'https://example.com/a.js');
  });

  test('没有插件的订阅清单会被拒绝', () {
    expect(
      () => HppImporter.parseSubscription({'plugins': []}, Uri.parse('https://example.com/')),
      throwsA(isA<Exception>()),
    );
  });
}
